import Foundation

final class StudioNetwork: NSObject, URLSessionTaskDelegate {
    static let session:URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 150
        return URLSession(configuration:config,delegate:StudioNetwork(),delegateQueue:nil)
    }()
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    static func request(_ req:URLRequest) async throws -> Data {
        let (data,response) = try await session.data(for:req)
        guard let http = response as? HTTPURLResponse else { throw StudioError("Missing server response.") }
        switch http.statusCode {
        case 200..<300: return data
        case 401,403: throw StudioError("Access denied. Check the selected account and plan permission.")
        case 429: throw StudioError("Usage limit reached. Wait for a reset or switch to Local.")
        default: throw StudioError("The service rejected this request (\(http.statusCode)). Check the selected model or sign in again.")
        }
    }
    static func object(_ request:URLRequest) async throws -> [String:Any] {
        let data = try await self.request(request)
        guard let result = try JSONSerialization.jsonObject(with:data) as? [String:Any] else {
            throw StudioError("Unexpected response.")
        }
        return result
    }
}

struct ModelOption:Identifiable,Equatable {
    let id:String
    let label:String
}

// A dedicated loopback process keeps model selection independent of a
// user's OLLAMA_HOST and blocks Ollama cloud offloading.
@MainActor final class LocalModel {
    private var process:Process?
    private var port:Int = 0
    private func api(_ route:String, _ payload:[String:Any]? = nil, timeout:Double = 15) async throws -> [String:Any] {
        guard let process, process.isRunning else { throw StudioError("Start the local model service again.") }
        var req = URLRequest(url:URL(string:"http://127.0.0.1:\(port)/api/"+route)!)
        req.timeoutInterval = timeout
        if let payload {
            req.httpMethod = "POST"
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:payload)
        }
        return try await StudioNetwork.object(req)
    }
    func stop() {
        if let process, process.isRunning { process.terminate() }
        process = nil
    }
    func start() async throws -> [ModelOption] {
        if process?.isRunning != true {
            let apps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
            let releases = (try? FileManager.default.contentsOfDirectory(atPath:apps.path)) ?? []
            let standalone = releases.filter { $0.range(of:"^ollama-[0-9]+[.][0-9]+[.][0-9]+$",options:.regularExpression) != nil }
                .sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map { apps.appendingPathComponent($0+"/ollama").path }
            let paths = standalone + ["/Applications/Ollama.app/Contents/Resources/ollama","/opt/homebrew/bin/ollama","/usr/local/bin/ollama"]
            guard let path = paths.first(where:FileManager.default.isExecutableFile(atPath:)) else {
                throw StudioError("Install Ollama and a local chat model first.")
            }
            let child = Process()
            port = Int.random(in:49152...65535)
            child.executableURL = URL(fileURLWithPath:path)
            child.arguments = ["serve"]
            child.environment = ["HOME":FileManager.default.homeDirectoryForCurrentUser.path,
                                 "PATH":"/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin",
                                 "OLLAMA_HOST":"127.0.0.1:\(port)","OLLAMA_NO_CLOUD":"1","OLLAMA_KEEP_ALIVE":"1m"]
            child.standardOutput = FileHandle.nullDevice
            child.standardError = FileHandle.nullDevice
            try child.run()
            process = child
        }
        for _ in 0..<50 {
            try Task.checkCancellation()
            try await Task.sleep(for:.milliseconds(130))
            if let response = try? await api("tags",timeout:1), let entries = response["models"] as? [[String:Any]] {
                let choices = entries.compactMap { info -> ModelOption? in
                    guard let id = info["name"] as? String, !id.lowercased().contains("cloud"),
                          info["remote_host"] == nil, info["remote_model"] == nil else { return nil }
                    return ModelOption(id:id,label:id)
                }
                guard !choices.isEmpty else { throw StudioError("Install a local Ollama chat model, then reload.") }
                return choices
            }
        }
        throw StudioError("Ollama couldn’t start locally. Check the installed version.")
    }

    func generate(_ prompt:String,model:String) async throws -> Recipe {
        let info = try await api("show",["model":model],timeout:30)
        guard !model.lowercased().contains("cloud"), info["remote_host"] == nil, info["remote_model"] == nil,
              (info["capabilities"] as? [String] ?? ["completion"]).contains("completion") else {
            throw StudioError("Select a local model that supports chat.")
        }
        let payload:[String:Any] = ["model":model,"stream":false,"format":"json",
            "options":["temperature":0,"num_predict":1024,"num_ctx":4096],
            "messages":[["role":"system","content":Recipe.instruction],["role":"user","content":prompt]]]
        let result = try await api("chat",payload,timeout:140)
        guard result["done"] as? Bool == true,let message = result["message"] as? [String:Any],
              let text = message["content"] as? String else { throw StudioError("Local generation didn’t finish.") }
        return try Recipe.generated(text)
    }
}
