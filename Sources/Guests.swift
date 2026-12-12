import AppKit

enum Group: String, CaseIterable, Identifiable {
    case all = "All", chat = "Chat", web = "Web", dev = "Dev", create = "Create", tools = "Tools"
    var id: String { rawValue }

    static func suggested(for id: String, category: String?) -> Group {
        switch id.lowercased() {
        case "com.apple.safari", "com.google.chrome", "org.mozilla.firefox", "company.thebrowser.dia",
             "company.thebrowser.browser", "com.microsoft.edgemac", "com.brave.browser": return .web
        case "com.tinyspeck.slackmacgap", "com.apple.mobilesms", "net.whatsapp.whatsapp",
             "com.apple.mail", "com.anthropic.claudefordesktop", "com.openai.chat", "com.openai.codex",
             "local.hermit.chat", "com.anysphere.sand", "us.zoom.xos", "com.hnc.discord": return .chat
        case "com.1password.1password": return .tools
        case "com.apple.dt.devices", "com.apple.scripteditor2", "com.apple.terminal": return .dev
        case "com.apple.preview", "com.apple.textedit", "com.mazzystar.whispermemo": return .create
        default: break
        }
        switch category?.split(separator:".").last {
        case "developer-tools": return .dev
        case "social-networking": return .chat
        case "music", "graphics-design", "photography", "video", "entertainment": return .create
        default: return .tools
        }
    }
}

struct Guest: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    let url: URL
    let suggested: Group
    let accessory: Bool

    @MainActor static func running() -> [Guest] {
        let apps = NSWorkspace.shared.runningApplications
        var result = [String:Guest]()
        // Prefer the foreground instance if an app also has a status helper.
        for app in apps.sorted(by: { $0.activationPolicy.rawValue < $1.activationPolicy.rawValue }) {
            guard !app.isTerminated, app.activationPolicy != .prohibited,
                  let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                  result[id] == nil, let name = app.localizedName,
                  let url = app.bundleURL, url.pathExtension == "app" else { continue }
            let accessory = app.activationPolicy == .accessory
            if accessory {
                guard !id.hasPrefix("com.apple."), !url.path.contains(".app/"),
                      !url.path.contains("/Library/Caches/"), !name.hasSuffix("Agent"),
                      !name.hasSuffix("Helper"), !id.hasSuffix(".CUAService") else { continue }
            }
            let category = Bundle(url:url)?.object(forInfoDictionaryKey:"LSApplicationCategoryType") as? String
            result[id] = Guest(id:id,name:name,icon:app.icon ?? NSWorkspace.shared.icon(forFile:url.path),
                               url:url,suggested:Group.suggested(for:id,category:category),accessory:accessory)
        }
        // Docker's nested Desktop app and its menu extra share the same icon.
        if result["com.electron.dockerdesktop"] != nil { result.removeValue(forKey:"com.docker.docker") }
        return Array(result.values)
    }
}

@MainActor
final class GuestList: ObservableObject {
    @Published private(set) var apps: [Guest]
    @Published private(set) var order: [String]
    @Published private(set) var groups: [String:String]
    @Published var browsingApps = false
    @Published var group: Group = .all
    @Published var highlighted:String?
    @Published var query = "" {
        didSet { highlighted = nil; page = 0 }
    }
    @Published var page = 0
    @Published var available: CGFloat = 1200
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, apps: [Guest]? = nil) {
        self.defaults = defaults
        self.apps = apps ?? Guest.running()
        self.order = defaults.stringArray(forKey:"shelfOrder") ?? []
        self.groups = defaults.dictionary(forKey:"launcherGroups") as? [String:String] ?? [:]
    }

    func refresh() {
        apps = Guest.running()
        if let highlighted, let index = filtered.firstIndex(where:{ $0.id == highlighted }) {
            page = index/capacity
        }
    }

    func navigate(_ key:BrowseKey) -> Guest? {
        let matches = filtered
        guard !matches.isEmpty else { return nil }
        let ids = matches.map(\.id)
        let target:String?
        if highlighted == nil {
            target = key == .previous ? (currentPage == 0 ? ids.last : visible.last?.id) : visible.first?.id
        } else {
            target = key.target(in:ids,from:highlighted)
        }
        guard let target,let index = ids.firstIndex(of:target) else { return nil }
        if key == .open { return matches[index] }
        highlighted = target
        page = index/capacity
        return nil
    }

    func changePage(_ direction:Int) {
        highlighted = nil
        page = max(0,min(pageCount-1,currentPage + direction))
    }

    func category(_ guest: Guest) -> Group {
        groups[guest.id].flatMap(Group.init(rawValue:)) ?? guest.suggested
    }

    func choose(_ tab: Group) {
        query = ""
        group = tab
    }

    func assign(_ id: String, to destination: Group?) {
        guard destination != .all else { return }
        groups[id] = destination?.rawValue
        defaults.set(groups,forKey:"launcherGroups")
    }

    var ordered: [Guest] {
        let ranks = Dictionary(uniqueKeysWithValues:order.enumerated().map { ($1,$0) })
        let tabs = Group.allCases
        return apps.sorted { a,b in
            let i = ranks[a.id] ?? Int.max
            let j = ranks[b.id] ?? Int.max
            if i != j { return i < j }
            if category(a) != category(b) { return tabs.firstIndex(of:category(a))! < tabs.firstIndex(of:category(b))! }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    var filtered: [Guest] {
        ordered.filter {
            if !query.isEmpty { return $0.name.localizedCaseInsensitiveContains(query) }
            return group == .all || category($0) == group
        }
    }

    func move(_ id: String, to target: Int, within visible: [String]) {
        guard let source = visible.firstIndex(of:id), visible.indices.contains(target), source != target else { return }
        let all = ordered.map(\.id)
        guard Set(visible).isSubset(of:Set(all)) else { return }
        var edited = visible
        edited.insert(edited.remove(at:source), at:target)
        var replacements = edited.makeIterator()
        order = all.map { visible.contains($0) ? replacements.next()! : $0 } + order.filter { !all.contains($0) }
        defaults.set(order,forKey:"shelfOrder")
    }

    func resetOrder() {
        order = []
        highlighted = nil
        defaults.removeObject(forKey:"shelfOrder")
        page = 0
    }

    var capacity: Int { max(1,Int((available - 84) / 40)) }
    var pageCount: Int { max(1,(filtered.count+capacity-1)/capacity) }
    var currentPage: Int { min(page,pageCount-1) }
    var visible: [Guest] {
        let matches = filtered
        let last = max(0,(matches.count-1)/capacity)
        return Array(matches.dropFirst(min(page,last)*capacity).prefix(capacity))
    }
    var rowWidth: CGFloat {
        let count = filtered.count
        let last = max(0,(count-1)/capacity)
        let shown = min(capacity,count-min(page,last)*capacity)
        return max(240,CGFloat(shown)*40 + 26 + (last > 0 ? 52 : 0))
    }
}
