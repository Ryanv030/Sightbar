import SwiftUI
import Carbon.HIToolbox
import UniformTypeIdentifiers

@MainActor final class StudioModel:ObservableObject {
    @Published var design = Recipe.blank
    @Published private(set) var editing:UUID?
    @Published private(set) var designing = false
    @Published private(set) var template:Recipe?
    func showEditor() { template = nil }
    @Published private(set) var awaitingReply = false
    // Keep the text here while the popover closes on the trip to chat.
    @Published private(set) var replyText = ""
    var canPreviewReply:Bool { !replyText.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    @Published private(set) var message:String?
    @Published private(set) var error = false
    @Published private(set) var previous:Recipe?
    var fileDialog = false

    // A nil design opens the welcome page. An explicit blank opens the editor.
    func start(_ id:UUID? = nil,design:Recipe? = nil) {
        self.design = design ?? .blank
        designing = design != nil
        editing = id
        // Saved designs predate templates. Preserve the simpler view after a rename or recolor.
        template = design.flatMap { draft in
            Recipe.starters.first { $0.readings == draft.readings && $0.actions == draft.actions }
        }
        previous = nil
        cancelReply()
    }
    func revise(_ design:Recipe) {
        showEditor()
        previous = self.design.valid ? self.design : nil
        self.design = design
        designing = true
        cancelReply()
    }

    func cancelReply() {
        awaitingReply = false
        replyText = ""
        message = nil
        error = false
    }

    // Let macOS handle selection and normal copy/paste inside either editor.
    func clipboardShortcut(_ event:NSEvent,editingText:Bool,board:NSPasteboard = .general) -> Bool {
        guard !fileDialog, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return false }
        if awaitingReply && (event.keyCode == kVK_Return || event.keyCode == kVK_ANSI_KeypadEnter) {
            if !event.isARepeat { previewReply() }
            return true
        }
        guard !editingText else { return false }
        switch event.charactersIgnoringModifiers {
        case "c": if !event.isARepeat { copyForAgent(to:board) }
        case "v": if !event.isARepeat { pasteDesign(from:board) }
        default: return false
        }
        return true
    }

    private var prompt:String { WidgetTools.prompt(for:designing && design != .blank ? design : nil) }

    func copyForAgent(to board:NSPasteboard = .general) {
        board.clearContents()
        guard board.setString(prompt,forType:.string) else {
            error = true
            message = "Couldn’t copy the prompt. Try again."
            return
        }
        message = awaitingReply ? "Prompt copied again." : nil
        error = false
        awaitingReply = true
    }

    func updateReply(_ text:String) {
        replyText = text
        message = nil
        error = false
    }

    func previewReply() {
        guard awaitingReply, canPreviewReply else { return }
        preview(replyText)
    }

    func pasteDesign(from board:NSPasteboard = .general) {
        guard let text = board.string(forType:.string), !text.isEmpty else {
            message = "Copy the widget code from your chat, then paste it here."
            error = true
            return
        }
        if awaitingReply { updateReply(text) }
        else { preview(text) }
    }

    private func preview(_ text:String) {
        do { revise(try Recipe.generated(text)) }
        catch {
            message = text == prompt ? "That’s the prompt. Send it to your assistant, then paste its reply here." : error.localizedDescription
            self.error = true
        }
    }

    func importDesign() {
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.json]
        dialog.level = .init(rawValue:NSWindow.Level.popUpMenu.rawValue+1)
        fileDialog = true
        defer { fileDialog = false }
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        do {
            let design = try WidgetTools.load(url)
            start(design:design)
            showEditor()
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
