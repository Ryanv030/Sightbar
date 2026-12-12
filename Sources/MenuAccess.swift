import AppKit

enum Launcher {
    // Reopening an existing app lets it restore minimized/closed windows.
    // Prefer real menu bar controls for both regular and accessory apps.
    @MainActor static func open(_ guest: Guest, forceApp: Bool = false, failure: @escaping (String) -> Void) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier:guest.id)
        guard !running.isEmpty else { failure("\(guest.name) is no longer running."); return }
        if !forceApp && AXIsProcessTrusted() {
            let pids = running.map(\.processIdentifier)
            Task {
                let pressed = await Task.detached(priority:.userInitiated) { pressMenu(pids) }.value
                if !pressed { reopen(guest,failure:failure) }
            }
        } else {
            reopen(guest,failure:failure)
        }
    }

    @MainActor private static func reopen(_ guest: Guest, failure: @escaping (String) -> Void) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at:guest.url,configuration:config) { app,error in
            if let error { DispatchQueue.main.async { failure(error.localizedDescription) } }
        }
    }

    private static func pressMenu(_ pids: [pid_t]) -> Bool {
        func read(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
            AXUIElementSetMessagingTimeout(node,0.3)
            var result: CFTypeRef?
            guard AXUIElementCopyAttributeValue(node,key as CFString,&result) == .success else { return nil }
            return result
        }
        func children(_ node: AXUIElement) -> [AXUIElement] {
            read(node,kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        for pid in pids where pid != getpid() {
            guard let bar = read(AXUIElementCreateApplication(pid),"AXExtrasMenuBar"),
                  CFGetTypeID(bar) == AXUIElementGetTypeID() else { continue }
            for entry in children(bar as! AXUIElement) {
                let candidates = (read(entry,kAXRoleAttribute) as? String) == kAXGroupRole ? children(entry) : [entry]
                for button in candidates where read(button,kAXRoleAttribute) as? String == kAXMenuBarItemRole {
                    let result = AXUIElementPerformAction(button,kAXPressAction as CFString)
                    return result == .success || result == .cannotComplete
                }
            }
        }
        return false
    }
}
