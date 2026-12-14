import AppKit

// Check the caller's actual trust and read only the handles needed to distinguish
// a system permission problem from a missing or nonresponsive menu extra.
struct MenuAccessReport:Sendable {
    enum Fan:Sendable { case unchecked, notRunning, unavailable, ready }
    let trusted:Bool
    let finderMenu:Bool
    let fan:Fan

    @MainActor static func check() async -> Self {
        guard AXIsProcessTrusted() else { return Self(trusted:false,finderMenu:false,fan:.unchecked) }
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first?.processIdentifier
        let control = NSRunningApplication.runningApplications(withBundleIdentifier:Instruments.fanApp).first?.processIdentifier
        return await Task.detached(priority:.userInitiated) {
            let menu = finder.map { pid in
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app,0.5)
                var bar:CFTypeRef?
                guard AXUIElementCopyAttributeValue(app,kAXMenuBarAttribute as CFString,&bar) == .success,
                      let bar else { return false }
                return CFGetTypeID(bar) == AXUIElementGetTypeID()
            } ?? false
            return Self(trusted:true,finderMenu:menu,fan:control.map(checkFan) ?? .notRunning)
        }.value
    }

    var title:String { trusted ? "Accessibility is on" : "Accessibility is off" }
    var details:String {
        guard trusted else {
            return "Enable this copy of Sightbar in System Settings → Privacy & Security → Accessibility, then quit and reopen Sightbar."
        }
        let menus = finderMenu ? "Sightbar can reach Finder’s menu bar. Individual apps decide which menu controls they expose."
                               : "Finder’s menu bar didn’t respond. Try again after reopening Sightbar."
        let fans:String
        switch fan {
        case .ready: fans = "The Macs Fan Control menu button is available. No preset was changed."
        case .unavailable: fans = "Sightbar can’t reach the fan menu button. Check the menu bar icon in Macs Fan Control and the Menu Bar section of System Settings."
        case .notRunning: fans = "Macs Fan Control isn’t running. Start it to check its menu button."
        case .unchecked: return menus
        }
        return menus + "\n\n" + fans
    }
}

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
