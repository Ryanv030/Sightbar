import AppKit
import Carbon.HIToolbox

// Exercise the beta handoff without network access, account sign-in, or
// reading or replacing the user's general clipboard.
@main struct Smoke {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        let studio = StudioModel()
        let suite = "SightbarHandoff-" + UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let bar = WidgetLibrary(defaults:prefs,entries:[])
        func paste(_ reply:String) {
            clipboard.clearContents()
            precondition(clipboard.setString(reply,forType:.string))
            studio.pasteDesign(from:clipboard)
            if studio.awaitingReply {
                precondition(studio.replyText == reply && !studio.error)
                studio.previewReply()
            }
        }

        func shortcut(_ key:String,editingText:Bool = false,flags:NSEvent.ModifierFlags = .command) -> Bool {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
                windowNumber:0,context:nil,characters:key,charactersIgnoringModifiers:key,
                isARepeat:false,keyCode:UInt16(key == "c" ? kVK_ANSI_C : key == "v" ? kVK_ANSI_V : kVK_Return))!
            return studio.clipboardShortcut(event,editingText:editingText,board:clipboard)
        }
        precondition(!shortcut("c",editingText:true) && !shortcut("c",flags:[.shift,.command]))
        precondition(shortcut("c"))
        let prompt = clipboard.string(forType:.string)!
        precondition(!studio.designing && studio.awaitingReply && prompt == WidgetTools.guide)
        precondition(studio.replyText.isEmpty && !studio.canPreviewReply)
        precondition(shortcut("\r",editingText:true) && studio.awaitingReply && !studio.error)
        precondition(prompt.contains("Preview widget"))
        precondition(prompt.contains("2–3") && prompt.contains("entirely in this chat"))
        precondition(prompt.contains("which apps or devices, if any") && prompt.contains("only built-in Mac readings"))
        precondition(prompt.contains(String(decoding:Recipe.dateAndTime.json,as:UTF8.self)))
        precondition(!prompt.contains(String(decoding:Recipe.whisper.json,as:UTF8.self)))
        precondition(Recipe.Reading.allCases.allSatisfy { prompt.contains($0.rawValue + "=") })
        precondition(Recipe.Action.allCases.allSatisfy { prompt.contains($0.rawValue + "=") })
        precondition(prompt.contains("microphone") && prompt.contains("notifications"))
        precondition(!prompt.contains(NSHomeDirectory()) && !prompt.contains("http"))
        // The prompt includes an example. Pasting it accidentally cannot install it.
        precondition(!shortcut("v",editingText:true) && !studio.error)
        precondition(shortcut("v"))
        precondition(studio.replyText == prompt && !studio.error && !studio.designing)
        studio.previewReply()
        precondition(studio.error && studio.awaitingReply && studio.design == .blank && studio.replyText == prompt)
        studio.updateReply("   \n")
        precondition(!studio.error && !studio.canPreviewReply)

        let reply = #"{"title":"Call prep","tint":"sky","symbol":"headphones","readings":["airpods","volume","clock"],"actions":["mute","openApp"],"warnBelow":20}"#
        let block = "```json\n" + reply + "\n```"
        let response = "Here's your widget.\n\n" + block + "\n\nChoose the app on your Mac."
        studio.updateReply(response)
        precondition(!shortcut("c",editingText:true) && !shortcut("v",editingText:true))
        clipboard.clearContents()
        studio.copyForAgent(to:clipboard)
        precondition(studio.canPreviewReply && studio.replyText == response && clipboard.string(forType:.string) == prompt)
        precondition(!shortcut("\r",editingText:true,flags:[]) && studio.awaitingReply)
        precondition(shortcut("\r",editingText:true) && studio.replyText.isEmpty)
        let custom = studio.design
        precondition(!studio.error && studio.designing && !studio.awaitingReply)
        precondition(custom.title == "Call prep" && custom.symbol == "headphones" && custom.actions == [.mute,.openApp])
        precondition(bar.saved.isEmpty && bar.enabled.isEmpty && studio.editing == nil)
        let id = UUID()
        let item = bar.install(custom,id:id,pin:true,grants:custom.permissions)
        precondition(item == .custom(id) && bar.binding(id) == nil && bar.enabled.isEmpty)
        bar.bind("org.example.localonly",to:id)
        studio.start(id,design:custom)
        studio.copyForAgent(to:clipboard)
        let revision = clipboard.string(forType:.string)!
        precondition(revision.contains("Call prep") && !revision.contains("org.example.localonly") && !revision.contains(id.uuidString))
        precondition(!revision.contains("\"grants\""))
        studio.updateReply("unfinished code")
        studio.cancelReply()
        precondition(!studio.awaitingReply && studio.replyText.isEmpty && studio.design == custom && studio.editing == id)
        studio.copyForAgent(to:clipboard)
        precondition(studio.replyText.isEmpty && clipboard.string(forType:.string) == revision)
        for bad in [revision, block + "\n" + block, "```sh\n" + reply + "\n```", "null",
                    reply.replacingOccurrences(of:"\"openApp\"",with:"\"shell\""),
                    reply.replacingOccurrences(of:"\"title\"",with:"\"path\":\"/tmp/x\",\"title\""),
                    String(repeating:" ",count:16385)+reply] {
            paste(bad)
            precondition(studio.error && studio.design == custom && studio.editing == id && studio.awaitingReply)
        }
        paste(reply.replacingOccurrences(of:"sky",with:"peach"))
        precondition(!studio.error && studio.design.tint == .peach && studio.previous == custom && studio.editing == id)
        precondition(bar.design(id) == custom && bar.binding(id) == "org.example.localonly")
        studio.revise(studio.previous!)
        precondition(studio.design == custom && studio.previous?.tint == .peach)
        studio.copyForAgent(to:clipboard)
        studio.updateReply(block)
        studio.start()
        precondition(studio.replyText.isEmpty && !studio.awaitingReply)
        precondition(!studio.designing && studio.editing == nil && studio.previous == nil)
        studio.start(design:.blank)
        precondition(studio.designing && !studio.design.valid && studio.template == nil)
        precondition(Recipe.macTemplates == [.network,.bluetooth,.processors,.wifi])
        precondition(Recipe.macTemplates.allSatisfy { $0.valid && !$0.readings.contains(.airpods) })
        precondition(Recipe.macTemplates.flatMap(\.readings).allSatisfy { NSImage(systemSymbolName:$0.symbol,accessibilityDescription:nil) != nil })
        precondition(Recipe.bluetooth.usesBluetooth && Recipe.bluetooth.actions == [.bluetooth])
        precondition(Recipe.processors.pairedLoad && !Recipe.processors.supportsWarnings)
        precondition(Recipe.wifi.readings.allSatisfy(\.isWiFi) && !Recipe.wifi.usesNetwork)
        let nativeReadings:Set<Recipe.Reading> = [.clock,.date,.storage,.uptime,.volume,.dataToday,.session]
        let nativeActions:Set<Recipe.Action> = [.volume,.mute]
        precondition(Set(Recipe.starters.map(\.title)).count == Recipe.starters.count)
        precondition(Set(Recipe.moreTemplates.flatMap(\.readings)) == nativeReadings)
        precondition(Set(Recipe.moreTemplates.flatMap(\.actions)) == nativeActions)
        for template in Recipe.starters {
            precondition(template.valid && NSImage(systemSymbolName:template.icon,accessibilityDescription:nil) != nil)
            studio.start(design:template)
            precondition(studio.design == template && studio.designing && studio.editing == nil && studio.template == template)
            studio.design.title = "My widget"
            studio.design.tint = .pink
            let changed = studio.design
            studio.start(id,design:changed)
            precondition(studio.template == template)
            studio.showEditor()
            precondition(studio.template == nil && studio.design == changed && studio.editing == id)
        }
        studio.start(design:.processors)
        studio.revise(.network)
        precondition(studio.template == nil && studio.previous == .processors)
        var expanded = Recipe.processors
        expanded.actions = [.mute]
        studio.start(id,design:expanded)
        precondition(studio.template == nil)
        for template in [Recipe.network,Recipe.processors] {
            precondition(template.firstTint == .lime && template.secondTint == .violet)
            for tint in Recipe.Tint.allCases {
                let pair = template.colors(for:tint)
                precondition(pair.first != pair.second)
            }
        }
        // Integration designs remain importable even though they are absent from the menu.
        paste(String(decoding:Recipe.whisper.json,as:UTF8.self))
        precondition(studio.design == .whisper && !studio.error)
        for example in Recipe.starters {
            paste("```JSON\r\n" + String(decoding:example.json,as:UTF8.self) + "\r\n```")
            precondition(studio.design == example && !studio.error)
        }
        print("Passed prompt copying, reply editing, preview, cancellation, clipboard shortcuts, validation, revisions and Mac widget checks.")
    }
}
