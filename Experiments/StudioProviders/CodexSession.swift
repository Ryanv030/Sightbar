import Foundation
import Security

// Official app-server transport for ChatGPT plan usage. A fresh process gets
// the short-lived access token. No CLI login, inherited providers or projects.
enum CodexSession {
    static let provider = "openai_chatgpt_plan"
    static let failure = StudioError("Codex couldn’t finish. Check the installed version and plan, or use ChatGPT directly.")
    static func executable() throws -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for path in [home+"/.local/bin/codex","/opt/homebrew/bin/codex","/usr/local/bin/codex","/Applications/ChatGPT.app/Contents/Resources/codex"] {
            let url = URL(fileURLWithPath:path).resolvingSymlinksInPath()
            guard FileManager.default.isExecutableFile(atPath:url.path) else { continue }
            var code:SecStaticCode?, rule:SecRequirement?
            let req = #"anchor apple generic and certificate leaf[subject.OU] = "2DC432GLL2" and identifier "codex""#
            guard SecStaticCodeCreateWithPath(url as CFURL,[],&code) == errSecSuccess,let code,
                  SecRequirementCreateWithString(req as CFString,[],&rule) == errSecSuccess,let rule,
                  SecStaticCodeCheckValidity(code,[],rule) == errSecSuccess else { continue }
            return url
        }
        throw StudioError("Install the OpenAI-signed Codex CLI, or choose ChatGPT directly.")
    }
    static func generate(_ prompt:String,model:String,bearer:String) async throws -> Recipe {
        guard let result = try await run(prompt,model:model,bearer:bearer) else { throw failure }
        return result
    }
    // A nil prompt stops after thread/start for a no-inference smoke test.
    static func run(_ prompt:String?,model:String,bearer:String) async throws -> Recipe? {
        let process = Process(), input = Pipe(), output = Pipe()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? FileManager.default.removeItem(at:temp) }
        process.executableURL = try executable()
        process.currentDirectoryURL = temp
        process.environment = ["HOME":temp.path,"CODEX_HOME":temp.path,"TMPDIR":temp.path,"PATH":"/usr/bin:/bin","ACCESS_TOKEN":bearer]
        let overrides = ["model_provider=\"\(provider)\"","model_providers.\(provider).name=\"ChatGPT plan\"",
            "model_providers.\(provider).base_url=\"\(PlanLogin.resource)\"","model_providers.\(provider).env_key=\"ACCESS_TOKEN\"",
            "model_providers.\(provider).wire_api=\"responses\"","model_providers.\(provider).requires_openai_auth=false",
            "model_providers.\(provider).supports_websockets=false","web_search=\"disabled\"","features.shell_tool=false",
            "features.unified_exec=false","features.hooks=false","features.apps=false","features.plugins=false",
            "features.multi_agent=false","features.multi_agent_v2=false","features.shell_snapshot=false",
            "shell_environment_policy.inherit=\"none\"","analytics.enabled=false","history.persistence=\"none\""]
        process.arguments = ["app-server","--listen","stdio://"] + overrides.flatMap { ["-c",$0] }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline:.now()+120,execute:timeout)
        defer {
            timeout.cancel()
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        func send(_ method:String,_ id:Int?,_ params:[String:Any]) throws {
            var obj:[String:Any] = ["method":method,"params":params]
            if let id { obj["id"] = id }
            try input.fileHandleForWriting.write(contentsOf:JSONSerialization.data(withJSONObject:obj) + Data([10]))
        }
        try send("initialize",1,["clientInfo":["name":"Sightbar","title":"Sightbar","version":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "dev"]])
        return try await withTaskCancellationHandler {
            var text = ""
            for try await line in output.fileHandleForReading.bytes.lines {
                try Task.checkCancellation()
                guard let obj = try JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any],
                      obj["error"] == nil else { throw failure }
                let params = obj["params"] as? [String:Any] ?? [:]
                if let method = obj["method"] as? String {
                    guard obj["id"] == nil else { throw failure } // never authorize a tool
                    if method == "item/agentMessage/delta" {
                        text += params["delta"] as? String ?? ""
                        if text.utf8.count > 16384 { throw failure }
                    } else if method == "item/completed",let item = params["item"] as? [String:Any],
                              item["type"] as? String == "agentMessage", let complete = item["text"] as? String {
                        text = complete
                    } else if method == "turn/completed" {
                        guard let turn = params["turn"] as? [String:Any],turn["status"] as? String == "completed" else { throw failure }
                        return try Recipe.generated(text)
                    }
                } else if let id = obj["id"] as? Int {
                    guard let result = obj["result"] as? [String:Any] else { throw failure }
                    if id == 1 {
                        try send("initialized",nil,[:])
                        try send("thread/start",2,["cwd":temp.path,"ephemeral":true,"model":model,"modelProvider":provider,
                            "approvalPolicy":"never","sandbox":"read-only",
                            "baseInstructions":Recipe.instruction + "\nDo not invoke tools, access files or run commands."])
                    } else if id == 2 {
                        guard result["modelProvider"] as? String == provider,
                              let sandbox = result["sandbox"] as? [String:Any],sandbox["type"] as? String == "readOnly",
                              sandbox["networkAccess"] as? Bool != true,
                              let thread = result["thread"] as? [String:Any],let threadID = thread["id"] as? String else { throw failure }
                        guard let prompt else { return nil }
                        try send("turn/start",3,["threadId":threadID,"input":[["type":"text","text":prompt]]])
                    }
                }
            }
            throw failure
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}
