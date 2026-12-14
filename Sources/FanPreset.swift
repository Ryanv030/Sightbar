import SwiftUI

enum FanPreset: String, CaseIterable, Sendable {
    case automatic = "Automatic"
    case full = "Full blast"

    static func normalized(_ label:String) -> String {
        label.split(whereSeparator:\.isWhitespace).joined(separator:" ").lowercased()
    }
    static func index(for desired:FanPreset,in labels:[String]) -> Int? {
        let names = labels.map(normalized)
        guard allCases.allSatisfy({ choice in names.filter { $0 == normalized(choice.rawValue) }.count == 1 }) else { return nil }
        return names.firstIndex(of:normalized(desired.rawValue))
    }

    static func toggleTarget(automatic:Bool,full:Bool) -> Self? {
        guard automatic != full else { return nil }
        return full ? .automatic : .full
    }

    enum Result:Sendable { case selected, already, noIcon, noMenu, missing, disabled, permission, uncertain }

    // A timeout can mean the action was delivered. Never press twice.
    static func switchOnce(request:() -> Result,checkMark:() -> Bool) -> Result {
        let result = request()
        guard result == .selected else { return result }
        return checkMark() ? .selected : .uncertain
    }
}

// Qt can present a temporary NSMenu detached from the status item's AX tree.
// Observe that menu before pressing the icon. Only act on named menu items
// owned by this process, never click screen coordinates or write SMC keys.
private final class FanMenu {
    private let pid:pid_t
    private let app:AXUIElement
    private var opened:AXUIElement?
    private var closed = false

    init(pid:pid_t) {
        self.pid = pid
        app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.35)
    }

    private func read(_ node:AXUIElement,_ field:String) -> CFTypeRef? {
        var raw:CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,field as CFString,&raw) == .success else { return nil }
        return raw
    }
    private func element(_ node:AXUIElement,_ field:String) -> AXUIElement? {
        guard let raw = read(node,field), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return (raw as! AXUIElement)
    }
    private func children(_ node:AXUIElement) -> [AXUIElement] {
        read(node,kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    private func role(_ node:AXUIElement) -> String { read(node,kAXRoleAttribute) as? String ?? "" }
    private func name(_ node:AXUIElement) -> String {
        for key in [kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute] {
            if let label = read(node,key) as? String, !FanPreset.normalized(label).isEmpty { return label }
        }
        return ""
    }
    private func owns(_ node:AXUIElement) -> Bool {
        var owner:pid_t = 0
        return AXUIElementGetPid(node,&owner) == .success && owner == pid
    }
    private func menu(_ node:AXUIElement) -> AXUIElement? {
        children(node).first { role($0) == kAXMenuRole }
    }
    private func enclosingMenu(_ node:AXUIElement?) -> AXUIElement? {
        var next = node
        for _ in 0..<5 {
            guard let item = next, owns(item) else { break }
            if role(item) == kAXMenuRole { return item }
            next = element(item,kAXParentAttribute)
        }
        return nil
    }

    // Hit testing only discovers a detached menu when notifications are
    // unavailable. Never dispatch events to the point or to another process.
    private func menuBelow(_ button:AXUIElement) -> AXUIElement? {
        guard let origin = read(button,kAXPositionAttribute), CFGetTypeID(origin) == AXValueGetTypeID(),
              let size = read(button,kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(origin as! AXValue,.cgPoint,&point),
              AXValueGetValue(size as! AXValue,.cgSize,&extent) else { return nil }
        var hit:AXUIElement?
        guard AXUIElementCopyElementAtPosition(app,Float(point.x+extent.width/2),Float(point.y+extent.height+12),&hit) == .success else { return nil }
        return enclosingMenu(hit)
    }

    private func observe() -> AXObserver? {
        var observer:AXObserver?
        let result = AXObserverCreate(pid,{ _,node,event,context in
            guard let context else { return }
            let current = Unmanaged<FanMenu>.fromOpaque(context).takeUnretainedValue()
            if event as String == kAXMenuOpenedNotification {
                current.opened = node
                current.closed = false
            } else { current.closed = true }
        },&observer)
        guard result == .success, let observer else { return nil }
        for key in [kAXMenuOpenedNotification,kAXMenuClosedNotification] {
            AXObserverAddNotification(observer,app,key as CFString,Unmanaged.passUnretained(self).toOpaque())
        }
        CFRunLoopAddSource(CFRunLoopGetCurrent(),AXObserverGetRunLoopSource(observer),.defaultMode)
        return observer
    }

    private func statusButton() -> AXUIElement? {
        guard let bar = element(app,"AXExtrasMenuBar") else { return nil }
        let buttons = children(bar).flatMap { role($0) == kAXGroupRole ? children($0) : [$0] }
            .filter { role($0) == kAXMenuBarItemRole && owns($0) }
        return buttons.count == 1 ? buttons.first : nil
    }

    // Probe the exact status item the toggle needs, without pressing it.
    func checkButton() -> MenuAccessReport.Fan {
        guard let button = statusButton() else { return .unavailable }
        var actions:CFArray?
        guard AXUIElementCopyActionNames(button,&actions) == .success,
              let names = actions as? [String], names.contains(kAXPressAction) else { return .unavailable }
        return .ready
    }

    private func marked(_ item:AXUIElement) -> Bool {
        guard let mark = read(item,kAXMenuItemMarkCharAttribute) as? String else { return false }
        return !mark.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }

    private(set) var target:FanPreset?
    func apply(_ preset:FanPreset?,launching:Bool) -> FanPreset.Result {
        guard AXIsProcessTrusted() else { return .permission }
        let timeout = ProcessInfo.processInfo.systemUptime + (launching ? 5.0 : 0.5)
        var candidate = statusButton()
        while candidate == nil && ProcessInfo.processInfo.systemUptime < timeout {
            Thread.sleep(forTimeInterval:0.1)
            candidate = statusButton()
        }
        guard let button = candidate else { return .noIcon }
        let observer = observe()
        defer {
            if let observer {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(),AXObserverGetRunLoopSource(observer),.defaultMode)
            }
        }
        target = preset
        return FanPreset.switchOnce {
            inspect(button,select:true)
        } checkMark: {
            for _ in 0..<8 {
                waitForMenuEvent()
                if closed { break }
            }
            if !closed, menu(button) != nil || menuBelow(button) != nil { return false }
            return inspect(button,select:false) == .already
        }
    }

    private func waitForMenuEvent() {
        if CFRunLoopRunInMode(.defaultMode,0.05,false) == .finished {
            Thread.sleep(forTimeInterval:0.05)
        }
    }

    private func inspect(_ button:AXUIElement,select:Bool) -> FanPreset.Result {
        opened = nil
        closed = false
        AXUIElementSetMessagingTimeout(button,0.35)
        guard owns(button), NSRunningApplication(processIdentifier:pid)?.bundleIdentifier == Instruments.fanApp else {
            return .noIcon
        }
        let pressed = AXUIElementPerformAction(button,kAXPressAction as CFString)
        guard pressed == .success || pressed == .cannotComplete else { return .noMenu }
        var root:AXUIElement?
        var expanded = false
        var submitted = false
        defer {
            if !submitted, let root, !closed { AXUIElementPerformAction(root,kAXCancelAction as CFString) }
        }
        let until = ProcessInfo.processInfo.systemUptime + 1.6
        repeat {
            waitForMenuEvent()
            if closed { break }
            guard let top = enclosingMenu(opened) ?? menu(button) ?? menu(app)
                ?? enclosingMenu(element(app,kAXFocusedUIElementAttribute)) ?? menuBelow(button),
                owns(top) else { continue }
            if root == nil { root = top }
            let sections = children(top).filter { name($0).localizedCaseInsensitiveContains("preset") }
            for level in [top] + sections.compactMap(menu) {
                let rows = children(level).filter { role($0) == kAXMenuItemRole }
                let labels = rows.map(name)
                guard let automatic = FanPreset.index(for:.automatic,in:labels),
                      let full = FanPreset.index(for:.full,in:labels) else { continue }
                // Pick the opposite of the actual checked item only once. The
                // verification pass must confirm that same target, never toggle again.
                if target == nil && select {
                    target = FanPreset.toggleTarget(automatic:marked(rows[automatic]),full:marked(rows[full]))
                }
                guard let preset = target else { return .uncertain }
                let item = rows[preset == .automatic ? automatic : full]
                if marked(item) { return .already }
                guard select else { return .uncertain }
                guard owns(item), read(item,kAXEnabledAttribute) as? Bool == true,
                      FanPreset.normalized(name(item)) == FanPreset.normalized(preset.rawValue),
                      NSRunningApplication(processIdentifier:pid)?.bundleIdentifier == Instruments.fanApp
                else { return .disabled }
                let result = AXUIElementPerformAction(item,kAXPressAction as CFString)
                submitted = result == .success
                return submitted ? .selected : .uncertain
            }
            if !expanded, let section = sections.first(where:{ menu($0) != nil }) {
                expanded = true
                AXUIElementPerformAction(section,kAXShowMenuAction as CFString)
            }
        } while ProcessInfo.processInfo.systemUptime < until
        return root == nil ? .noMenu : .missing
    }
}

extension MenuAccessReport {
    static func checkFan(_ pid:pid_t) -> Fan { FanMenu(pid:pid).checkButton() }
}

@MainActor final class FanControls: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var note:String?
    @Published var trusted = AXIsProcessTrusted()
    @Published private(set) var confirmed:FanPreset?
    func select(_ request:FanPreset?,finished:((Bool) -> Void)? = nil) {
        guard !busy else { return }
        trusted = AXIsProcessTrusted()
        guard trusted else { finished?(false); return }
        busy = true
        note = request.map { "Selecting \($0.rawValue)…" } ?? "Switching fan preset…"
        Task {
            confirmed = nil
            defer {
                busy = false
                finished?(confirmed != nil)
            }
            let appID = Instruments.fanApp
            var running = NSRunningApplication.runningApplications(withBundleIdentifier:appID).first
            let launching = running == nil
            if launching, let url = WidgetLink.application(appID) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = false
                config.arguments = ["/minimized"]
                running = try? await NSWorkspace.shared.openApplication(at:url,configuration:config)
            }
            guard let app = running, app.bundleIdentifier == appID else { note = "Install Macs Fan Control to use presets."; return }
            let pid = app.processIdentifier
            let (outcome,target) = await Task.detached(priority:.userInitiated) {
                let menu = FanMenu(pid:pid)
                let result = menu.apply(request,launching:launching)
                return (result,menu.target)
            }.value
            let title = target?.rawValue ?? "Fan preset"
            if CommandLine.arguments.contains("--diagnostics") {
                print("Fan preset",title,outcome)
                fflush(stdout)
            }
            switch outcome {
            case .already,.selected:
                confirmed = target
                note = outcome == .already ? "\(title) is already selected." : "\(title) selected in Macs Fan Control."
            case .permission: trusted = false; note = nil
            case .noIcon: note = "Can’t reach the Macs Fan Control icon. Right-click the glasses → Check Menu Access."
            case .noMenu: note = "Macs Fan Control didn’t open its menu. Right-click the glasses → Check Menu Access."
            case .disabled: note = "Macs Fan Control disabled that preset. Check the app."
            case .missing: note = "Can’t find both presets. Check the Macs Fan Control menu bar icon and language."
            case .uncertain: note = "Couldn’t confirm the switch. Check Macs Fan Control."
            }
        }
    }
}

struct FanToggleBadge:View {
    @ObservedObject var controls:FanControls
    var body:some View {
        if controls.busy {
            ProgressView().controlSize(.small)
        } else {
            Image(systemName:"fanblades.fill")
                .font(.system(size:18))
                .foregroundStyle(controls.confirmed == .full ? Color.orange : Color.lime)
                .symbolEffect(.rotate,options:.repeating,isActive:controls.confirmed == .full)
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
                Text(controls.note ?? "Applies to all fans. Switching discards unsaved custom settings.")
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
        .onReceive(Timer.publish(every:1,on:.main,in:.common).autoconnect()) { _ in
            let current = AXIsProcessTrusted()
            if current != controls.trusted { controls.trusted = current }
        }
    }
}
