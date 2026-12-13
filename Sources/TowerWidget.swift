import SwiftUI

@MainActor final class TowerWidget: ObservableObject, IntegratedWidget {
    let id = Integration.tower.rawValue
    let gate = IntegrationGate()
    func clearReadings() {
        activity = nil
        running = false
        checkedAt = nil
        issue = nil
    }
    let title = "Agent Control Tower"
    var shortcut = "⌃⌥T"
    @Published private(set) var activity:TowerActivity?
    @Published private(set) var checkedAt:Date?
    @Published private(set) var issue:TowerActivity.Issue?
    @Published private(set) var running = false
    @Published private(set) var busy = false
    @Published var showInHandle:Bool {
        didSet { defaults.set(showInHandle,forKey:"showTower") }
    }
    private let defaults:UserDefaults
    init(defaults:UserDefaults) {
        self.defaults = defaults
        showInHandle = defaults.object(forKey:"showTower") as? Bool ?? true
    }
    var live:TowerActivity? { running && issue == nil ? activity : nil }
    var summary:String {
        guard let live else { return running ? "T3 status unavailable" : "T3 Code is closed" }
        return "\(live.count(.working)) working, \(live.count(.attention)) need attention, \(live.count(.done)) done"
    }
    func refresh() {
        guard let grant = gate.grant else { return }
        let active = !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty
        if running != active { running = active }
        guard active else {
            if activity != nil { activity = nil }
            if issue != nil { issue = nil }
            return
        }
        guard !busy else { return }
        busy = true
        Task {
            let result = await Task.detached(priority:.utility) {
                Result { try TowerActivity.read() }
            }.value
            defer { busy = false }
            guard grant == gate.grant, running else { return }
            switch result {
            case .success(let snapshot):
                checkedAt = Date()
                if activity != snapshot { activity = snapshot }
                if issue != nil { issue = nil }
            case .failure(let error):
                issue = error as? TowerActivity.Issue ?? .unreadable
            }
        }
    }
    func badge() -> AnyView { AnyView(TowerBadge(source:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(TowerPanel(source:self,close:close)) }
}

private extension TowerLane {
    var name:String {
        switch self {
        case .working: return "Working"
        case .attention: return "Needs you"
        case .done: return "Done"
        }
    }
    var key:KeyEquivalent {
        switch self {
        case .working: return "1"
        case .attention: return "2"
        case .done: return "3"
        }
    }
    var symbol:String {
        switch self {
        case .working: return "waveform"
        case .attention: return "exclamationmark.bubble.fill"
        case .done: return "checkmark.circle.fill"
        }
    }
    var tint:Color {
        switch self {
        case .working: return .lime
        case .attention: return Color(0xFFBF84)
        case .done: return .violet
        }
    }
}

private struct TowerBadge:View {
    @ObservedObject var source:TowerWidget
    var body:some View {
        HStack(spacing:6) {
            if let live = source.live {
                ForEach(TowerLane.allCases,id:\.self) { lane in
                    HStack(spacing:3) {
                        Image(systemName:lane.symbol).font(.system(size:11,weight:.bold))
                        Text("\(live.count(lane))").monospacedDigit()
                    }.foregroundStyle(lane.tint)
                }
            } else {
                Text("T3").foregroundStyle(Color.violet)
                Text(source.running ? "—" : "Closed").foregroundStyle(Color.dim)
            }
        }.font(.system(size:13,weight:.bold,design:.rounded))
            .lineLimit(1).minimumScaleFactor(0.72).padding(.horizontal,4)
            .accessibilityLabel(source.summary)
    }
}

private struct TowerPanel:View {
    @ObservedObject var source:TowerWidget
    let close:() -> Void
    @State private var selection:TowerLane?
    @State private var search = ""
    @State private var hovered:String?
    @State private var highlighted:String?
    @State private var expanded:Set<String> = []
    @FocusState private var typing:Bool
    @State private var openFailed = false
    @State private var opening = false

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:9) {
                if let url = WidgetLink.application(source.id) {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:27,height:27)
                }
                Text(source.title).font(.system(size:16,weight:.bold,design:.rounded))
                Spacer()
                Button { open(TowerActivity.newChat) } label: {
                    Label("New chat",systemImage:"plus").fontWeight(.bold)
                        .padding(.horizontal,12).frame(height:28).foregroundStyle(Color.ink)
                        .background(Color.lime,in:Capsule()).contentShape(Capsule())
                }.disabled(opening).keyboardShortcut("n",modifiers:.command).help("New chat in T3 Code · ⌘N")
                Button(action:close) {
                    Image(systemName:"xmark.circle.fill").font(.system(size:17)).foregroundStyle(Color.dim)
                }.buttonStyle(.plain).accessibilityLabel("Close")
            }
            HStack(spacing:7) {
                ForEach(TowerLane.allCases,id:\.self) { lane in
                    filter(lane)
                }
            }
            HStack(spacing:7) {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.dim)
                TextField("Find a chat, project or model",text:$search)
                    .textFieldStyle(.plain).lineLimit(1).foregroundStyle(Color.cream)
                    .panelField($typing,browse:navigate)
                    .onChange(of:search) { highlighted = nil }
                if let live = source.live {
                    keyHint(matches(live))
                }
                if !search.isEmpty || selection != nil {
                    Button("Clear") { search = ""; selection = nil }
                        .font(.caption.bold()).foregroundStyle(Color.lime)
                }
            }.padding(.horizontal,10).frame(height:30).background(.black.opacity(0.21),in:RoundedRectangle(cornerRadius:9))
            SwiftUI.Group {
                if let activity = source.live { list(activity) }
                else { unavailable }
            }.frame(maxWidth:.infinity).frame(height:276)
            Divider()
            HStack(spacing:9) {
                Button { source.refresh() } label: {
                    Image(systemName:"arrow.clockwise").frame(width:18,height:18).contentShape(Rectangle())
                }.help("Refresh T3 activity").accessibilityLabel("Refresh").disabled(source.busy)
                if openFailed {
                    Text("Couldn’t open T3 Code.").foregroundStyle(Color.orange)
                } else if source.live != nil, let date = source.checkedAt {
                    Text("Updated " + date.formatted(date:.omitted,time:.standard))
                        .monospacedDigit().lineLimit(1).help("This Mac · Checks every 2 seconds")
                } else { Text("This Mac") }
                Spacer()
                if UserDefaults.standard.object(forKey:"nativeLauncher") as? Bool == false {
                    Toggle("Beside glasses",isOn:$source.showInHandle).toggleStyle(.checkbox).controlSize(.small)
                        .tint(Color.lime).panelAction { source.showInHandle.toggle() }
                }
                Text(source.shortcut).fontWeight(.semibold).padding(.horizontal,6).frame(height:21)
                    .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:6))
            }.font(.system(size:11,weight:.medium)).foregroundStyle(Color.dim)
        }.panelNavigation().font(.system(size:12,weight:.medium)).foregroundStyle(Color.cream)
            .padding(16).frame(width:452).modifier(Rail()).preferredColorScheme(.dark)
            .onAppear { typing = true }
            .onChange(of:selection) { highlighted = nil }
            .onChange(of:typing) { if !typing { highlighted = nil } }
    }

    private func filter(_ lane:TowerLane) -> some View {
        let selected = selection == lane
        return Button { selection = selected ? nil : lane } label: {
            HStack(spacing:6) {
                Image(systemName:lane.symbol).font(.system(size:13,weight:.bold)).foregroundStyle(lane.tint)
                Text(lane.name).font(.system(size:11,weight:.semibold))
                    .foregroundStyle(selected ? lane.tint : Color.cream)
                Spacer(minLength:0)
                Text(source.live.map { String($0.count(lane)) } ?? "–")
                    .font(.system(size:18,weight:.bold,design:.rounded)).monospacedDigit().foregroundStyle(lane.tint)
            }.lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal,10).frame(maxWidth:.infinity).frame(height:41)
                .background(lane.tint.opacity(selected ? 0.17 : 0.07),in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(lane.tint.opacity(selected ? 0.7 : 0.1)))
                .contentShape(Rectangle())
        }.keyboardShortcut(lane.key,modifiers:.command)
            .help((selected ? "Show all" : "Show " + lane.name) + " · ⌘" + String(lane.key.character))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var query:String { search.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func matches(_ activity:TowerActivity) -> [TowerThread] {
        activity.visible(lane:selection,query:query,expanded:expanded)
    }

    private func navigate(_ key:BrowseKey,tab:Bool) -> Bool {
        guard let live = source.live else { return false }
        let rows = matches(live)
        guard !rows.isEmpty else { return false }
        // Arrows wrap inside search results. Tab continues into the other controls.
        if tab, let highlighted,
           (key == .next && highlighted == rows.last?.id) ||
           (key == .previous && highlighted == rows.first?.id) {
            self.highlighted = nil
            return false
        }
        guard let id = key.target(in:rows.map(\.id),from:highlighted) else { return true }
        if key == .open {
            if let row = rows.first(where:{ $0.id == id }) { open(row.url) }
        } else {
            highlighted = id
            typing = true
        }
        return true
    }

    @ViewBuilder private func keyHint(_ rows:[TowerThread]) -> some View {
        if !rows.isEmpty {
            if let highlighted, let i = rows.firstIndex(where: { $0.id == highlighted }) {
                Text("\(i+1) / \(rows.count)   ↵").font(.caption.bold()).monospacedDigit().foregroundStyle(Color.lime)
            } else {
                Text("Tab ⇥").font(.caption.weight(.medium)).foregroundStyle(Color.dim)
                    .padding(.horizontal,6).frame(height:19).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:5))
            }
        }
    }

    @ViewBuilder private func list(_ activity:TowerActivity) -> some View {
        let rows = matches(activity)
        if rows.isEmpty {
            let filtered = selection != nil || !query.isEmpty
            VStack(spacing:9) {
                Image(systemName:filtered ? "line.3.horizontal.decrease.circle" : "checkmark.circle")
                    .font(.system(size:24)).foregroundStyle(Color.lime)
                Text(filtered ? "No matching chats" : "No active chats or recent results")
                if filtered { Button("Show all") { search = ""; selection = nil }.foregroundStyle(Color.violet) }
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing:4) {
                        ForEach(rows) { row in
                            tile(row,agents:activity.children[row.id] ?? [])
                        }
                    }
                }.buttonStyle(.plain).id((selection?.name ?? "") + query)
                    .onChange(of:highlighted) {
                        if let highlighted { proxy.scrollTo(highlighted) }
                    }
                    .onChange(of:rows.map(\.id)) {
                        if let highlighted,rows.contains(where: { $0.id == highlighted }) {
                            proxy.scrollTo(highlighted)
                        }
                    }
            }
        }
    }

    private func tile(_ row:TowerThread,agents:[TowerThread]) -> some View {
        let over = hovered == row.id
        let picked = highlighted == row.id
        return HStack(spacing:6) {
            if !agents.isEmpty {
                let shown = expanded.contains(row.id)
                Button {
                    if shown {
                        expanded.remove(row.id)
                        if agents.contains(where:{ $0.id == highlighted }) { highlighted = row.id }
                    } else { expanded.insert(row.id) }
                } label: {
                    HStack(spacing:3) {
                        Image(systemName:shown ? "chevron.down" : "chevron.right").font(.system(size:9,weight:.bold))
                        Text(String(agents.count)).monospacedDigit()
                    }.font(.system(size:11,weight:.bold)).foregroundStyle(row.lane.tint)
                        .frame(minWidth:28,minHeight:28).background(row.lane.tint.opacity(0.11),in:RoundedRectangle(cornerRadius:8))
                        .contentShape(Rectangle())
                }
                .keyboardShortcut(picked ? KeyboardShortcut("d",modifiers:.command) : nil)
                .accessibilityLabel((shown ? "Hide" : "Show") + " \(agents.count) subagents")
                .help("\(agents.count) subagents · ⌘D when selected")
            }
            Button { open(row.url) } label: {
                HStack(spacing:10) {
                    if agents.isEmpty {
                        Image(systemName:row.parentID == nil ? row.lane.symbol : "arrow.turn.down.right")
                            .foregroundStyle(row.lane.tint).font(.system(size:14,weight:.semibold))
                            .frame(width:28,height:28).background(row.lane.tint.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text(row.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
                        HStack(spacing:4) {
                            Text(row.parentID == nil ? row.project : "Subagent").layoutPriority(1)
                            if !row.model.isEmpty { Text("·"); Text(row.model) }
                        }.font(.system(size:11)).lineLimit(1).foregroundStyle(Color.dim)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    VStack(alignment:.trailing,spacing:4) {
                        Text(row.state).fontWeight(.semibold).foregroundStyle(row.lane.tint)
                        TimelineView(.periodic(from:.now,by:row.lane == .done ? 30 : 1)) { context in
                            Text(row.age(at:context.date)).monospacedDigit().foregroundStyle(Color.dim)
                        }
                    }.font(.system(size:11)).frame(width:66,alignment:.trailing)
                    Image(systemName:picked ? "return" : "arrow.up.right").font(.system(size:10,weight:.bold))
                        .foregroundStyle(over || picked ? Color.lime : Color.dim)
                }.frame(height:52).contentShape(Rectangle())
            }.help("Open in T3 Code · " + row.title).disabled(opening)
        }.padding(.horizontal,10)
            .background(.white.opacity(over ? 0.10 : 0.038),in:RoundedRectangle(cornerRadius:10))
            .keyboardHighlight(picked)
            .padding(.leading,row.parentID == nil ? 0 : 20)
            .onHover { inside in
                if inside { hovered = row.id } else if hovered == row.id { hovered = nil }
            }
    }

    private var unavailable:some View {
        VStack(spacing:12) {
            Image(systemName:"antenna.radiowaves.left.and.right").font(.system(size:24)).foregroundStyle(Color.violet)
            if !source.running {
                Text("Open T3 Code to see live activity.")
                Button("Open T3 Code ↗") { open(nil) }.foregroundStyle(Color.lime)
            } else if let issue = source.issue {
                switch issue {
                case .missing: Text("No T3 desktop data found on this Mac.")
                case .busy: Text("T3 is busy. Retrying…")
                case .unreadable: Text("Can’t read local T3 activity.")
                case .incompatible: Text("This version of T3 stores activity differently.")
                }
                Button("Retry") { source.refresh() }.foregroundStyle(Color.lime)
            } else { Text("Checking T3 activity…") }
        }
    }

    private func open(_ url:URL?) {
        guard !opening else { return }
        openFailed = false
        opening = true
        WidgetLink.open(source.id,link:url) { ok in
            opening = false
            openFailed = !ok
            if ok { close() }
        }
    }
}
