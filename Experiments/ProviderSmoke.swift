import Foundation

// Opt-in checks. No hardware changes, real OAuth credentials, cloud model
// requests, or access to the user's normal Codex configuration.
@main struct Smoke {
    @MainActor static func main() async throws {
        let listener = try LoginCallback()
        let attempt = PlanLogin.Attempt(client:nil,redirect:listener.redirect,hostID:"urn:uuid:"+UUID().uuidString)
        async let result = listener.receive(attempt)
        let endpoint = listener.redirect + "?state=" + attempt.state + "&client_id=fixture&code=test"
        let (_,response) = try await NetworkSession.session.data(from:URL(string:endpoint)!)
        let (code,id) = try await result
        precondition((response as? HTTPURLResponse)?.statusCode == 200 && code == "test" && id == "fixture")
        print("Loopback callback passed.")
        if CommandLine.arguments.contains("--codex") {
            _ = try await CodexSession.run(nil,model:"gpt-5.4",bearer:"local-initialization-test")
            print("Codex initialization and read-only session passed. No turn started.")
        }
        if CommandLine.arguments.contains("--local") {
            let local = LocalModel()
            defer { local.stop() }
            let options = try await local.start()
            let model = options[0]
            print("Running two local requests with",model.label)
            let initial = Recipe.prompt("Create a blue AirPods battery and volume widget with a Bluetooth control and warn below 20 percent",previous:nil)
            let first = try await local.generate(initial,model:model.id)
            let next = try await local.generate(Recipe.prompt("Change the tint to lime and add mute",previous:first),model:model.id)
            print(String(decoding:first.json,as:UTF8.self))
            print(String(decoding:next.json,as:UTF8.self))
            precondition(first.valid && next.valid)
            print("Both local designs passed validation. Check the choices above for accuracy.")
        }
    }
}
