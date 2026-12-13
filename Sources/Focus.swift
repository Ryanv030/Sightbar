import SwiftUI

// Each pass works from the currently visible apps. A previous pass never
// becomes an instruction to unhide anything.
struct FocusPlan {
    let anchor:String
    let others:Set<String>

    init?(kept:[String], visible:[String]) {
        let ids = Set(visible)
        guard let anchor = kept.first(where:ids.contains) else { return nil }
        self.anchor = anchor
        others = ids.subtracting(kept)
    }
}

@MainActor final class FocusWidget: ObservableObject, AppWidget {
    let id = "builtin:focus"
    let title = "Focus"
    @Published var shortcut = "⌃⌥F"
    @Published private(set) var kept:[String]
    @Published private(set) var message:String?
    @Published private(set) var busy = false
    @Published private(set) var hasFocused = false
    @Published private(set) var active = false
    var actionTitle:String { hasFocused ? "Refocus" : "Focus" }
    private let defaults:UserDefaults
    private let running:() -> [NSRunningApplication]

    init(defaults:UserDefaults = .standard,
         running:@escaping () -> [NSRunningApplication] = { NSWorkspace.shared.runningApplications }) {
        self.defaults = defaults
        self.running = running
        kept = defaults.stringArray(forKey:"focusKeep") ?? []
        defaults.removeObject(forKey:"focusHidden")
    }

    func change(_ id:String) {
        guard !busy else { return }
        message = nil
        if kept.contains(id) { kept.removeAll { $0 == id } } else { kept.append(id) }
        defaults.set(kept,forKey:"focusKeep")
        refresh()
    }

    private var visible:[NSRunningApplication] {
        running().filter {
            $0.processIdentifier != getpid() && $0.activationPolicy == .regular &&
            !$0.isHidden && !$0.isTerminated && $0.bundleIdentifier != nil
        }
    }

    func refresh() {
        guard !busy, hasFocused else { return }
        let plan = FocusPlan(kept:kept,visible:visible.compactMap(\.bundleIdentifier))
        let focused = plan?.others.isEmpty == true
        if active && !focused { message = nil }
        if active != focused { active = focused }
    }

    @discardableResult func apply() -> Bool {
        guard !busy else { return true }
        guard !kept.isEmpty else { message = "Select the apps to keep visible first."; return false }
        let apps = visible
        guard let plan = FocusPlan(kept:kept,visible:apps.compactMap(\.bundleIdentifier)),
              let anchor = apps.first(where:{ $0.bundleIdentifier == plan.anchor }) else {
            active = false
            message = "Open one of your selected apps first."
            return false
        }
        hasFocused = true
        let targets = apps.filter { plan.others.contains($0.bundleIdentifier ?? "") }
        guard !targets.isEmpty else {
            active = true
            message = "Already focused. No other apps to hide."
            return true
        }
        busy = true
        message = nil
        if targets.contains(where:{ $0.isActive }) { anchor.activate() }
        for app in targets { app.hide() }
        // hide() can return false on macOS 27 even when the hide succeeds.
        Task {
            try? await Task.sleep(for:.milliseconds(500))
            busy = false
            refresh()
            let count = targets.filter { $0.isHidden && !$0.isTerminated }.count
            if count < targets.count {
                message = "Some apps stayed visible. Try Refocus again."
            } else {
                message = count == 1 ? "Hid 1 app." : "Hid \(count) apps."
            }
        }
        return true
    }
    func badge() -> AnyView { AnyView(FocusBadge(source:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(FocusPanel(source:self,close:close)) }
}

private struct FocusBadge: View {
    @ObservedObject var source:FocusWidget
    var body: some View {
        Label(source.actionTitle,systemImage:source.hasFocused ? "arrow.clockwise" : "moon.fill")
            .font(.system(size:13,weight:.bold,design:.rounded)).foregroundStyle(source.active ? Color.lime : Color.violet)
    }
}

private struct FocusPanel: View {
    @ObservedObject var source:FocusWidget
    let close: () -> Void
    @State private var apps = [Guest]()
    private var choices: [String] {
        var seen = Set<String>()
        return (source.kept + apps.map(\.id)).filter { seen.insert($0).inserted }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Focus",symbol:"moon.fill",close:close)
            HStack {
                Text("Keep visible").fontWeight(.bold)
                Spacer()
                Text(source.shortcut).foregroundStyle(Color.violet)
            }
            ScrollView {
                VStack(spacing:4) {
                    ForEach(choices,id:\.self) { id in
                        let app = apps.first { $0.id == id }
                        let name = app?.name ?? WidgetLink.application(id)?.deletingPathExtension().lastPathComponent ?? id
                        let kept = source.kept.contains(id)
                        Button { source.change(id) } label: {
                            HStack(spacing:10) {
                                if let app { Image(nsImage:app.icon).resizable().frame(width:22,height:22) }
                                else { Image(systemName:"app.dashed").frame(width:22) }
                                Text(name).lineLimit(1)
                                Spacer()
                                Image(systemName:kept ? "checkmark.circle.fill" : "circle").foregroundStyle(kept ? Color.lime : Color.dim)
                            }.padding(.horizontal,10).frame(height:34)
                                .background((kept ? Color.lime : Color.white).opacity(kept ? 0.09 : 0.04),in:RoundedRectangle(cornerRadius:9))
                                .contentShape(Rectangle())
                        }.disabled(source.busy)
                    }
                }
            }.frame(height:220)
            Text(source.message ?? "Hide other visible apps. Run again whenever clutter comes back.").foregroundStyle(Color.dim)
                .frame(height:34,alignment:.leading)
            Button { source.apply() } label: {
                Text(source.busy ? "Focusing…" : source.actionTitle).fontWeight(.bold)
                    .frame(maxWidth:.infinity).frame(height:34).foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
            }.disabled(source.busy || source.kept.isEmpty)
        }.widgetCard().onAppear { apps = Guest.running().filter { !$0.accessory }.sorted { $0.name < $1.name } }
    }
}
