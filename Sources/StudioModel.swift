import SwiftUI
import UniformTypeIdentifiers

@MainActor final class StudioModel:ObservableObject {
    enum Provider:String,CaseIterable { case local = "Local", chat = "ChatGPT", codex = "Codex" }
    @Published var design = Recipe.blank
    @Published var editing:UUID?
    @Published var prompt = ""
    @Published var provider = Provider.local
    @Published var model = ""
    @Published private(set) var models:[ModelOption] = []
    @Published private(set) var message:String?
    @Published private(set) var busy = false
    @Published private(set) var previous:Recipe?
    @Published private(set) var error = false
    @Published var hasDraft = false
    var fileDialog = false
    var onReturn:(() -> Void)?
    let plan = ChatPlan()
    let local = LocalModel()
    private var work:Task<Void,Never>?
    var connected:Bool { provider == .local || plan.label != nil }
    func start(_ id:UUID? = nil,design:Recipe? = nil) {
        guard !busy else { return }
        self.design = design ?? Recipe.blank
        editing = id
        previous = nil
        hasDraft = design != nil
        prompt = ""
        message = nil
        error = false
    }
    func revise(_ design:Recipe) {
        previous = self.design.valid ? self.design : nil
        self.design = design
        hasDraft = true
        message = nil
        error = false
    }
    func choose(_ provider:Provider) {
        guard !busy else { return }
        if (self.provider == .local) != (provider == .local) { models = []; model = "" }
        self.provider = provider
        message = nil
        error = false
        if provider != .local && plan.label != nil && models.isEmpty { load() }
    }
    func shutdown() {
        work?.cancel()
        local.stop()
    }
    func cancel() { work?.cancel() }
    private func run(_ title:String,reportCancellation:Bool = true,action:@escaping @MainActor () async throws -> String) {
        guard !busy else { return }
        busy = true
        message = title
        error = false
        work = Task {
            defer { work = nil; busy = false }
            do {
                let response = try await action()
                message = reportCancellation && Task.isCancelled ? "Stopped." : response
            } catch {
                self.error = !reportCancellation || !Task.isCancelled
                message = reportCancellation && Task.isCancelled ? "Stopped. Your draft is still here." : error.localizedDescription
            }
        }
    }
    private func list() async throws {
        let choices = try await (provider == .local ? local.start() : plan.models())
        try Task.checkCancellation()
        models = choices
        if !models.contains(where:{ $0.id == model }) { model = choices.first?.id ?? "" }
    }
    func load() {
        run("Finding models…") { [self] in
            try await list()
            return provider == .local ? "Ollama is ready on this Mac." : "ChatGPT plan connected."
        }
    }
    func signIn(id:String?,renew:Bool = false) {
        run("Finish sign-in in your browser…") { [self] in
            defer { if !Task.isCancelled { onReturn?() } }
            models = []
            model = ""
            try await plan.connect(id:id,reauthorize:renew)
            try await list()
            return "Connected. Requests use your ChatGPT plan or available credits."
        }
    }
    func signOut() {
        run("Signing out…",reportCancellation:false) { [self] in
            defer { models = []; model = "" }
            guard try await plan.signOut() else {
                throw StudioError("Signed out locally. Revocation unconfirmed. Disconnect in ChatGPT Settings.")
            }
            return "Signed out of ChatGPT."
        }
    }
    func generate() {
        let request = prompt.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !request.isEmpty, request.count <= 1800, connected else { return }
        let text = Recipe.prompt(request,previous:hasDraft && design != .blank ? design : nil)
        run(provider == .local ? "Building on your Mac…" : "Building with \(provider.rawValue)…") { [self] in
            if model.isEmpty { try await list() }
            try Task.checkCancellation()
            let next:Recipe
            if provider == .local { next = try await local.generate(text,model:model) }
            else { next = try await plan.generate(text,model:model,viaCodex:provider == .codex) }
            try Task.checkCancellation()
            revise(next)
            prompt = ""
            return "Ready to preview. Ask for changes or edit the controls below."
        }
    }
    func importDesign() {
        guard !busy else { return }
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.json]
        dialog.level = .init(rawValue:NSWindow.Level.popUpMenu.rawValue+1)
        fileDialog = true
        defer { fileDialog = false }
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        do {
            let file = try FileHandle(forReadingFrom:url)
            defer { try? file.close() }
            let design = try Recipe.parse(file.read(upToCount:8193) ?? Data())
            start(design:design)
            message = "Imported for review. Save to install."
        } catch { message = error.localizedDescription; self.error = true }
    }
    func export(_ design:Recipe) {
        guard design.valid else { return }
        let dialog = NSSavePanel()
        dialog.allowedContentTypes = [.json]
        dialog.nameFieldStringValue = "Sightbar Widget.json"
        dialog.level = .init(rawValue:NSWindow.Level.popUpMenu.rawValue+1)
        fileDialog = true
        defer { fileDialog = false }
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        do {
            try design.json.write(to:url,options:.atomic)
            message = "Saved a portable widget. Live values stay on this Mac."
            error = false
        } catch { message = "Couldn’t save that file."; self.error = true }
    }
}
