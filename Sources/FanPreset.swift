import SwiftUI

// Only invoke the two named controls belonging to Macs Fan Control. Never
// write SMC keys, change its preferences or simulate a click by position.
enum FanPreset: String, CaseIterable, Sendable {
    case automatic = "Automatic"
    case full = "Full blast"

    static func index(for desired:FanPreset,in labels:[String]) -> Int? {
        let names = labels.map { $0.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() }
        guard allCases.allSatisfy({ choice in names.filter { $0 == choice.rawValue.lowercased() }.count == 1 }) else { return nil }
        return names.firstIndex(of:desired.rawValue.lowercased())
    }
    enum Result { case selected, already, missing, permission, uncertain }

    func apply(pid:pid_t) async -> Result {
        guard AXIsProcessTrusted() else { return .permission }
        func read(_ node:AXUIElement,_ field:String) -> CFTypeRef? {
            var raw:CFTypeRef?
            guard AXUIElementCopyAttributeValue(node,field as CFString,&raw) == .success else { return nil }
            return raw
        }
        func children(_ node:AXUIElement) -> [AXUIElement] { read(node,kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        func role(_ node:AXUIElement) -> String { read(node,kAXRoleAttribute) as? String ?? "" }
        func name(_ node:AXUIElement) -> String { (read(node,kAXTitleAttribute) ?? read(node,kAXDescriptionAttribute)) as? String ?? "" }
        func menu(_ node:AXUIElement) -> AXUIElement? { children(node).first { role($0) == kAXMenuRole } }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.4)
        guard let bar = read(app,"AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return .missing }
        let buttons = children(bar as! AXUIElement).flatMap { role($0) == kAXGroupRole ? children($0) : [$0] }
            .filter { role($0) == kAXMenuBarItemRole }
        guard buttons.count == 1, let button = buttons.first else { return .missing }
        let pressed = AXUIElementPerformAction(button,kAXPressAction as CFString)
        guard pressed == .success || pressed == .cannotComplete else { return .missing }
        var top:AXUIElement?
        var expanded = false
        var submitted = false
        defer {
            if !submitted, let top { _ = AXUIElementPerformAction(top,kAXCancelAction as CFString) }
        }
        for _ in 0..<20 {
            try? await Task.sleep(for:.milliseconds(70))
            guard let root = menu(button) ?? menu(app) else { continue }
            top = root
            let sections = children(root).filter { name($0).localizedCaseInsensitiveContains("preset") }
            for level in [root] + sections.compactMap(menu) {
                let rows = children(level).filter { role($0) == kAXMenuItemRole }
                guard let i = Self.index(for:self,in:rows.map(name)) else { continue }
                let item = rows[i]
                if let mark = read(item,kAXMenuItemMarkCharAttribute) as? String, !mark.isEmpty { return .already }
                guard read(item,kAXEnabledAttribute) as? Bool == true,
                      name(item).caseInsensitiveCompare(rawValue) == .orderedSame,
                      NSRunningApplication(processIdentifier:pid)?.bundleIdentifier == "com.crystalidea.macsfancontrol"
                else { return .missing }
                let result = AXUIElementPerformAction(item,kAXPressAction as CFString)
                submitted = result == .success
                return submitted ? .selected : .uncertain
            }
            if !expanded, let section = sections.first(where:{ menu($0) != nil }) {
                expanded = true
                _ = AXUIElementPerformAction(section,kAXShowMenuAction as CFString)
            }
        }
        return .missing
    }
}

@MainActor final class FanControls: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var note:String?
    @Published var trusted = AXIsProcessTrusted()
    func select(_ preset:FanPreset) {
        guard !busy else { return }
        trusted = AXIsProcessTrusted()
        guard trusted else { return }
        busy = true
        note = "Selecting \(preset.rawValue)…"
        Task {
            defer { busy = false }
            let appID = Instruments.fanApp
            var running = NSRunningApplication.runningApplications(withBundleIdentifier:appID).first
            if running == nil, let url = WidgetLink.application(appID) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = false
                config.hides = true
                running = try? await NSWorkspace.shared.openApplication(at:url,configuration:config)
                try? await Task.sleep(for:.seconds(1))
            }
            guard let app = running, app.bundleIdentifier == appID else { note = "Install Macs Fan Control to use presets."; return }
            let pid = app.processIdentifier
            let outcome = await Task.detached(priority:.userInitiated) { await preset.apply(pid:pid) }.value
            switch outcome {
            case .already: note = "\(preset.rawValue) is already selected."
            case .selected: note = "Requested \(preset.rawValue). Check live RPM above."
            case .permission: trusted = false; note = nil
            case .missing: note = "Can’t find both presets. Check the Macs Fan Control menu bar icon and language."
            case .uncertain: note = "Couldn’t confirm the switch. Check Macs Fan Control."
            }
        }
    }
}

struct FanButtons: View {
    @ObservedObject var controls:FanControls
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:7) {
                ForEach(FanPreset.allCases,id:\.self) { preset in
                    Button { controls.select(preset) } label: {
                        Label(preset.rawValue,systemImage:preset == .automatic ? "arrow.triangle.2.circlepath" : "wind")
                            .font(.system(size:12,weight:.bold,design:.rounded)).frame(maxWidth:.infinity).frame(height:31)
                            .background((preset == .automatic ? Color.lime : Color.violet).opacity(0.14),in:Capsule())
                            .foregroundStyle(preset == .automatic ? Color.lime : Color.violet).contentShape(Capsule())
                    }.disabled(controls.busy || !controls.trusted)
                }
            }
            if controls.trusted {
                Text(controls.note ?? "Applies to both fans. Switching discards unsaved custom settings.")
                    .foregroundStyle(Color.dim).font(.caption).frame(height:30,alignment:.topLeading)
            } else {
                HStack {
                    Button("Allow Accessibility…") {
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }.foregroundStyle(Color.lime)
                    Spacer()
                    Button("Show Sightbar") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                }.font(.caption).frame(height:30)
            }
        }.onAppear { controls.trusted = AXIsProcessTrusted() }
    }
}
