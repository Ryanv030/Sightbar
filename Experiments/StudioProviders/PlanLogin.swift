import AppKit
import CryptoKit
import Security

// https://developers.openai.com/siwc/token-sharing-open-source
// A Sightbar-only OAuth registration. No CLI credentials, shared token
// caches, API keys or private chat endpoints are involved.
enum PlanLogin {
    static let resource = "https://api.openai.com/v1"
    static let issuer = "https://auth.openai.com"
    static let planScope = "chatgpt.tokens.use.direct"
    static let dynamic = "dynamic_agent_client"
    static let invalid = StudioError("Couldn’t verify ChatGPT sign-in. Try again.")
    static func base64(_ data:Data) -> String {
        data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
    }
    static func decode(_ part:String) throws -> Data {
        var s = part.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        s += String(repeating:"=",count:(4-s.count%4)%4)
        guard let d = Data(base64Encoded:s) else { throw invalid }
        return d
    }
    static func random() -> String { base64(Data((0..<32).map { _ in UInt8.random(in:0...255) })) }
    static func encode(_ values:[String:String]) -> String {
        let safe = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return values.sorted { $0.key < $1.key }.map { key,value in
            key + "=" + (value.addingPercentEncoding(withAllowedCharacters:safe) ?? "")
        }.joined(separator:"&")
    }
    struct Attempt {
        let state = random()
        let verifier = random()
        let nonce = random()
        let client:String?
        let redirect:String
        let hostID:String
        func url(hint:String?) throws -> URL {
            var args = ["client_id":client ?? dynamic,"response_type":"code",
                        "redirect_uri":redirect,"resource":resource,"ext_agent_host_id":hostID,
                        "scope":"openid profile email offline_access resource.invoke "+planScope,
                        "state":state,"nonce":nonce,"code_challenge_method":"S256",
                        "code_challenge":base64(Data(SHA256.hash(data:Data(verifier.utf8))))]
            if client == nil { args["agent_name_hint"] = "Sightbar" }
            else { args["id_token_hint"] = hint }
            guard let url = URL(string:issuer+"/api/accounts/authorize?"+encode(args)) else { throw invalid }
            return url
        }
        func result(_ path:String) throws -> (String,String) {
            guard let parts = URLComponents(string:path),parts.path == "/auth/callback",parts.host == nil,
                  let items = parts.queryItems, Set(items.map(\.name)).count == items.count else { throw invalid }
            func get(_ key:String) -> String? { items.first { $0.name == key }?.value }
            guard get("state") == state else { throw invalid }
            if get("error") != nil { throw StudioError("Sign-in declined. Local widgets are still available.") }
            guard let code = get("code"), !code.isEmpty,let id = get("client_id") ?? client,
                  !id.isEmpty,id != dynamic,client == nil || id == client else { throw invalid }
            return (code,id)
        }
    }
    static func validateClaims(_ claims:[String:Any],client:String,nonce:String,subject:String?) throws -> String {
        let aud = claims["aud"] as? [String] ?? [claims["aud"] as? String ?? ""]
        guard claims["iss"] as? String == issuer, aud.contains(client),
              aud.count == 1 || claims["azp"] as? String == client,
              (claims["exp"] as? Double ?? 0) > Date().timeIntervalSince1970,
              claims["nonce"] as? String == nonce, let sub = claims["sub"] as? String, !sub.isEmpty,
              subject == nil || sub == subject else { throw invalid }
        return sub
    }
    private static func der(_ tag:UInt8,_ data:Data) -> Data {
        let n = data.count
        let size:[UInt8] = n < 128 ? [UInt8(n)] : n < 256 ? [129,UInt8(n)] : [130,UInt8(n>>8),UInt8(n&255)]
        return Data([tag]+size)+data
    }
    static func verifiedClaims(_ token:String,keys:[[String:Any]]) throws -> [String:Any] {
        let parts = token.components(separatedBy:".")
        guard parts.count == 3,let header = try JSONSerialization.jsonObject(with:decode(parts[0])) as? [String:Any],
              header["alg"] as? String == "RS256",let kid = header["kid"] as? String,
              let key = keys.first(where:{ $0["kid"] as? String == kid && $0["kty"] as? String == "RSA" }),
              let n = key["n"] as? String, let e = key["e"] as? String else { throw invalid }
        func integer(_ s:String) throws -> Data {
            let data = try decode(s)
            guard !data.isEmpty, data.count <= 1024 else { throw invalid }
            return der(2,data[0] >= 128 ? Data([0])+data : data)
        }
        let encoded = try der(48,integer(n)+integer(e))
        let attributes:[CFString:Any] = [kSecAttrKeyType:kSecAttrKeyTypeRSA,kSecAttrKeyClass:kSecAttrKeyClassPublic]
        guard let pub = SecKeyCreateWithData(encoded as CFData,attributes as CFDictionary,nil),
              SecKeyVerifySignature(pub,.rsaSignatureMessagePKCS1v15SHA256,Data((parts[0]+"."+parts[1]).utf8) as CFData,
                                    try decode(parts[2]) as CFData,nil),
              let claims = try JSONSerialization.jsonObject(with:decode(parts[1])) as? [String:Any] else { throw invalid }
        return claims
    }
    static func post(_ fields:[String:String],to endpoint:String = "token") -> URLRequest {
        var request = URLRequest(url:URL(string:issuer+"/api/accounts/oauth/"+endpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        request.httpBody = Data(encode(fields).utf8)
        return request
    }
}

// Bind an ephemeral port on IPv4 loopback only. Non-blocking reads allow
// cancellation without leaving a listening socket behind.
final class LoginCallback {
    private let fd:Int32
    let redirect:String
    init() throws {
        let socketFD = socket(AF_INET,SOCK_STREAM,0)
        guard socketFD >= 0 else { throw PlanLogin.invalid }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to:&addr) { ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1) { p -> Bool in
                bind(socketFD,p,size) == 0 && listen(socketFD,4) == 0 &&
                getsockname(socketFD,p,&size) == 0 && fcntl(socketFD,F_SETFL,O_NONBLOCK) == 0
            }
        }
        guard ok else { close(socketFD); throw StudioError("Couldn’t open the local sign-in callback.") }
        fd = socketFD
        redirect = "http://127.0.0.1:\(UInt16(bigEndian:addr.sin_port))/auth/callback"
    }
    deinit { close(fd) }
    func receive(_ attempt:PlanLogin.Attempt) async throws -> (String,String) {
        let deadline = Date().addingTimeInterval(240)
        while Date() < deadline {
            try await Task.sleep(for:.milliseconds(80))
            let client = accept(fd,nil,nil)
            guard client >= 0 else { continue }
            defer { close(client) }
            var one:Int32 = 1
            setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&one,socklen_t(MemoryLayout<Int32>.size))
            guard fcntl(client,F_SETFL,O_NONBLOCK) == 0 else { continue }
            var bytes = Data(),buf = [UInt8](repeating:0,count:4096)
            let limit = Date().addingTimeInterval(2)
            while bytes.count < 16384 && Date() < limit {
                let n = recv(client,&buf,buf.count,0)
                if n > 0 { bytes.append(contentsOf:buf.prefix(n)) }
                if n == 0 || bytes.range(of:Data("\r\n\r\n".utf8)) != nil { break }
                try await Task.sleep(for:.milliseconds(20))
            }
            let lines = String(decoding:bytes,as:UTF8.self).components(separatedBy:"\r\n")
            let request = lines.first?.split(separator:" ") ?? []
            guard request.count == 3,request[0] == "GET",request[1].hasPrefix("/auth/callback?"),
                  lines.contains(where:{ $0.lowercased() == "host: " + redirect.dropFirst(7).split(separator:"/")[0] }) else { continue }
            let path = String(request[1])
            guard URLComponents(string:path)?.queryItems?.contains(where:{ $0.name == "state" && $0.value == attempt.state }) == true else { continue }
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\nReturn to Sightbar to check your connection. You can close this tab."
            _ = response.withCString { send(client,$0,response.utf8.count,0) }
            return try attempt.result(path)
        }
        throw StudioError("Sign-in timed out. Start again when ready.")
    }
}
