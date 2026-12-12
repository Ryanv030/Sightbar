import SwiftUI

struct HiddenApp: Codable, Equatable {
    let id: String
    let pid: pid_t
    let launched: Date?

    func matches(_ app:NSRunningApplication) -> Bool {
        app.bundleIdentifier == id && app.processIdentifier == pid && app.launchDate == launched
    }
}

@MainActor final class FocusWidget: ObservableObject, AppWidget {
    let id = "builtin:focus"
    let title = "Focus"
    @Published var shortcut = "⌃⌥F"
    @Published private(set) var kept: [String]
    @Published private(set) var hidden: [HiddenApp]
    @Published private(set) var message: String?
    @Published private(set) var busy = false
    private let defaults: UserDefaults
    var active: Bool { !hidden.isEmpty }
    init(defaults:UserDefaults = .standard) {
        self.defaults = defaults
        kept = defaults.stringArray(forKey:"focusKeep") ?? []
        hidden = (try? JSONDecoder().decode([HiddenApp].self,from:defaults.data(forKey:"focusHidden") ?? Data())) ?? []
    }

    static func shouldHide(_ id:String,kept:[String],alreadyHidden:Bool,regular:Bool) -> Bool {
        !alreadyHidden && regular && !kept.isEmpty && !kept.contains(id) && id != Bundle.main.bundleIdentifier
    }
    func change(_ id:String) {
        guard !active, !busy else { return }
        message = nil
        if kept.contains(id) { kept.removeAll { $0 == id } } else { kept.append(id) }
        defaults.set(kept,forKey:"focusKeep")
    }
    private func save(_ apps:[HiddenApp]) {
        hidden = apps
        defaults.set(try? JSONEncoder().encode(apps),forKey:"focusHidden")
    }
    func refresh() {
        guard !busy, active else { return }
        let remaining = hidden.filter { record in
            guard let app = NSRunningApplication(processIdentifier:record.pid) else { return false }
            return record.matches(app) && app.isHidden
        }
        if hidden != remaining { save(remaining) }
    }
    func toggle() {
        guard !busy else { return }
        if active { restore(); return }
        guard !kept.isEmpty else { message = "Select the apps to keep visible first."; return }
        let running = NSWorkspace.shared.runningApplications
        guard let anchor = kept.lazy.compactMap({ id in running.first { $0.bundleIdentifier == id && $0.activationPolicy == .regular && !$0.isHidden } }).first else {
            message = "Open one of your selected apps first."
            return
        }
        if let current = NSWorkspace.shared.frontmostApplication, !kept.contains(current.bundleIdentifier ?? ""),
           current.processIdentifier != getpid() { anchor.activate() }
        let candidates = running.compactMap { app -> HiddenApp? in
            guard app.processIdentifier != getpid(), let id = app.bundleIdentifier,
                  Self.shouldHide(id,kept:kept,alreadyHidden:app.isHidden,regular:app.activationPolicy == .regular) else { return nil }
            return HiddenApp(id:id,pid:app.processIdentifier,launched:app.launchDate)
        }
        // On macOS 27 both hide() and unhide() may return false even when
        // the request succeeds asynchronously. Record before requesting.
        save(candidates)
        for record in candidates {
            if let app = NSRunningApplication(processIdentifier:record.pid),record.matches(app) { app.hide() }
        }
        message = candidates.isEmpty ? "No other apps to hide." : nil
        settle()
    }
    func restore(terminating:Bool = false) {
        guard active else { return }
        for record in hidden {
            guard let app = NSRunningApplication(processIdentifier:record.pid), record.matches(app) else { continue }
            if app.isHidden { app.unhide() }
        }
        if terminating { return }
        message = nil
        settle(restoring:true)
    }
    private func settle(restoring:Bool = false) {
        busy = true
        Task {
            try? await Task.sleep(for:.milliseconds(500))
            busy = false
            refresh()
            if !restoring && !active && message == nil { message = "No apps were hidden." }
            if restoring && active { message = "Some apps stayed hidden. Try Restore again." }
        }
    }
    func badge() -> AnyView { AnyView(FocusBadge(source:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(FocusPanel(source:self,close:close)) }
}

private struct FocusBadge: View {
    @ObservedObject var source:FocusWidget
    var body: some View {
        Label(source.active ? "Restore" : "Focus",systemImage:source.active ? "rectangle.stack.fill" : "moon.fill")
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
                Text(source.active ? "\(source.hidden.count) apps hidden" : "Keep visible").fontWeight(.bold)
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
                        }.disabled(source.active || source.busy)
                    }
                }
            }.frame(height:220)
            Text(source.message ?? "Hides other visible apps. Restore brings back only what Sightbar hid.").foregroundStyle(Color.dim)
                .frame(height:34,alignment:.leading)
            Button { source.toggle() } label: {
                Text(source.active ? "Restore apps" : "Start focus").fontWeight(.bold)
                    .frame(maxWidth:.infinity).frame(height:34).foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
            }.disabled(source.busy || (!source.active && source.kept.isEmpty))
        }.widgetCard().onAppear { apps = Guest.running().filter { !$0.accessory }.sorted { $0.name < $1.name } }
    }
}
