import AppKit

/// The supported Grok prompt link selects a bot and fills an empty draft.
/// Only a user-initiated Send may continue to the single AXPress below.
enum GrokDelivery {
    enum Result: Equatable {
        case submitted, unconfirmed, notVerified(Issue), unavailable, needsPermission
    }
    enum Issue: String, Error {
        case window = "No Grok Bot window found. Open its main window and check the draft. Send wasn’t pressed."
        case recipient = "Couldn’t confirm the bot in the chat heading. Check the selected chat. Send wasn’t pressed."
        case draft = "Grok’s draft is missing or different. Check for an existing draft in that chat. Send wasn’t pressed."
        case button = "Grok’s Send button is unavailable. Check the draft in Grok. Send wasn’t pressed."
        case changed = "The chat changed or a dialog is open. Check the draft in Grok. Send wasn’t pressed."
    }

    static func verifies(target:GrokBot, message:String, roster:BotRoster, heading:String?,
                         draft:String?, enabled:Bool, label:String?) -> Bool {
        roster.unique(target) && !message.isEmpty && heading == target.name &&
            draft == message && enabled && label == "Send message"
    }

    @MainActor static func send(_ message:String, to target:GrokBot) async -> Result {
        guard AXIsProcessTrusted() else { return .needsPermission }
        guard let roster = try? BotRoster.read(), roster.unique(target),
              let url = GrokDraft.link(message,target:target.id),
              let app = WidgetLink.application(Integration.grok.rawValue) else { return .unavailable }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        guard let running = try? await NSWorkspace.shared.open([url],withApplicationAt:app,configuration:config),
              running.bundleIdentifier == Integration.grok.rawValue else { return .unavailable }
        let pid = running.processIdentifier
        return await Task.detached(priority:.userInitiated) {
            let root = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(root,0.35)
            AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
            let deadline = Date().addingTimeInterval(7)
            var previous: AXUIElement?
            var issue = Issue.window
            while Date() < deadline {
                try? await Task.sleep(for:.milliseconds(200))
                guard AXIsProcessTrusted() else { return .needsPermission }
                let match: Controls
                do throws(Issue) { match = try controls(root:root,target:target.name,message:message,deadline:deadline) }
                catch {
                    issue = error
                    previous = nil
                    continue
                }
                guard let last = previous, CFEqual(last,match.button) else {
                    issue = .changed
                    previous = match.button
                    continue
                }
                guard let current = try? BotRoster.read(), Date() < deadline,
                      verifies(target:target,message:message,roster:current,heading:text(match.heading),
                               draft:value(match.box,kAXValueAttribute) as? String,
                               enabled:value(match.button,kAXEnabledAttribute) as? Bool == true,
                               label:text(match.button)) else { return .notVerified(.changed) }
                guard AXIsProcessTrusted() else { return .needsPermission }
                // AX timeouts can happen after a press was delivered. Never retry.
                let result = AXUIElementPerformAction(match.button,kAXPressAction as CFString)
                guard result == .success else { return .unconfirmed }
                for _ in 0..<8 {
                    try? await Task.sleep(for:.milliseconds(120))
                    if let draft = value(match.box,kAXValueAttribute) as? String, draft.isEmpty { return .submitted }
                }
                return .unconfirmed
            }
            return .notVerified(issue)
        }.value
    }

    private struct Controls {
        let heading:AXUIElement
        let box:AXUIElement
        let button:AXUIElement
    }

    private static func value(_ node:AXUIElement,_ key:String) -> CFTypeRef? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,key as CFString,&result) == .success else { return nil }
        return result
    }

    private static func text(_ node:AXUIElement) -> String? {
        for key in [kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute] {
            if let label = value(node,key) as? String,!label.isEmpty { return label }
        }
        return nil
    }

    // Inspect the app's main window only. Skip conversation articles, the
    // sidebar and unrelated text. Never type Return or modify the clipboard.
    private static func controls(root:AXUIElement,target:String,message:String,deadline:Date) throws(Issue) -> Controls {
        guard let window = value(root,kAXMainWindowAttribute),
              CFGetTypeID(window) == AXUIElementGetTypeID() else { throw .window }
        var queue = [window as! AXUIElement]
        var index = 0
        var heading:AXUIElement?, box:AXUIElement?, button:AXUIElement?
        while index < queue.count && index < 800 && Date() < deadline {
            let node = queue[index]
            index += 1
            let role = value(node,kAXRoleAttribute) as? String ?? ""
            switch role {
            case "AXHeading":
                if heading == nil {
                    guard text(node) == target else { throw .recipient }
                    heading = node
                }
                continue
            case "AXTextArea","AXTextField":
                guard (value(node,kAXDescriptionAttribute) as? String) == "Prompt" ||
                      (value(node,kAXTitleAttribute) as? String) == "Prompt" ||
                      (value(node,kAXPlaceholderValueAttribute) as? String) == "Prompt" else { continue }
                guard box == nil, value(node,kAXValueAttribute) as? String == message else { throw .draft }
                box = node
                continue
            case "AXButton":
                if text(node) == "Send message" {
                    guard button == nil else { throw .button }
                    button = node
                }
                continue
            case "AXStaticText","AXImage","AXLink","AXMenuBar","AXList": continue
            default: break
            }
            if role == "AXGroup" {
                let subrole = value(node,kAXSubroleAttribute) as? String
                if ["AXDocumentArticle","AXLandmarkNavigation","AXApplicationLog"].contains(subrole) { continue }
                if subrole == "AXApplicationDialog" { throw .changed }
            }
            if let children = value(node,kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf:children)
            }
        }
        guard index == queue.count else { throw .changed }
        guard let heading else { throw .recipient }
        guard let box else { throw .draft }
        guard let button, value(button,kAXEnabledAttribute) as? Bool == true else { throw .button }
        return Controls(heading:heading,box:box,button:button)
    }
}
