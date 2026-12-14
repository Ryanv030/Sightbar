import AppKit
import Security

struct Registration:Codable {
    let client:String
    let subject:String
    let label:String
    var identity:String?
    var access:String
    var refresh:String?
    var expires:Date
    var scopes:String

    var authorized:Bool { !access.isEmpty && scopes.split(separator:" ").contains(Substring(PlanLogin.planScope)) }
    var signInHint:String? { authorized ? identity : nil }
    mutating func clearTokens() {
        access = ""
        refresh = nil
        identity = nil
        expires = .distantPast
        scopes = ""
    }

    static func query(_ id:String) -> [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:(Bundle.main.bundleIdentifier ?? "io.github.sightbar.app") + ".ChatGPT",
         kSecAttrAccount as String:id]
    }
    func save() throws {
        let query = Self.query(client)
        let attributes:[String:Any] = [kSecValueData as String:try JSONEncoder().encode(self),
                                      kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary,attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _,value in value } as CFDictionary,nil)
        }
        guard status == errSecSuccess else { throw StudioError("Couldn’t save the ChatGPT connection in Keychain.") }
    }
    static func load(_ id:String) throws -> Self {
        var query = query(id)
        query[kSecReturnData as String] = true
        var result:CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary,&result) == errSecSuccess, let data = result as? Data,
              let profile = try? JSONDecoder().decode(Self.self,from:data), profile.client == id else {
            throw StudioError("Couldn’t read that registration from Keychain. Check access or add an account.")
        }
        return profile
    }
}

struct PlanStream {
    var output = ""
    mutating func consume(_ line:String) throws -> String? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in:.whitespacesAndNewlines)
        guard payload != "[DONE]" else { throw StudioError("Stream ended before completion.") }
        guard let event = try JSONSerialization.jsonObject(with:Data(payload.utf8)) as? [String:Any] else { throw PlanLogin.invalid }
        switch event["type"] as? String {
        case "response.output_text.delta":
            output += event["delta"] as? String ?? ""
            guard output.utf8.count <= 16384 else { throw StudioError("The model returned too much text.") }
        case "response.completed": return output
        case "response.failed","error","response.incomplete":
            if payload.contains("usage_limit") || payload.contains("usage_unavailable") {
                throw StudioError("Plan usage is unavailable. Check your limits or use Local.")
            }
            throw StudioError("ChatGPT didn’t finish the design. Check your model and plan access.")
        default: break
        }
        return nil
    }
}

// Access is always explicit, with only one operation at a time in Studio.
@MainActor final class ChatPlan {
    private let prefs:UserDefaults
    private var profile:Registration?

    init(prefs:UserDefaults = .standard,profile:Registration? = nil) {
        self.prefs = prefs
        self.profile = profile
    }
    var accounts:[String:String] { prefs.dictionary(forKey:"studioAccounts") as? [String:String] ?? [:] }
    var label:String? { profile?.label }
    var activeID:String? { prefs.string(forKey:"studioClient") }
    // Ignore any leftover credentials if the process exits during revocation
    // or the Keychain becomes locked before the scrubbed record is saved.
    private var pendingSignOut:Set<String> {
        get { Set(prefs.stringArray(forKey:"studioSignOutPending") ?? []) }
        set { prefs.set(newValue.sorted(),forKey:"studioSignOutPending") }
    }
    private var host:String {
        if let saved = prefs.string(forKey:"studioHost") { return saved }
        let id = "urn:uuid:" + UUID().uuidString.lowercased()
        prefs.set(id,forKey:"studioHost")
        return id
    }
    func connect(id:String?,reauthorize:Bool = false) async throws {
        var saved = try id.map(Registration.load)
        if let id, pendingSignOut.contains(id) { saved?.clearTokens() }
        if !reauthorize, let saved, saved.authorized {
            profile = saved
            prefs.set(saved.client,forKey:"studioClient")
            return
        }
        let listener = try LoginCallback()
        let attempt = PlanLogin.Attempt(client:saved?.client,redirect:listener.redirect,hostID:host)
        guard NSWorkspace.shared.open(try attempt.url(hint:saved?.signInHint)) else { throw StudioError("Couldn’t open your browser.") }
        let (code,client) = try await listener.receive(attempt)
        guard saved != nil || accounts[client] == nil else { throw PlanLogin.invalid }
        let request = PlanLogin.post(["grant_type":"authorization_code","client_id":client,"code":code,
                                      "redirect_uri":listener.redirect,"code_verifier":attempt.verifier,"resource":PlanLogin.resource])
        let token = try await NetworkSession.object(request)
        guard let identity = token["id_token"] as? String,let access = token["access_token"] as? String,
              let lifetime = token["expires_in"] as? Double, lifetime > 0 else { throw PlanLogin.invalid }
        let jwks = try await NetworkSession.object(URLRequest(url:URL(string:PlanLogin.issuer+"/.well-known/jwks.json")!))
        let claims = try PlanLogin.verifiedClaims(identity,keys:jwks["keys"] as? [[String:Any]] ?? [])
        let subject = try PlanLogin.validateClaims(claims,client:client,nonce:attempt.nonce,subject:saved?.subject)
        let label = (claims["email"] as? String ?? "ChatGPT") + " · " + client.suffix(5)
        let next = Registration(client:client,subject:subject,label:label,identity:identity,access:access,
            refresh:token["refresh_token"] as? String,expires:Date().addingTimeInterval(lifetime),scopes:token["scope"] as? String ?? "")
        try Task.checkCancellation()
        try next.save()
        pendingSignOut.remove(client)
        var known = accounts
        known[client] = label
        prefs.set(known,forKey:"studioAccounts")
        guard next.authorized else { throw StudioError("Grant ChatGPT plan usage when you reconnect to use this account.") }
        prefs.set(client,forKey:"studioClient")
        profile = next
    }
    // Stop use immediately, try revocation, then clear every token even
    // when offline. The verified subject stays bound to the issued client.
    func signOut(save:(Registration) throws -> Void = { try $0.save() },
                 revoke:(URLRequest) async throws -> Int = { request in
                     let (_,response) = try await NetworkSession.session.data(for:request)
                     return (response as? HTTPURLResponse)?.statusCode ?? 0
                 }) async throws -> Bool {
        guard var current = profile else { return true }
        let refresh = current.refresh
        profile = nil
        pendingSignOut.insert(current.client)
        prefs.removeObject(forKey:"studioClient")
        var confirmed = refresh == nil
        if let refresh {
            var request = PlanLogin.post(["token":refresh,"token_type_hint":"refresh_token",
                                          "client_id":current.client],to:"revoke")
            request.timeoutInterval = 6
            for attempt in 0..<2 {
                let status = (try? await revoke(request)) ?? 0
                if status == 200 { confirmed = true; break }
                guard attempt == 0, status == 0 || (500...599).contains(status), !Task.isCancelled else { break }
                do { try await Task.sleep(for:.milliseconds(350)) } catch { break }
            }
        }
        current.clearTokens()
        do {
            try save(current)
            pendingSignOut.remove(current.client)
        } catch {
            throw StudioError("Couldn’t clear Keychain. Remove this app’s ChatGPT entry in Keychain Access and disconnect in ChatGPT Settings.")
        }
        return confirmed
    }

    private func access() async throws -> String {
        guard var current = profile,current.authorized else { throw StudioError("Connect a ChatGPT plan first.") }
        if current.expires.timeIntervalSinceNow < 90 {
            guard let refresh = current.refresh else { throw StudioError("Reconnect your ChatGPT account.") }
            let result = try await NetworkSession.object(PlanLogin.post(["grant_type":"refresh_token","client_id":current.client,
                                                                       "refresh_token":refresh,"resource":PlanLogin.resource]))
            guard let token = result["access_token"] as? String,let lifetime = result["expires_in"] as? Double else { throw PlanLogin.invalid }
            current.access = token
            current.refresh = result["refresh_token"] as? String ?? refresh
            current.expires = Date().addingTimeInterval(lifetime)
            current.scopes = result["scope"] as? String ?? current.scopes
            try current.save()
            profile = current
            guard current.authorized else { throw StudioError("Reconnect and allow ChatGPT plan usage.") }
        }
        return current.access
    }
    func models() async throws -> [ModelOption] {
        var req = URLRequest(url:URL(string:PlanLogin.resource+"/models")!)
        req.setValue("Bearer " + (try await access()),forHTTPHeaderField:"Authorization")
        let result = try await NetworkSession.object(req)
        let list = (result["models"] as? [[String:Any]] ?? []).compactMap { row -> ModelOption? in
            guard row["visibility"] as? String == "list",let id = row["slug"] as? String else { return nil }
            return ModelOption(id:id,label:row["display_name"] as? String ?? id)
        }
        guard !list.isEmpty else { throw StudioError("No models available for this account. Check plan access.") }
        return list
    }
    func generate(_ prompt:String,model:String,viaCodex:Bool) async throws -> Recipe {
        let bearer = try await access()
        if viaCodex { return try await CodexSession.generate(prompt,model:model,bearer:bearer) }
        var req = URLRequest(url:URL(string:PlanLogin.resource+"/responses")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("Bearer " + bearer,forHTTPHeaderField:"Authorization")
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject:[
            "model":model,"store":false,"stream":true,"instructions":Recipe.instruction,
            "input":[["role":"user","content":prompt]]
        ])
        let (bytes,response) = try await NetworkSession.session.bytes(for:req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw StudioError("Check your ChatGPT plan limits and model access.") }
        var stream = PlanStream()
        for try await line in bytes.lines {
            if let text = try stream.consume(line) { return try Recipe.generated(text) }
        }
        throw StudioError("Connection interrupted. Your draft is unchanged.")
    }
}
