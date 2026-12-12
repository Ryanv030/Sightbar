import SwiftUI

/// A local Swift widget contributes a compact badge and a panel. The host
/// supplies the frame, opening and dismissal, app routing and refresh cadence.
@MainActor protocol AppWidget: AnyObject {
    var id: String { get } // Bundle identifier of the associated app.
    var title: String { get }
    func refresh()
    func badge() -> AnyView
    func panel(close: @escaping () -> Void) -> AnyView
}

@MainActor final class WidgetLibrary: ObservableObject {
    static let limit = 4
    static let padding: CGFloat = 5
    static let divider: CGFloat = 7
    let entries: [any AppWidget]
    let focus:FocusWidget
    let bluetooth:BluetoothWidget
    let tokens:TokenWidget
    let tower:TowerWidget
    @Published private(set) var saved:[SavedWidget]
    private let builtins:[Widget]
    var all:[Widget] { builtins + saved.map { .custom($0.id) } }
    private let defaults: UserDefaults
    @Published private(set) var pinned: [Widget]
    @Published private(set) var enabled:Set<Integration>
    var reviewedIntegrations:Bool { defaults.object(forKey:"integrations") != nil }
    var lockedIntegrations:Set<Integration> {
        Set(entries.compactMap { entry in
            guard let widget = entry as? any IntegratedWidget, widget.changingDeviceOrSending else { return nil }
            return Integration(rawValue:widget.id)
        })
    }
    @Published var showing: Widget?
    @Published var highlighted: Widget?

    init(defaults: UserDefaults = .standard, entries: [any AppWidget]? = nil) {
        let focus = FocusWidget(defaults:defaults)
        let bluetooth = BluetoothWidget()
        let tokens = TokenWidget()
        self.focus = focus
        self.bluetooth = bluetooth
        self.tokens = tokens
        let tower = TowerWidget(defaults:defaults)
        self.tower = tower
        let entries = entries ?? [GrokWidget(),tokens,bluetooth,focus,tower]
        self.entries = entries
        self.defaults = defaults
        let allowed = Set((defaults.stringArray(forKey:"integrations") ?? []).compactMap(Integration.init(rawValue:)))
        self.enabled = allowed
        for case let widget as any IntegratedWidget in entries {
            widget.setAccess(Integration(rawValue:widget.id).map(allowed.contains) == true)
        }
        let original:[Widget] = [.fans,.sound]
        let builtins = original + entries.map { Widget.app($0.id) }
        self.builtins = builtins
        let stored = (try? JSONDecoder().decode([SavedWidget].self,from:defaults.data(forKey:"designs") ?? Data())) ?? []
        let designs = stored.filter { $0.design.valid }
        saved = designs
        let catalog = builtins + designs.map { Widget.custom($0.id) }
        let hidden = Set(defaults.stringArray(forKey:"hiddenWidgets") ?? [])
        let saved = defaults.stringArray(forKey:"widgetPins") ?? original.map(\.id).filter { !hidden.contains($0) }
        var seen = Set<String>()
        pinned = Array(saved.compactMap { id in
            if let source = Integration(rawValue:id), !allowed.contains(source) { return nil }
            return seen.insert(id).inserted ? catalog.first { $0.id == id } : nil
        }.prefix(Self.limit))
    }

    func requiresAccess(_ item:Widget) -> Integration? {
        guard let source = Integration(rawValue:item.id), !enabled.contains(source) else { return nil }
        return source
    }

    func setIntegrations(_ requested:Set<Integration>) {
        let allowed = requested.union(lockedIntegrations)
        defaults.set(allowed.map(\.rawValue).sorted(),forKey:"integrations")
        enabled = allowed
        for case let widget as any IntegratedWidget in entries {
            widget.setAccess(Integration(rawValue:widget.id).map(allowed.contains) == true)
        }
        let remaining = pinned.filter { requiresAccess($0) == nil }
        if remaining != pinned {
            pinned = remaining
            defaults.set(pinned.map(\.id),forKey:"widgetPins")
        }
    }

    var unpinned: [Widget] { all.filter { !pinned.contains($0) } }
    func lookup(_ id:String) -> (any AppWidget)? { entries.first { $0.id == id } }
    func title(_ item:Widget) -> String {
        switch item {
        case .app(let id): return lookup(id)?.title ?? id
        case .fans: return "Fan speeds"
        case .sound: return "Sound output"
        case .custom(let id): return design(id)?.title ?? "My widget"
        case .integrations: return "Integrations"
        case .studio: return "Widget Studio"
        case .organize: return "Edit widgets"
        }
    }
    func design(_ id:UUID) -> Recipe? { saved.first { $0.id == id }?.design }
    func icon(_ item:Widget) -> String {
        if case .custom(let id) = item { return design(id)?.readings.first?.symbol ?? "sparkles" }
        if item == .app(tower.id) { return "antenna.radiowaves.left.and.right" }
        if item == .app(focus.id) { return "moon.fill" }
        if item == .app(bluetooth.id) { return "airpodspro" }
        return item == .fans ? "fanblades.fill" : "speaker.wave.2.fill"
    }
    @discardableResult func install(_ design:Recipe,id:UUID?,pin:Bool,replace:Widget? = nil) -> Widget? {
        guard design.valid else { return nil }
        let uuid = id ?? UUID()
        let item = Widget.custom(uuid)
        if pin && !pinned.contains(item) && pinned.count >= Self.limit {
            guard let replace, pinned.contains(replace) else { return nil }
        }
        if let index = saved.firstIndex(where:{ $0.id == uuid }) { saved[index].design = design }
        else { saved.insert(SavedWidget(id:uuid,design:design),at:0) }
        defaults.set(try? JSONEncoder().encode(saved),forKey:"designs")
        if pin && !pinned.contains(item) {
            if let replace, let index = pinned.firstIndex(of:replace) { pinned[index] = item }
            else { pinned.append(item) }
            defaults.set(pinned.map(\.id),forKey:"widgetPins")
        }
        return item
    }
    func remove(_ id:UUID) {
        let item = Widget.custom(id)
        if pinned.contains(item) { toggle(item) }
        saved.removeAll { $0.id == id }
        defaults.set(try? JSONEncoder().encode(saved),forKey:"designs")
    }
    func toggle(_ item:Widget) {
        guard all.contains(item), requiresAccess(item) == nil else { return }
        if let index = pinned.firstIndex(of:item) {
            pinned.remove(at:index)
        } else {
            guard pinned.count < Self.limit else { return }
            pinned.append(item)
            lookup(item.id)?.refresh()
        }
        defaults.set(pinned.map(\.id),forKey:"widgetPins")
    }
    func move(_ item:Widget,by delta:Int) {
        guard let i = pinned.firstIndex(of:item), pinned.indices.contains(i+delta) else { return }
        pinned.swapAt(i,i+delta)
        defaults.set(pinned.map(\.id),forKey:"widgetPins")
    }
    private var customReadings:[Recipe.Reading] {
        (pinned + [showing].compactMap { $0 }).flatMap { item -> [Recipe.Reading] in
            if case .custom(let id) = item { return design(id)?.readings ?? [] }
            return []
        }
    }
    var needsTower:Bool {
        guard enabled.contains(.tower) else { return false }
        let item = Widget.app(tower.id)
        return pinned.contains(item) || showing == item || customReadings.contains(where: { $0.isTower })
    }
    func refresh() {
        let custom = customReadings
        if custom.contains(where: { $0.isTower }) { tower.refresh() }
        if custom.contains(.airpods) { bluetooth.refresh() }
        if custom.contains(.focus) || focus.active { focus.refresh() }
        if custom.contains(where:{ [.tokens,.codex,.week,.reset].contains($0) }) { tokens.refresh() }
        for entry in entries where pinned.contains(.app(entry.id)) || showing == .app(entry.id) {
            entry.refresh()
        }
    }

    var width: CGFloat {
        pinned.reduce(2 * Self.padding + Widget.organize.width) { $0 + $1.width + Self.divider }
    }
    func offset(_ item:Widget) -> CGFloat {
        var x = Self.padding - width / 2
        for pin in pinned {
            if item == pin { return x + pin.width / 2 }
            x += pin.width + Self.divider
        }
        return x + Widget.organize.width / 2
    }
}

struct WidgetOrganizer: View {
    @ObservedObject var library: WidgetLibrary
    let open: (Widget) -> Void
    let apps: () -> Void
    let settings: () -> Void
    let close: () -> Void
    private enum Target:Equatable { case widget(Widget), apps, settings }
    @State private var highlighted:Target?

    private func navigate(_ key:BrowseKey) -> Bool {
        let items = (library.pinned + library.unpinned).map(Target.widget) + [.widget(.studio),.widget(.integrations),.apps,.settings]
        guard let next = key.target(in:items,from:highlighted) else { return true }
        if key == .open {
            switch next {
            case .widget(let widget): open(widget)
            case .apps: apps()
            case .settings: settings()
            }
        } else { highlighted = next }
        return true
    }

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Widgets",symbol:"square.grid.2x2.fill",close:close)
            Button { open(.studio) } label: {
                HStack {
                    Label("Create widget",systemImage:"sparkles")
                    Spacer()
                    Text("Studio").font(.caption)
                    Image(systemName:"chevron.right")
                }.fontWeight(.bold).foregroundStyle(Color.ink).padding(.horizontal,13).frame(height:34)
                    .background(Color.lime,in:Capsule()).contentShape(Capsule())
            }
            .keyboardHighlight(highlighted == .widget(.studio),radius:17)
            HStack {
                Text(library.pinned.count == WidgetLibrary.limit && !library.unpinned.isEmpty
                     ? "Unpin one to make room." : "Click a name or press 1–4 on the bar.")
                Spacer()
                Text("\(library.pinned.count) / \(WidgetLibrary.limit)").monospacedDigit().foregroundStyle(Color.lime)
            }.font(.caption).foregroundStyle(Color.dim)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:4) {
                        ForEach(library.pinned + library.unpinned) { item in
                            let pinned = library.pinned.contains(item)
                            let title = library.title(item)
                            let locked = library.requiresAccess(item) != nil
                            HStack(spacing:4) {
                                Button { open(item) } label: {
                                    HStack(spacing:9) {
                                        if case .app(let id) = item, let url = WidgetLink.application(id) {
                                            Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:22,height:22)
                                        } else {
                                            Image(systemName:library.icon(item))
                                                .foregroundStyle(item == .fans ? Color.lime : Color.violet).frame(width:22)
                                        }
                                        Text(title).lineLimit(1)
                                        Spacer()
                                    }.frame(height:36).contentShape(Rectangle())
                                }.help("Open " + title).keyboardHighlight(highlighted == .widget(item))
                                if pinned {
                                    move(item,-1).disabled(library.pinned.first == item)
                                    move(item,1).disabled(library.pinned.last == item)
                                }
                                let pinLabel = (locked ? "Enable " : pinned ? "Unpin " : "Pin ") + title
                                Button {
                                    if locked { open(item) } else { library.toggle(item) }
                                } label: {
                                    Image(systemName:locked ? "lock" : pinned ? "pin.fill" : "pin")
                                        .foregroundStyle(pinned ? Color.lime : Color.dim)
                                        .frame(width:27,height:30).contentShape(Rectangle())
                                }.help(pinLabel).accessibilityLabel(pinLabel)
                                    .disabled(!locked && !pinned && library.pinned.count == WidgetLibrary.limit)
                            }.padding(.horizontal,8)
                                .background(.white.opacity(pinned ? 0.065 : 0.025),in:RoundedRectangle(cornerRadius:10))
                        }
                    }
                }.frame(height:CGFloat(min(library.all.count,8))*40-4)
                .onChange(of:highlighted) {
                    if case .widget(let item) = highlighted, library.all.contains(item) { proxy.scrollTo(item) }
                }
            }
            Divider()
            HStack {
                Button { open(.integrations) } label: { Label("Integrations",systemImage:"hand.raised") }
                    .padding(4).keyboardHighlight(highlighted == .widget(.integrations),radius:6)
                Spacer()
                Button(action:apps) { Label("Running apps",systemImage:"square.grid.3x3") }
                    .padding(4).keyboardHighlight(highlighted == .apps,radius:6)
                Spacer()
                Button(action:settings) { Image(systemName:"gearshape") }.accessibilityLabel("Settings").help("Settings")
                    .padding(4).keyboardHighlight(highlighted == .settings,radius:6)
            }.foregroundStyle(Color.violet)
        }.widgetCard().onBrowseKey(navigate)
    }

    private func move(_ item:Widget,_ step:Int) -> some View {
        Button { library.move(item,by:step) } label: {
            Image(systemName:step < 0 ? "chevron.up" : "chevron.down")
                .frame(width:24,height:30).contentShape(Rectangle())
        }.accessibilityLabel(step < 0 ? "Move left" : "Move right")
         .help(step < 0 ? "Move left" : "Move right")
    }
}

struct WidgetTitle: View {
    let title: String
    let symbol: String
    let close: () -> Void
    var body: some View {
        HStack {
            Label(title,systemImage:symbol).font(.system(size:15,weight:.bold,design:.rounded))
            Spacer()
            Button(action:close) { Image(systemName:"xmark.circle.fill").font(.system(size:16)).foregroundStyle(Color.dim) }
                .accessibilityLabel("Close")
        }
    }
}

extension View {
    func widgetCard() -> some View {
        self.buttonStyle(.plain).font(.system(size:12,weight:.medium))
            .foregroundStyle(Color.cream).padding(17).frame(width:354)
            .modifier(Rail()).preferredColorScheme(.dark)
    }
}

@MainActor enum WidgetLink {
    static func application(_ id:String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)
    }

    static func open(_ id:String, link:URL? = nil, completion:@escaping (Bool) -> Void) {
        guard let app = application(id) else { completion(false); return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let finished: @Sendable (NSRunningApplication?,Error?) -> Void = { app,error in
            DispatchQueue.main.async { completion(app != nil && error == nil) }
        }
        if let link {
            NSWorkspace.shared.open([link],withApplicationAt:app,configuration:config,completionHandler:finished)
        } else {
            NSWorkspace.shared.openApplication(at:app,configuration:config,completionHandler:finished)
        }
    }
}
