import SwiftUI

enum Integration:String,CaseIterable {
    case tower = "com.t3tools.t3code"
    case grok = "com.anysphere.sand"
    case tokens = "local.tokenmeter.app"
    case bluetooth = "builtin:bluetooth"

    var title:String {
        switch self {
        case .tower: return "T3 Code"
        case .grok: return "Grok Bot"
        case .tokens: return "Token Meter"
        case .bluetooth: return "Bluetooth"
        }
    }
    var detail:String {
        switch self {
        case .tower: return "Chat titles, projects and agent activity. Show counts beside the glasses."
        case .grok: return "Bot names and IDs for your current account. You choose when to send."
        case .tokens: return "Usage totals and plan limits from the local Token Meter cache."
        case .bluetooth: return "Paired device names, connections and available battery levels."
        }
    }
}

// A fresh ID on every grant keeps results from an earlier grant out of
// a later session. Only the library changes access, including at startup.
@MainActor final class IntegrationGate {
    private(set) var grant:UUID?
    var enabled:Bool { grant != nil }
    fileprivate func update(_ allow:Bool) {
        if allow != enabled { grant = allow ? UUID() : nil }
    }
}

@MainActor protocol IntegratedWidget:AppWidget {
    var gate:IntegrationGate { get }
    var changingDeviceOrSending:Bool { get }
    func clearReadings()
}

extension IntegratedWidget {
    var changingDeviceOrSending:Bool { false }
    func setAccess(_ allow:Bool) {
        gate.update(allow)
        if !allow { clearReadings() }
    }
}

struct IntegrationPanel:View {
    let firstRun:Bool
    let requested:Integration?
    let locked:Set<Integration>
    let save:(Set<Integration>) -> Void
    let close:() -> Void
    @State private var selection:Set<Integration>
    @State private var highlighted:Target?
    private enum Target:Equatable { case source(Integration), save }

    init(library:WidgetLibrary,requested:Integration?,save:@escaping (Set<Integration>) -> Void,
         close:@escaping () -> Void) {
        self.firstRun = !library.reviewedIntegrations
        self.requested = requested
        self.locked = library.lockedIntegrations
        self.save = save
        self.close = close
        _selection = State(initialValue:library.enabled)
    }

    private var sources:[Integration] {
        if let requested { return [requested] + Integration.allCases.filter { $0 != requested } }
        return Integration.allCases
    }
    private var actionTitle:String {
        if let requested, selection.contains(requested) { return "Save and open " + requested.title }
        return firstRun ? (selection.isEmpty ? "Use fans and sound" : "Continue to widgets") : "Save changes"
    }
    private func toggle(_ source:Integration) {
        guard !locked.contains(source) else { return }
        if selection.contains(source) { selection.remove(source) } else { selection.insert(source) }
    }
    private func navigate(_ key:BrowseKey) -> Bool {
        let items = sources.filter { !locked.contains($0) }.map(Target.source) + [.save]
        guard let next = key.target(in:items,from:highlighted) else { return true }
        if key == .open {
            switch next {
            case .source(let source): toggle(source)
            case .save: save(selection)
            }
        } else { highlighted = next }
        return true
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:firstRun ? "Choose data sources" : "Integrations",symbol:"hand.raised.fill",close:close)
            Text(requested.map { "Enable \($0.title) below to open this widget." } ??
                 "Fans and sound are ready. Choose what else widgets can read on this Mac.")
                .foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
            VStack(spacing:5) {
                ForEach(sources,id:\.self) { source in
                    Button { toggle(source) } label: {
                        HStack(spacing:10) {
                            Image(systemName:selection.contains(source) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size:17)).foregroundStyle(selection.contains(source) ? Color.lime : Color.dim)
                            VStack(alignment:.leading,spacing:3) {
                                Text(source.title).fontWeight(.bold)
                                Text(locked.contains(source) ? "Action in progress. Reopen to change access." : source.detail)
                                    .foregroundStyle(Color.dim).font(.system(size:11)).fixedSize(horizontal:false,vertical:true)
                            }
                            Spacer(minLength:0)
                        }.padding(10).frame(maxWidth:.infinity,alignment:.leading)
                            .background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
                    }.keyboardHighlight(highlighted == .source(source)).disabled(locked.contains(source))
                        .accessibilityValue(selection.contains(source) ? "On" : "Off")
                }
            }
            Text("Change these anytime in Integrations. Turning off a source unpins its widget.")
                .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
            Button { save(selection) } label: {
                Text(actionTitle).fontWeight(.bold).frame(maxWidth:.infinity).frame(height:34)
                    .foregroundStyle(Color.ink).background(Color.lime,in:Capsule()).contentShape(Capsule())
            }.keyboardHighlight(highlighted == .save,radius:17)
        }.widgetCard().onBrowseKey(navigate)
    }
}
