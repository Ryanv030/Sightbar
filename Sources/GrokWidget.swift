import SwiftUI

enum GrokDraft {
    // Grok's documented prompt link pre-fills an empty composer. It never sends.
    static func target(_ raw:String) -> String? {
        let input = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        if input.isEmpty { return "" }
        let id: String
        if let url = URL(string:input), url.scheme == "https",
           let host = url.host, ["grok.com","www.grok.com","x.ai","www.x.ai"].contains(host),
           url.pathComponents.count > 2 {
            id = url.lastPathComponent
        } else { id = input }
        let allowed = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        guard !id.isEmpty, id.count <= 160, id.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return id
    }

    static func link(_ text:String, target:String) -> URL? {
        let message = text.trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:.newlines).joined(separator:" ")
        guard !message.isEmpty, message.utf16.count <= 1000, let id = self.target(target) else { return nil }
        var url = URLComponents()
        url.scheme = "grokbot"
        url.host = "app"
        url.path = "/v1/prompt"
        var items = [URLQueryItem(name:"text",value:message)]
        if !id.isEmpty { items.insert(URLQueryItem(name:"id",value:id),at:0) }
        url.queryItems = items
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        return url.url
    }
}

@MainActor final class GrokWidget: ObservableObject, IntegratedWidget {
    let id = Integration.grok.rawValue
    let gate = IntegrationGate()
    var changingDeviceOrSending:Bool { busy }
    func clearReadings() {
        bots = []
        running = false
        notice = nil
    }
    let title = "Grok Bot"
    @Published private(set) var bots: [GrokBot] = []
    @Published private(set) var selected = UserDefaults.standard.string(forKey:"grokWidgetTarget") ?? ""
    @Published private var drafts: [String:String] = [:]
    @Published private(set) var busy = false
    @Published private(set) var running = false
    @Published private(set) var trusted: Bool
    private let checkAccess: () -> Bool

    init(checkAccess: @escaping () -> Bool = { AXIsProcessTrusted() }) {
        self.checkAccess = checkAccess
        trusted = checkAccess()
    }
    @Published private(set) var notice: String?
    @Published private(set) var uncertain = false
    lazy var icon = WidgetLink.application(id).map { NSWorkspace.shared.icon(forFile:$0.path) }
    var target: GrokBot? { bots.first { $0.id == selected } }
    var draft: String {
        get { drafts[selected] ?? "" }
        set {
            drafts[selected] = newValue
            notice = nil
        }
    }
    var message:String {
        draft.trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:.newlines).joined(separator:" ")
    }
    var link:URL? { GrokDraft.link(message,target:selected) }

    func refresh() {
        guard gate.enabled else { return }
        let state = !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty
        if state != running { running = state }
        refreshAccess()
        guard !busy, !uncertain else { return }
        let roster = try? BotRoster.read()
        let next = roster?.bots ?? []
        if bots != next { bots = next }
        if target == nil {
            let fallback = bots.first(where: { $0.id == roster?.last }) ?? bots.first
            if selected != fallback?.id ?? "" {
                selected = fallback?.id ?? ""
                notice = nil
            }
        }
    }

    func select(_ bot:GrokBot) {
        guard !busy, !uncertain, bots.contains(bot) else { return }
        selected = bot.id
        UserDefaults.standard.set(selected,forKey:"grokWidgetTarget")
        notice = nil
    }

    @discardableResult func refreshAccess() -> Bool {
        let current = checkAccess()
        if trusted != current { trusted = current }
        return current
    }

    // A setup click never becomes a send, even if permission just changed.
    func openAccessibility() {
        guard !refreshAccess() else { return }
        let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        if !NSWorkspace.shared.open(url) {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt:true] as CFDictionary)
        }
    }

    func revealCopy() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func acknowledge() {
        uncertain = false
        notice = nil
    }

    func send() {
        guard gate.enabled, !busy, !uncertain, let bot = target, link != nil else { return }
        guard refreshAccess() else { return }
        busy = true
        let text = message
        notice = "Checking \(bot.name)’s chat…"
        Task {
            let result = await GrokDelivery.send(text,to:bot)
            busy = false
            refreshAccess()
            switch result {
            case .submitted:
                drafts[bot.id] = nil
                notice = "Submitted to \(bot.name)."
            case .unconfirmed:
                uncertain = true
                notice = "Check \(bot.name)’s chat before retrying. Delivery is unconfirmed."
            case .notVerified(let reason):
                notice = reason.rawValue
            case .needsPermission:
                notice = nil
            case .unavailable:
                notice = "Grok Bot or the selected bot is unavailable. Check the app."
            }
        }
    }

    func badge() -> AnyView { AnyView(GrokBadge(bot:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(GrokPanel(bot:self,close:close)) }
}

private struct GrokBadge: View {
    @ObservedObject var bot:GrokWidget
    var body: some View {
        HStack(spacing:6) {
            if let icon = bot.icon { Image(nsImage:icon).resizable().frame(width:23,height:23) }
            Text("Grok Bot").font(.system(size:13,weight:.bold,design:.rounded))
            if bot.busy { ProgressView().controlSize(.mini) }
            else if bot.uncertain { Image(systemName:"exclamationmark.circle").foregroundStyle(.orange) }
            else if !bot.draft.isEmpty { Image(systemName:"pencil").font(.caption).foregroundStyle(Color.violet) }
            else { Circle().fill(bot.running ? Color.lime : Color.dim).frame(width:6,height:6) }
        }
    }
}

private struct GrokPanel: View {
    @ObservedObject var bot:GrokWidget
    let close: () -> Void
    @State private var failed = false
    @FocusState private var focus: Bool

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Grok Bot",symbol:"paperplane.fill",close:close)
            HStack {
                Text("Send to").foregroundStyle(Color.dim)
                Spacer()
                Button { bot.refresh() } label: {
                    Label("Refresh",systemImage:"arrow.clockwise").font(.caption)
                }.foregroundStyle(Color.violet)
            }
            if bot.bots.isEmpty {
                VStack(alignment:.leading,spacing:10) {
                    Text("No bots found. Open Grok Bot and sign in, then refresh.").fixedSize(horizontal:false,vertical:true)
                    Button("Open Grok Bot") { open(nil) }.foregroundStyle(Color.lime)
                }
            } else {
                ScrollView {
                    Grid(horizontalSpacing:6,verticalSpacing:6) {
                        ForEach(Array(stride(from:0,to:bot.bots.count,by:3)),id:\.self) { start in
                            GridRow {
                                ForEach(bot.bots[start..<min(start+3,bot.bots.count)]) { entry in
                                    let picked = entry.id == bot.selected
                                    Button {
                                        bot.select(entry)
                                        failed = false
                                        focus = true
                                    } label: {
                                        Text(entry.name).lineLimit(1).font(.system(size:12,weight:.semibold,design:.rounded))
                                            .padding(.horizontal,8)
                                            .frame(maxWidth:.infinity).frame(height:30)
                                            .foregroundStyle(picked ? Color.ink : Color.cream)
                                            .background(picked ? Color.lime : Color.white.opacity(0.07),in:Capsule())
                                            .contentShape(Capsule())
                                    }.help(entry.name).disabled(bot.busy || bot.uncertain)
                                }
                            }
                        }
                    }
                }.frame(height:bot.bots.count <= 3 ? 30 : 68)
                TextField("Message \(bot.target?.name ?? "bot")…",text:$bot.draft,axis:.vertical)
                    .font(.system(size:14)).textFieldStyle(.plain).lineLimit(4...4).panelField($focus)
                    .padding(11).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:11))
                    .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(Color.violet.opacity(focus ? 0.7 : 0.22)))
                    .disabled(bot.busy || bot.uncertain)
                HStack {
                    Button("Clear") { bot.draft = ""; focus = true }.disabled(bot.draft.isEmpty || bot.busy || bot.uncertain)
                    Spacer()
                    Text("\(bot.message.utf16.count) / 1000").monospacedDigit().foregroundStyle(bot.message.utf16.count > 1000 ? Color.orange : Color.dim)
                }.font(.caption)
                VStack(alignment:.leading,spacing:5) {
                    HStack(spacing:5) {
                        Image(systemName:bot.trusted ? "checkmark.circle.fill" : "hand.raised.fill")
                        Text(bot.trusted ? "Accessibility on" : "Accessibility needed")
                        Spacer()
                        if !bot.trusted {
                            Button("Show Sightbar") { bot.revealCopy() }.foregroundStyle(Color.violet)
                                .help("Reveal this copy in Finder to add it in Accessibility")
                            Button { bot.refreshAccess() } label: {
                                Image(systemName:"arrow.clockwise").frame(width:20,height:18)
                            }.help("Recheck access").accessibilityLabel("Recheck access")
                        }
                    }.font(.system(size:12,weight:.semibold))
                        .foregroundStyle(bot.trusted ? Color.lime : .orange).frame(height:18)
                    Text(failed ? "Couldn’t open Grok Bot." : bot.notice ?? (bot.trusted
                        ? "Send checks the selected bot and draft in Grok first."
                        : "Enable this copy of Sightbar in Accessibility. If it’s already on, quit and reopen Sightbar."))
                        .foregroundStyle(failed || bot.uncertain ? Color.orange : Color.dim)
                        .frame(maxWidth:.infinity,alignment:.leading).lineLimit(3).frame(height:46,alignment:.top)
                }
                HStack {
                    if bot.uncertain {
                        Button("Check chat") { open(nil) }.foregroundStyle(Color.violet)
                        Spacer()
                        Button("I checked") { bot.acknowledge() }.foregroundStyle(Color.lime)
                    } else {
                        Button("Review in Grok") { open(bot.link) }
                            .foregroundStyle(Color.violet).disabled(bot.link == nil || bot.busy)
                        Spacer()
                        if bot.trusted {
                            action(bot.busy ? "Sending…" : "Send to \(bot.target?.name ?? "bot")",
                                   symbol:"paperplane.fill",disabled:bot.busy || bot.link == nil,perform:bot.send)
                        } else {
                            action("Open Settings",symbol:"gearshape.fill",disabled:bot.busy,perform:bot.openAccessibility)
                        }
                    }
                }
            }
        }.widgetCard()
            .onAppear { bot.refresh(); focus = true }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
                bot.refreshAccess()
            }
            .task {
                while !Task.isCancelled {
                    do { try await Task.sleep(for:.seconds(1)) } catch { return }
                    bot.refreshAccess()
                }
            }
    }

    private func action(_ title:String,symbol:String,disabled:Bool,perform:@escaping () -> Void) -> some View {
        Button(action:perform) {
            Label(title,systemImage:symbol)
                .font(.system(size:13,weight:.bold,design:.rounded)).lineLimit(1)
                .padding(.horizontal,13).frame(height:33).foregroundStyle(Color.ink)
                .background(Color.lime,in:Capsule()).opacity(disabled ? 0.5 : 1)
        }.disabled(disabled)
    }

    private func open(_ url:URL?) {
        WidgetLink.open(bot.id,link:url) { success in
            failed = !success
            if success { close() }
        }
    }
}
