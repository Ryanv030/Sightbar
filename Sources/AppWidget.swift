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

struct ShelfStop:Equatable {
    let widget:Widget
    var menu = false
}

@MainActor final class WidgetLibrary: ObservableObject {
    nonisolated static let padding: CGFloat = 5
    nonisolated static let divider: CGFloat = 7
    let entries: [any AppWidget]
    let focus:FocusWidget
    let bluetooth:BluetoothWidget
    let tokens:TokenWidget
    let tower:TowerWidget
    let notes:WhisperNotes
    let network:NetworkMeter
    let metrics = MacMetrics()
    private let feedReader = WidgetFeeds()
    @Published private(set) var feeds:[UUID:WidgetFeed] = [:]
    @Published private(set) var saved:[SavedWidget] { didSet {
        let allowed = Set(saved.compactMap { $0.active?.readings.contains(.feed) == true ? $0.id : nil })
        feedReader.retain(allowed)
        feeds = feeds.filter { allowed.contains($0.key) }
        syncMeters()
    } }
    private let builtins:[Widget]
    var all:[Widget] { builtins + saved.map { .custom($0.id) } }
    private let defaults: UserDefaults
    @Published private(set) var pinned: [Widget] { didSet { syncMeters() } }
    @Published private(set) var persistent:[Widget] { didSet {
        defaults.set(persistent.map(\.id),forKey:"persistentPins")
        syncMeters()
    } }
    @Published var native:Bool { didSet {
        defaults.set(native,forKey:"nativeLauncher")
        syncMeters()
    } }
    @Published var compact:Bool { didSet {
        defaults.set(compact,forKey:"compactLauncher")
        syncMeters()
    } }
    @Published var menuColor:Bool { didSet { defaults.set(menuColor,forKey:"menuColor") } }
    var displayed:[Widget] { native && !compact ? persistent : [] }
    @Published private(set) var enabled:Set<Integration>
    var reviewedIntegrations:Bool { defaults.object(forKey:"integrations") != nil }
    var lockedIntegrations:Set<Integration> {
        Set(entries.compactMap { entry in
            guard let widget = entry as? any IntegratedWidget, widget.changingDeviceOrSending else { return nil }
            return Integration(rawValue:widget.id)
        })
    }
    @Published var barVisible = false
    private var canvasSessions:[UUID:CanvasSession] = [:]
    func canvasSession(_ id:UUID) -> CanvasSession {
        if let existing = canvasSessions[id] { return existing }
        let session = CanvasSession()
        if let record = record(id),record.allowed.contains(Recipe.storeScript),record.active != nil {
            session.player.connectStorage(defaults,id:id)
        }
        canvasSessions[id] = session
        return session
    }
    private func clearSession(_ id:UUID) {
        canvasSessions.removeValue(forKey:id)?.player.reset(retire:true)
        defaults.removeObject(forKey:ScriptPlayer.key(id))
    }
    @Published var showing: Widget? {
        didSet { if showing != oldValue { notes.clear(); syncMeters() } }
    }
    @Published var highlighted:ShelfStop?
    func hasMenu(_ item:Widget) -> Bool {
        if case .custom(let id) = item { return record(id)?.design.isNotes == true && design(id)?.isNotes == true }
        return item == .app(focus.id)
    }
    var stops:[ShelfStop] {
        (pinned + [.organize]).flatMap { item in
            let main = ShelfStop(widget:item)
            return hasMenu(item) ? [main,ShelfStop(widget:item,menu:true)] : [main]
        }
    }

    // 0.13 rewrites its "designs" array without canvas data. Keep the new
    // designs separately so opening an older app cannot flatten a mini app.
    private struct StoredCanvas:Codable {
        let index:Int
        let widget:SavedWidget
    }

    private func saveDesigns() {
        let canvases = saved.enumerated().compactMap { index,widget in
            widget.design.canvas == nil ? nil : StoredCanvas(index:index,widget:widget)
        }
        let encoder = JSONEncoder()
        guard let legacy = try? encoder.encode(saved.filter { $0.design.canvas == nil }),
              let current = try? encoder.encode(canvases) else { return }
        defaults.set(current,forKey:"canvasDesigns")
        defaults.set(legacy,forKey:"designs")
    }

    private static func loadDesigns(_ defaults:UserDefaults) -> [SavedWidget] {
        let decoder = JSONDecoder()
        let legacy = (try? decoder.decode([SavedWidget].self,from:defaults.data(forKey:"designs") ?? Data())) ?? []
        let canvases = (try? decoder.decode([StoredCanvas].self,from:defaults.data(forKey:"canvasDesigns") ?? Data())) ?? []
        // Early development builds also saved canvas widgets in the legacy array.
        let canvasIDs = Set(canvases.map { $0.widget.id })
        var seen = Set<UUID>()
        var designs = legacy.filter { !canvasIDs.contains($0.id) && $0.design.valid && seen.insert($0.id).inserted }
        for entry in canvases where entry.widget.design.valid && seen.insert(entry.widget.id).inserted {
            designs.insert(entry.widget,at:min(max(0,entry.index),designs.count))
        }
        return designs
    }

    init(defaults: UserDefaults = .standard, entries: [any AppWidget]? = nil) {
        let focus = FocusWidget(defaults:defaults)
        let bluetooth = BluetoothWidget()
        let tokens = TokenWidget()
        network = NetworkMeter(defaults:defaults)
        self.focus = focus
        notes = WhisperNotes(defaults:defaults)
        self.bluetooth = bluetooth
        self.tokens = tokens
        let tower = TowerWidget(defaults:defaults)
        self.tower = tower
        let entries = entries ?? [GrokWidget(),tokens,bluetooth,focus,tower]
        self.entries = entries
        self.defaults = defaults
        let allowed = Set((defaults.stringArray(forKey:"integrations") ?? []).compactMap(Integration.init(rawValue:)))
        self.enabled = allowed
        notes.setAccess(allowed.contains(.whisper))
        for case let widget as any IntegratedWidget in entries {
            widget.setAccess(Integration(rawValue:widget.id).map(allowed.contains) == true)
        }
        let original:[Widget] = [.fans,.sound]
        let builtins = original + entries.map { Widget.app($0.id) }
        self.builtins = builtins
        let designs = Self.loadDesigns(defaults)
        saved = designs
        let catalog = builtins + designs.map { Widget.custom($0.id) }
        let hidden = Set(defaults.stringArray(forKey:"hiddenWidgets") ?? [])
        func restore(_ ids:[String]) -> [Widget] {
            var seen = Set<String>()
            return ids.compactMap { id in
                if let source = Integration(rawValue:id), !allowed.contains(source) { return nil }
                return seen.insert(id).inserted ? catalog.first { $0.id == id } : nil
            }
        }
        pinned = restore(defaults.stringArray(forKey:"widgetPins") ?? original.map(\.id).filter { !hidden.contains($0) })
        let wasNative = defaults.bool(forKey:"nativeLauncher")
        native = defaults.object(forKey:"nativeLauncher") as? Bool ?? true
        compact = defaults.bool(forKey:"compactLauncher")
        menuColor = defaults.object(forKey:"menuColor") as? Bool ?? true
        let oldRPM = wasNative && (defaults.object(forKey:"showRPM") as? Bool ?? true)
        persistent = restore(defaults.stringArray(forKey:"persistentPins") ?? (oldRPM ? [Widget.fans.id] : []))
        syncMeters()
    }

    private func syncMeters() {
        let widgets = activeDesigns
        let readings = Set(widgets.flatMap(\.readings))
        let history = Set(widgets.filter { $0.canvas?.networkHistory == true }.flatMap(\.readings))
        network.setActive(readings.contains(where: { $0.isNetwork }),history:history)
        metrics.select(readings)
    }

    func sampleMetrics(visible:Bool) {
        guard !metrics.selected.isEmpty else { return }
        metrics.tick(visible:visible,menu:visible ? [] : Set(readings(displayed)))
    }

    func requiresAccess(_ item:Widget) -> Integration? {
        guard let source = Integration(rawValue:item.id), !enabled.contains(source) else { return nil }
        return source
    }

    func setIntegrations(_ requested:Set<Integration>) {
        let allowed = requested.union(lockedIntegrations)
        defaults.set(allowed.map(\.rawValue).sorted(),forKey:"integrations")
        let changed = allowed.symmetricDifference(enabled)
        for item in saved where !changed.isEmpty {
            let affected = item.active?.readings.contains { reading in
                if reading.isBluetooth { return changed.contains(.bluetooth) }
                if reading.isTower { return changed.contains(.tower) }
                if [.tokens,.week,.codex,.reset].contains(reading) { return changed.contains(.tokens) }
                return reading == .whisper && changed.contains(.whisper)
            }
            if affected == true { clearSession(item.id) }
        }
        enabled = allowed
        notes.setAccess(allowed.contains(.whisper))
        for case let widget as any IntegratedWidget in entries {
            widget.setAccess(Integration(rawValue:widget.id).map(allowed.contains) == true)
        }
        persistent = persistent.filter { requiresAccess($0) == nil }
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
        case .custom(let id): return record(id)?.design.title ?? "My widget"
        case .integrations: return "Integrations"
        case .studio: return "Widget Studio"
        case .organize: return "Customize Sightbar"
        }
    }
    func record(_ id:UUID) -> SavedWidget? { saved.first { $0.id == id } }
    // Only use the original recipe for managing a widget. All live surfaces,
    // refresh scheduling and keyboard actions go through the filtered design.
    func design(_ id:UUID) -> Recipe? { record(id)?.active }
    func binding(_ id:UUID) -> String? {
        guard design(id)?.actions.contains(.openApp) == true else { return nil }
        return record(id)?.appID
    }
    func bind(_ app:String,to id:UUID) {
        guard design(id)?.actions.contains(.openApp) == true, let index = saved.firstIndex(where:{ $0.id == id }) else { return }
        saved[index].appID = app
        saveDesigns()
    }
    func icon(_ item:Widget) -> String {
        if case .custom(let id) = item { return design(id)?.icon ?? "lock.fill" }
        if item == .app(tower.id) { return "antenna.radiowaves.left.and.right" }
        if item == .app(focus.id) { return "moon.fill" }
        if item == .app(bluetooth.id) { return "dot.radiowaves.left.and.right" }
        return item == .fans ? "fanblades.fill" : "speaker.wave.2.fill"
    }
    @discardableResult func install(_ design:Recipe,id:UUID?,pin:Bool,grants:Set<String>) -> Widget? {
        guard design.valid else { return nil }
        let uuid = id ?? UUID()
        let before = record(uuid)
        let item = Widget.custom(uuid)
        let approved = Recipe.effectiveGrants(grants.intersection(design.permissions))
        var widget = SavedWidget(id:uuid,design:design,grants:approved)
        if before?.design.canvas?.programIdentity != design.canvas?.programIdentity || before?.allowed != approved {
            clearSession(uuid)
        }
        if let index = saved.firstIndex(where:{ $0.id == uuid }) {
            if widget.active?.actions.contains(.openApp) == true { widget.appID = saved[index].appID }
            if showing == item { notes.clear() }
            saved[index] = widget
        } else { saved.insert(widget,at:0) }
        saveDesigns()
        if pin && !pinned.contains(item) {
            pinned.append(item)
            defaults.set(pinned.map(\.id),forKey:"widgetPins")
        }
        return item
    }
    func remove(_ id:UUID) {
        clearSession(id)
        let item = Widget.custom(id)
        if pinned.contains(item) { toggle(item) }
        persistent.removeAll { $0 == item }
        saved.removeAll { $0.id == id }
        saveDesigns()
    }
    func toggle(_ item:Widget,inMenu:Bool = false) {
        guard all.contains(item), requiresAccess(item) == nil else { return }
        var items = inMenu ? persistent : pinned
        if let index = items.firstIndex(of:item) { items.remove(at:index) }
        else {
            items.append(item)
            if inMenu { native = true; compact = false }
            lookup(item.id)?.refresh()
        }
        store(items,inMenu:inMenu)
    }

    private func store(_ items:[Widget],inMenu:Bool) {
        if inMenu { persistent = items }
        else {
            pinned = items
            defaults.set(items.map(\.id),forKey:"widgetPins")
        }
    }

    func move(_ item:Widget,by delta:Int,inMenu:Bool = false) {
        var items = inMenu ? persistent : pinned
        guard let i = items.firstIndex(of:item),items.indices.contains(i+delta) else { return }
        items.remove(at:i)
        items.insert(item,at:i+delta)
        store(items,inMenu:inMenu)
    }

    private func designs(_ items:[Widget]) -> [Recipe] {
        items.compactMap { item in
            guard case .custom(let id) = item else { return nil }
            return design(id)
        }
    }
    private func readings(_ items:[Widget]) -> [Recipe.Reading] { designs(items).flatMap(\.readings) }
    private var activeDesigns:[Recipe] {
        designs(pinned + displayed + [showing].compactMap { $0 })
    }
    private var customReadings:[Recipe.Reading] { activeDesigns.flatMap(\.readings) }
    var menuNeedsTower:Bool {
        displayed.contains(.app(tower.id)) || readings(displayed).contains(where: { $0.isTower })
    }
    var menuNeedsNetwork:Bool { readings(displayed).contains(where: { $0.isNetwork }) }
    var menuNeedsSound:Bool { displayed.contains(.sound) || readings(displayed).contains(.volume) }
    var menuNeedsFans:Bool { displayed.contains(.fans) || readings(displayed).contains(.fans) }
    var needsTower:Bool {
        guard enabled.contains(.tower) else { return false }
        let item = Widget.app(tower.id)
        return pinned.contains(item) || showing == item || customReadings.contains(where: { $0.isTower })
    }
    func refreshFeed(_ id:UUID) {
        guard design(id)?.readings.contains(.feed) == true else { return }
        feedReader.refresh(id) { [weak self] value in
            guard let self, self.design(id)?.readings.contains(.feed) == true else { return }
            if self.feeds[id] != value { self.feeds[id] = value }
        }
    }
    func refresh(menuOnly:Bool = false) {
        for case .custom(let id) in (menuOnly ? displayed : displayed + pinned + [showing].compactMap { $0 }) {
            refreshFeed(id)
        }
        let custom = menuOnly ? readings(displayed) : customReadings
        sampleMetrics(visible:!menuOnly)
        if custom.contains(where: { $0.isTower }) { tower.refresh() }
        if custom.contains(where:\.isBluetooth) { bluetooth.refresh() }
        if custom.contains(.focus) || focus.active { focus.refresh() }
        if custom.contains(where:{ [.tokens,.codex,.week,.reset].contains($0) }) { tokens.refresh() }
        for entry in entries where displayed.contains(.app(entry.id)) ||
            (!menuOnly && (pinned.contains(.app(entry.id)) || showing == .app(entry.id))) {
            entry.refresh()
        }
    }

    // Reserve the organizer and, only on overflow, the two paging controls.
    // Both window placement and the visible row use the same page geometry.
    struct Layout {
        let pages:[[Widget]]
        let index:Int
        let width:CGFloat
        let arrow:CGFloat
        var visible:[Widget] { pages[index] }
        func offset(_ item:Widget) -> CGFloat {
            if item == .organize { return width/2 - WidgetLibrary.padding - item.width/2 }
            var x = WidgetLibrary.padding + arrow - width/2
            for pin in visible {
                if item == pin { return x + pin.width/2 }
                x += pin.width + WidgetLibrary.divider
            }
            return 0
        }
    }

    func layout(available:CGFloat) -> Layout {
        let fixed = Self.padding * 2 + Widget.organize.width
        let width = pinned.reduce(fixed) { $0 + $1.width + Self.divider }
        guard width > available else { return Layout(pages:[pinned],index:0,width:width,arrow:0) }
        let arrow:CGFloat = 26
        let capacity = available - fixed - 2*arrow
        var pages = [[Widget]]()
        var row = [Widget]()
        var used:CGFloat = 0
        for item in pinned {
            let size = item.width + Self.divider
            if !row.isEmpty && used + size > capacity {
                pages.append(row)
                row = []
                used = 0
            }
            row.append(item)
            used += size
        }
        pages.append(row)
        let index = highlighted.flatMap { stop in pages.firstIndex { $0.contains(stop.widget) } } ?? 0
        return Layout(pages:pages,index:index,width:available,arrow:arrow)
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
                .buttonStyle(.plain).accessibilityLabel("Close")
        }
    }
}

extension View {
    func widgetCard(vertical:Bool = false,dismissInfo:(() -> Bool)? = nil) -> some View {
        self.panelNavigation(vertical:vertical,dismissInfo:dismissInfo).font(.system(size:12,weight:.medium))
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
