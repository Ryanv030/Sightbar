import SwiftUI
import UniformTypeIdentifiers

extension Recipe.Reading {
    var sampleHistory:[Int?] {
        self == .cpu ? [12,17,22,32,19,16,24,49,42,33,31,12,10,9,25,64,76,52,31,24,27,23,19,15,18,23,29,37,34,28]
                     : [4,5,8,12,8,7,6,8,28,44,28,19,21,17,11,9,18,15,31,25,21,10,10,7,5,8,12,21,14,9]
    }
    var sample:ReadingValue {
        switch self {
        case .cpu: return ReadingValue("28%",amount:28)
        case .gpu: return ReadingValue("9%",amount:9)
        case .btConnected: return ReadingValue("2",amount:2)
        case .btPaired: return ReadingValue("5",amount:5)
        case .wifiSignal,.wifiNoise,.wifiSNR,.wifiRate:
            let sample = WiFiLink(powered:true,rssi:-54,noise:-93,rate:866)
            return ReadingValue(wifi:sample,reading:self)
        case .battery: return ReadingValue("82%",82)
        case .storage: return ReadingValue("98 GB",amount:98000000000)
        case .uptime: return ReadingValue("6h 12m",amount:372)
        case .clock: return ReadingValue("9:41 AM")
        case .date: return ReadingValue("May 12")
        case .fans: return ReadingValue("3200 RPM",amount:3200)
        case .volume: return ReadingValue("40%",amount:40)
        case .airpods: return ReadingValue("72%",72)
        case .tokens: return ReadingValue("18K TOK",amount:18000)
        case .week: return ReadingValue("147K TOK",amount:147000)
        case .codex: return ReadingValue("65%",65)
        case .reset: return ReadingValue("2h 15m",amount:135)
        case .focus: return ReadingValue("Focused",amount:1)
        case .working: return ReadingValue("3",amount:3)
        case .attention: return ReadingValue("1",amount:1)
        case .done: return ReadingValue("5",amount:5)
        case .whisper: return ReadingValue("Notes")
        case .dataToday: return ReadingValue(Traffic.formatTotal(2_410_000_000),amount:2410000000)
        case .session: return ReadingValue(Traffic.formatTotal(615_000_000),amount:615000000)
        case .download: return ReadingValue(Traffic.formatRate(1_240_000),amount:9.92)
        case .upload: return ReadingValue(Traffic.formatRate(218_000),amount:1.744)
        case .feed: return ReadingValue("3 ready")
        }
    }
    var accessKey:String { "read." + rawValue }
    var disclosure:String {
        switch self {
        case .btConnected: return "Count connected Bluetooth devices"
        case .btPaired: return "Count paired Bluetooth devices"
        case .cpu,.gpu: return "Show " + label + " utilization"
        case .wifiSignal: return "Show Wi-Fi signal strength"
        case .wifiNoise,.wifiSNR,.wifiRate: return "Show Wi-Fi " + label.lowercased()
        case .whisper: return "Read recent Whisper Notes transcripts"
        case .feed: return "Read this widget’s local value.json"
        case .session: return "Show and reset network session totals"
        default: return "Show " + label
        }
    }
}

extension Recipe.Action {
    var accessKey:String { "action." + rawValue }
    var disclosure:String {
        switch self {
        case .openApp: return "Open an app you choose on this Mac"
        case .copyNote: return "Copy a Whisper note to the clipboard"
        case .focus: return "Hide apps using your Focus list"
        case .mute: return "Mute or unmute the Mac"
        default: return "Open the " + label + " panel"
        }
    }
}

extension Recipe {
    static let runScript = "script.run", storeScript = "script.storage", themeScript = "script.backdrop"
    var requests:[(key:String,label:String)] {
        var choices:[(String,String)] = []
        if canvas?.scripted == true {
            choices.append((Self.runScript,"Run JavaScript in the drawing sandbox"))
            if canvas?.storage == true { choices.append((Self.storeScript,"Remember widget data on this Mac")) }
            if canvas?.backdrop == true { choices.append((Self.themeScript,"Draw behind the Active bar")) }
        }
        return choices + readings.map { reading in
            if canvas?.networkHistory == true && (reading == .download || reading == .upload) {
                return (reading.accessKey,"Show " + reading.label.lowercased() + " and its last 60 seconds")
            }
            let keys = canvas?.fields?.keys.sorted().joined(separator:", ")
            let label = reading == .feed && keys != nil ? "Read local value.json and named fields" : reading.disclosure
            return (reading.accessKey,label)
        } + actions.map { ($0.accessKey,$0.disclosure) }
    }
    var permissions:Set<String> { Set(requests.map(\.key)) }

    static func effectiveGrants(_ requested:Set<String>) -> Set<String> {
        var keys = requested
        if !keys.contains(runScript) { keys.subtract([storeScript,themeScript]) }
        if !keys.contains(Reading.whisper.accessKey) { keys.remove(Action.copyNote.accessKey) }
        return keys
    }
}

extension SavedWidget {
    // Before access review existed, saving enabled every original field. Never
    // infer permission for a new source or action from a missing grants record.
    var allowed:Set<String> {
        if design.canvas != nil { return Recipe.effectiveGrants(design.permissions.intersection(grants ?? [])) }
        let newReadings = design.readings.filter { $0.isMacMetric || $0 == .btConnected || $0 == .btPaired || $0 == .feed }
        let legacy = design.permissions.subtracting(newReadings.map(\.accessKey) + [Recipe.Action.openApp.accessKey])
        return design.permissions.intersection(grants ?? legacy)
    }
    // Cosmetic changes and removals can only narrow an existing approval.
    func retainedAccess(for draft:Recipe) -> Set<String>? {
        guard draft.canvas?.programIdentity == design.canvas?.programIdentity else { return nil }
        guard draft.permissions.isSubset(of:design.permissions) else { return nil }
        return allowed.intersection(draft.permissions)
    }
    var active:Recipe? {
        let keys = allowed
        var result = design
        result.readings.removeAll { !keys.contains($0.accessKey) }
        guard design.canvas?.scripted == true ? keys.contains(Recipe.runScript) : !result.readings.isEmpty else { return nil }
        result.actions.removeAll { !keys.contains($0.accessKey) || ($0 == .copyNote && !result.readings.contains(.whisper)) }
        return result
    }
}

@MainActor final class WidgetAccessReview:NSObject {
    let alert = NSAlert()
    let choices:[(String,NSButton)]

    init(_ design:Recipe,current:SavedWidget?) {
        alert.messageText = "Access for “\(design.title)”"
        alert.informativeText = "Choose what this widget can show and do. Buttons run only when pressed. Integrations and Mac permissions stay separate. Turn off all readings to pause."
        if design.canvas?.scripted == true {
            alert.informativeText = "This widget includes JavaScript. Run it only if you trust the design. Check Run JavaScript to enable it with the data you select. Leave it unchecked to save it paused."
            if design.canvas?.networkHistory == true {
                alert.informativeText += " Sightbar keeps the selected rates in memory while pinned or open."
            }
            if design.canvas?.storage == true { alert.informativeText += " Remembered data can include readings. Changing the program or access clears it." }
        }
        if let fields = design.canvas?.fields?.keys.sorted() {
            alert.informativeText += " Local fields include " + fields.joined(separator:", ") + "."
        }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7
        choices = design.requests.map { request in
            let button = NSButton(checkboxWithTitle:request.label,target:nil,action:nil)
            if request.key.hasPrefix("script.") && current?.design.canvas?.programIdentity != design.canvas?.programIdentity {
                button.state = .off
            } else if let current, current.design.permissions.contains(request.key) {
                button.state = current.allowed.contains(request.key) ? .on : .off
            } else { button.state = .on }
            stack.addArrangedSubview(button)
            return (request.key,button)
        }
        super.init()
        stack.frame.size = stack.fittingSize
        alert.accessoryView = stack
        alert.addButton(withTitle:"Save access")
        alert.addButton(withTitle:"Cancel")
        alert.window.level = .init(rawValue:NSWindow.Level.popUpMenu.rawValue+1)
        if let run = choices.first(where:{ $0.0 == Recipe.runScript })?.1 {
            run.target = self
            run.action = #selector(updateScriptAccess)
            updateScriptAccess()
        }
    }

    @objc private func updateScriptAccess() {
        let enabled = choices.first(where:{ $0.0 == Recipe.runScript })?.1.state == .on
        for (key,button) in choices where key == Recipe.storeScript || key == Recipe.themeScript {
            button.isEnabled = enabled
            if !enabled { button.state = .off }
        }
        alert.buttons.first?.title = enabled ? "Save access" : "Save paused"
    }

    var selected:Set<String> {
        Recipe.effectiveGrants(Set(choices.compactMap { key,button in button.state == .on ? key : nil }))
    }
}

extension StudioModel {
    func accessForSave(_ design:Recipe,current:SavedWidget?) -> Set<String>? {
        if let retained = current?.retainedAccess(for:design) { return retained }
        return review(design,current:current)
    }

    func review(_ design:Recipe,current:SavedWidget?) -> Set<String>? {
        let review = WidgetAccessReview(design,current:current)
        fileDialog = true
        defer { fileDialog = false }
        guard review.alert.runModal() == .alertFirstButtonReturn else { return nil }
        return review.selected
    }

    func pickApplication() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath:"/Applications",isDirectory:true)
        panel.prompt = "Choose app"
        panel.level = .init(rawValue:NSWindow.Level.popUpMenu.rawValue+1)
        fileDialog = true
        defer { fileDialog = false }
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url:url)?.bundleIdentifier,
              WidgetLink.application(id)?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath() else { return nil }
        return id
    }
}
