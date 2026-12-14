import SwiftUI
import IOKit.ps

struct StudioError: LocalizedError {
    let message:String
    init(_ message:String) { self.message = message }
    var errorDescription:String? { message }
}

// Portable designs carry no permissions. Only the drawing service handles script source.
struct Recipe: Codable,Equatable {
    enum Reading:String,Codable,CaseIterable {
        case battery, storage, uptime, clock, date, fans, volume, airpods, tokens, week, codex, reset, focus, working, attention, done, whisper
        case dataToday, download, upload, session, feed
        case cpu, gpu, wifiSignal, wifiNoise, wifiSNR, wifiRate, btConnected, btPaired
        var isNetwork:Bool { [.dataToday,.download,.upload,.session].contains(self) }
        var isTower:Bool { self == .working || self == .attention || self == .done }
        var label:String {
            switch self {
            case .cpu: return "CPU"
            case .gpu: return "GPU"
            case .wifiSignal: return "Wi-Fi signal"
            case .wifiNoise: return "Background noise"
            case .wifiSNR: return "Signal above noise"
            case .wifiRate: return "Link to router"
            case .btConnected: return "Connected"
            case .btPaired: return "Paired devices"
            case .feed: return "Local value"
            case .dataToday: return "Mac data today"
            case .download: return "Download"
            case .upload: return "Upload"
            case .session: return "Session data"
            case .whisper: return "Whisper Notes"
            case .battery: return "Mac battery"
            case .storage: return "Free storage"
            case .fans: return "Fan speed"
            case .airpods: return "AirPods"
            case .tokens: return "Tokens today"
            case .week: return "7-day tokens"
            case .codex: return "Codex left"
            case .reset: return "Codex reset"
            case .working: return "T3 working"
            case .attention: return "T3 needs you"
            case .done: return "T3 done"
            default: return rawValue.capitalized
            }
        }
        var symbol:String {
            switch self {
            case .cpu: return "cpu"
            case .gpu: return "memorychip"
            case .wifiSignal: return "wifi"
            case .wifiNoise: return "waveform"
            case .wifiSNR: return "chart.bar.fill"
            case .wifiRate: return "arrow.up.right"
            case .btConnected: return "dot.radiowaves.left.and.right"
            case .btPaired: return "keyboard"
            case .feed: return "tray.and.arrow.down.fill"
            case .dataToday: return "arrow.up.arrow.down"
            case .download: return "arrow.down.circle.fill"
            case .upload: return "arrow.up.circle.fill"
            case .session: return "stopwatch"
            case .whisper: return "waveform"
            case .battery: return "battery.75percent"
            case .storage: return "internaldrive.fill"
            case .uptime: return "stopwatch.fill"
            case .clock: return "clock.fill"
            case .date: return "calendar"
            case .fans: return "fanblades.fill"
            case .volume: return "speaker.wave.2.fill"
            case .airpods: return "airpodspro"
            case .tokens,.week: return "chart.bar.fill"
            case .codex: return "terminal.fill"
            case .reset: return "timer"
            case .working: return "waveform"
            case .attention: return "exclamationmark.bubble.fill"
            case .done: return "checkmark.circle.fill"
            case .focus: return "moon.fill"
            }
        }
    }
    enum Action:String,Codable,CaseIterable {
        case focus, mute, bluetooth, fans, volume, tokens, grok, tower, copyNote, openApp
        var label:String {
            switch self {
            case .openApp: return "Open app"
            case .copyNote: return "Copy note"
            case .focus: return "Focus"
            case .mute: return "Toggle mute"
            case .bluetooth: return "Bluetooth"
            case .fans: return "Fan controls"
            case .volume: return "Volume"
            case .tokens: return "Token Meter"
            case .tower: return "T3 Tower"
            case .grok: return "Grok Bot"
            }
        }
        var symbol:String {
            switch self {
            case .focus: return "moon.fill"
            case .openApp: return "arrow.up.forward.app"
            case .copyNote: return "doc.on.doc"
            case .mute: return "speaker.slash.fill"
            case .bluetooth: return "dot.radiowaves.left.and.right"
            case .fans: return "fanblades.fill"
            case .volume: return "speaker.wave.2.fill"
            case .tokens: return "chart.bar.fill"
            case .tower: return "antenna.radiowaves.left.and.right"
            case .grok: return "paperplane.fill"
            }
        }
        var panel:Widget? {
            switch self {
            case .bluetooth: return .app(Integration.bluetooth.rawValue)
            case .fans: return .fans
            case .volume: return .sound
            case .tokens: return .app(Integration.tokens.rawValue)
            case .tower: return .app(TowerActivity.bundleID)
            case .grok: return .app(Integration.grok.rawValue)
            case .focus,.mute,.copyNote,.openApp: return nil
            }
        }
    }
    enum Tint:String,Codable,CaseIterable {
        case lime, lavender, peach, sky, pink
        var color:Color {
            switch self {
            case .lime: return .lime
            case .lavender: return .violet
            case .peach: return Color(0xFFB685)
            case .sky: return Color(0x8DE2FF)
            case .pink: return Color(0xFFA2D5)
            }
        }
    }
    var title:String
    var tint:Tint
    var readings:[Reading]
    var actions:[Action]
    var warnBelow:Int
    var symbol:String? = nil
    var canvas:WidgetCanvas? = nil

    static let symbols = ["star.fill","heart.fill","bolt.fill","moon.fill","flame.fill","bell.fill",
                          "envelope.fill","bubble.left.fill","tray.fill","music.note","headphones","gamecontroller.fill",
                          "checkmark.circle.fill","calendar","timer","chart.bar.fill","dollarsign.circle.fill",
                          "cloud.fill","globe","terminal.fill","hammer.fill","shippingbox.fill","house.fill","pawprint.fill"]
    var icon:String { symbol ?? readings.first?.symbol ?? "sparkles" }

    static let blank = Recipe(title:"",tint:.lime,readings:[],actions:[],warnBelow:0)
    var isNotes:Bool { readings == [.whisper] && actions == [.copyNote] }
    static let whisper = Recipe(title:"Whisper Notes",tint:.lavender,readings:[.whisper],actions:[.copyNote],warnBelow:0)
    static let network = Recipe(title:"Network",tint:.lime,readings:[.dataToday,.download,.upload,.session],actions:[],warnBelow:0)
    static let bluetooth = Recipe(title:"Bluetooth",tint:.sky,readings:[.btConnected,.btPaired],actions:[.bluetooth],warnBelow:0)
    static let processors = Recipe(title:"CPU & GPU",tint:.lavender,readings:[.cpu,.gpu],actions:[],warnBelow:0)
    static let wifi = Recipe(title:"Wi-Fi",tint:.peach,readings:[.wifiSignal,.wifiNoise,.wifiSNR,.wifiRate],actions:[],warnBelow:0)
    static let macTemplates:[Recipe] = [.network,.bluetooth,.processors,.wifi]
    var pairedLoad:Bool { canvas == nil && readings == [.cpu,.gpu] }
    var usesBluetooth:Bool { readings.contains(where:\.isBluetooth) }
    // Existing Network starters keep their daily total as the first panel row.
    var pairedRates:Bool {
        canvas == nil && readings.first == .dataToday && readings.allSatisfy(\.isNetwork) &&
        readings.contains(.download) && readings.contains(.upload)
    }
    var supportsWarnings:Bool { readings.contains { $0 == .battery || $0 == .airpods || $0 == .codex } }
    var usesNetwork:Bool { readings.contains(where: { $0.isNetwork }) }
    // Keep the menu useful without extra apps, accounts or accessories.
    static let dateAndTime = Recipe(title:"Date & time",tint:.lavender,readings:[.clock,.date],actions:[],warnBelow:0)
    static let moreTemplates:[Recipe] = [
        dateAndTime,
        .init(title:"Free space & uptime",tint:.peach,readings:[.storage,.uptime],actions:[],warnBelow:0),
        .init(title:"Volume & mute",tint:.sky,readings:[.volume],actions:[.volume,.mute],warnBelow:0),
        .init(title:"Data usage",tint:.lime,readings:[.dataToday,.session],actions:[],warnBelow:0)
    ]
    static let starters = moreTemplates + macTemplates

    // Use the existing tint field so saved and exported designs keep their format.
    func colors(for selection:Tint) -> (first:Color,second:Color,label:String) {
        let partner:Tint
        switch selection {
        case .lime,.pink: partner = .lavender
        case .lavender,.sky: partner = .lime
        case .peach: partner = .sky
        }
        let (first,second) = pairedLoad ? (partner,selection) : (selection,partner)
        return (first.color,second.color,first.rawValue.capitalized + " and " + second.rawValue)
    }
    var firstTint:Color { colors(for:tint).first }
    var secondTint:Color { colors(for:tint).second }

    private var validFields:Bool {
        title == title.trimmingCharacters(in:.whitespacesAndNewlines) && (1...32).contains(title.count)
        && !title.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        && (symbol.map(Self.symbols.contains) ?? true)
        && ((canvas?.scripted == true ? 0 : 1)...4).contains(readings.count) && Set(readings).count == readings.count
        && (!actions.contains(.copyNote) || readings.contains(.whisper))
        && actions.count <= 3 && Set(actions).count == actions.count && (0...100).contains(warnBelow)
    }
    var valid:Bool {
        guard validFields else { return false }
        guard let canvas else { return true }
        return (try? canvas.validate(readings:readings)) != nil && json.count <= canvas.byteLimit
    }
    var json:Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        if let data = try? encoder.encode(self), data.count <= (canvas?.byteLimit ?? 8192) { return data }
        encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data()
    }
    static func parse(_ data:Data) throws -> Self {
        guard data.count <= WidgetCanvas.maxBytes, let obj = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else {
            throw StudioError("Use one JSON object up to 64 KiB for scripts, 32 KiB for layers or 8 KiB for standard widgets.")
        }
        if let raw = obj["canvas"] { try WidgetCanvas.checkEnvelope(raw) }
        else if data.count > 8192 { throw StudioError("Standard widgets must fit in 8 KB.") }
        let required:Set<String> = ["title","tint","readings","actions","warnBelow"]
        guard Set(obj.keys).subtracting(["symbol","canvas"]) == required else {
            throw StudioError("Use title, tint, readings, actions, warnBelow and optionally symbol or canvas. No other fields are allowed.")
        }
        if let icon = obj["symbol"], !symbols.contains(icon as? String ?? "") {
            throw StudioError("Unsupported symbol. Choose one from the icon menu or omit symbol.")
        }
        if let readings = obj["readings"] as? [String], readings.contains(where:{ Reading(rawValue:$0) == nil }) {
            throw StudioError("Unknown reading. Use a supported ID or feed for data from your own local source.")
        }
        if let actions = obj["actions"] as? [String], actions.contains(where:{ Action(rawValue:$0) == nil }) {
            throw StudioError("Unknown button. Use a supported ID or openApp for a locally chosen app.")
        }
        let recipe:Recipe
        do { recipe = try JSONDecoder().decode(Self.self,from:data) }
        catch let error as DecodingError {
            guard obj["canvas"] != nil else { throw StudioError("Invalid fields. Check title, tint, readings, actions and warnBelow.") }
            let path:String
            switch error {
            case .keyNotFound(let k,let c):path = (c.codingPath + [k]).map(\.stringValue).joined(separator:".")
            case .typeMismatch(_,let c),.valueNotFound(_,let c),.dataCorrupted(let c):path = c.codingPath.map(\.stringValue).joined(separator:".")
            @unknown default:path = "canvas"
            }
            throw StudioError("Check \(path). Use the types and required fields in the widget guide.")
        }
        if let canvas = recipe.canvas {
            try canvas.validate(readings:recipe.readings)
            guard data.count <= canvas.byteLimit,recipe.json.count <= canvas.byteLimit else { throw StudioError("Canvas exceeds its \(canvas.byteLimit/1024) KiB limit.") }
        }
        guard recipe.validFields else {
            throw StudioError("Invalid widget. Check the name, icon, tint, 1–4 readings, 0–3 buttons and 0–100 warning. Use Copy prompt for the supported IDs.")
        }
        return recipe
    }
    // Chat clients may copy a code block or the whole message. Accept one
    // unambiguous block and always pass its contents through the import validator.
    static func generated(_ text:String) throws -> Self {
        guard text.utf8.count <= WidgetCanvas.maxBytes + 8192 else { throw StudioError("Copy only the widget code. Canvas designs must fit in 32 KiB for layers or 64 KiB for scripts.") }
        var body = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if !body.hasPrefix("{") {
            let parts = body.components(separatedBy:"```")
            guard parts.count == 3, !parts[0].contains("{"), !parts[2].contains("{"),
                  let line = parts[1].firstIndex(where:\.isNewline),
                  ["","json"].contains(parts[1][..<line].trimmingCharacters(in:.whitespaces).lowercased()) else {
                throw StudioError("Paste just one widget code block from your assistant’s reply.")
            }
            body = parts[1][line...].trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let recipe = try parse(Data(body.utf8))
        if recipe.canvas == nil && text.utf8.count > 16384 {
            throw StudioError("Copy only the standard widget code. Keep it under 8 KB.")
        }
        return recipe
    }
    static var format:String {
        """
        Use these five required fields:
        title (1 to 32 characters, no surrounding whitespace or control characters), tint (one of \(Tint.allCases.map(\.rawValue))),
        readings (an array of 1 to 4 distinct IDs), actions (an array of 0 to 3 distinct IDs),
        warnBelow (integer 0 to 100 for a red warning on percentages, only for battery, airpods and codex. Use 0 to disable and for all other readings, including storage in bytes).
        Optional field symbol is a badge icon, omit for automatic. Choose only from \(symbols).
        The focus reading shows whether Sightbar has hidden other apps. The focus action hides
        apps outside the user’s keep list. It cannot silence notifications or change macOS Focus.
        Volume and mute control the Mac’s audio output. They cannot mute a microphone or change a call.
        bluetooth, fans, volume, tokens, grok and tower buttons open the matching Sightbar panels.
        openApp launches one app chosen on the Mac after saving. feed displays a separate local source’s value.
        Supported reading IDs (reference only): \(Reading.allCases.map { $0.rawValue + "=" + $0.label }.joined(separator:", ")).
        Supported button IDs (reference only): \(Action.allCases.map { $0.rawValue + "=" + $0.label }.joined(separator:", ")).
        Mac network readings: dataToday counts bytes sent and received today while monitoring, session counts
        both since the last start or reset, download and upload are current speeds in Mbps or Kbps.
        The Network combination ["dataToday","download","upload","session"] shows both transfer rates in the badge.
        cpu and gpu are percent busy, not battery percentages. ["cpu","gpu"] shows both in the badge.
        gpu needs driver support. wifiSignal rates the signal from Excellent to Weak and includes dBm in the panel.
        wifiNoise shows background noise in dBm, wifiSNR is the gap above that noise in dB,
        and wifiRate is the Wi-Fi transmit link rate in Mbps, not internet throughput. These need a Wi-Fi link.
        btConnected and btPaired count Bluetooth devices of any type. The bluetooth button opens device controls.
        Bluetooth readings and controls need the Bluetooth integration. Do not assume a particular accessory.
        For Whisper Notes, whisper previews the latest transcription
        and copyNote copies its entire text. Always include whisper with copyNote. With just whisper and copyNote the panel offers up to five recent notes.
        Use this JSON shape with your own combination. \(String(decoding:Recipe.dateAndTime.json,as:UTF8.self))
        You may also include canvas as defined below. Buttons require user interaction. No extra fields, file paths, URLs or permission grants. JavaScript is only supported in canvas version 2.
        """
    }
}

struct SavedWidget:Identifiable,Codable,Equatable {
    let id:UUID
    var design:Recipe
    var grants:Set<String>? = nil
    var appID:String? = nil
}

struct ReadingValue {
    let text:String
    var percent:Int?
    var amount:Double?
    init(_ text:String,_ percent:Int? = nil,amount:Double? = nil) {
        self.text = text
        self.percent = percent
        self.amount = amount
    }
    var atom:CanvasAtom {
        let n = amount ?? (wifiNumber ?? percent).map(Double.init)
        return CanvasAtom(text:text,number:n.flatMap { $0.isFinite && abs($0) <= 1e15 ? $0 : nil })
    }
    var strength:WiFiStrength?
    var wifiNumber:Int?
    init(wifi link:WiFiLink?,reading:Recipe.Reading) {
        text = link?.text(reading) ?? "—"
        strength = reading == .wifiSignal ? link?.strength : nil
        wifiNumber = link?.number(reading)
    }
    var badgeText:String { strength?.rawValue ?? text }
    var detailText:String { strength.map { $0.rawValue + " · " + text } ?? text }
    func color(_ recipe:Recipe) -> Color {
        if let strength { return strength.color }
        if let percent, percent < recipe.warnBelow { return Color(0xFF8085) }
        return recipe.tint.color
    }
}

@MainActor struct Readings {
    let meters: Instruments
    let library:WidgetLibrary
    func value(_ kind:Recipe.Reading,now:Date,id:UUID? = nil,preview:Bool = false) -> ReadingValue {
        if preview { return kind.sample }
        let tokens = library.tokens
        switch kind {
        case .wifiSignal,.wifiNoise,.wifiSNR,.wifiRate:
            return ReadingValue(wifi:library.metrics.wifi,reading:kind)
        case .cpu,.gpu:
            let text = library.metrics.text(kind)
            return ReadingValue(text,amount:Double(text.dropLast()))
        case .btConnected,.btPaired:
            let bt = library.bluetooth
            guard bt.gate.enabled else { return ReadingValue("Disabled") }
            guard let report = bt.report else { return ReadingValue("—") }
            if !report.powered { return ReadingValue("Off") }
            let count = kind == .btConnected ? report.connectedCount : report.devices.count
            return ReadingValue(String(count),amount:Double(count))
        case .feed:
            let text = id.flatMap { library.feeds[$0]?.value } ?? "Waiting"
            return ReadingValue(text,amount:Double(text))
        case .dataToday,.download,.upload,.session:
            let meter = library.network
            guard meter.available else { return ReadingValue("—") }
            if kind == .dataToday { return ReadingValue(Traffic.formatTotal(meter.day.bytes.total),amount:Double(meter.day.bytes.total)) }
            if kind == .session { return ReadingValue(Traffic.formatTotal(meter.session.total),amount:Double(meter.session.total)) }
            guard let speed = meter.speed else { return ReadingValue("—") }
            let bytes = kind == .download ? speed.down : speed.up
            return ReadingValue(Traffic.formatRate(bytes),amount:Double(bytes)*8/1_000_000)
        case .whisper: return ReadingValue("Notes")
        case .clock: return ReadingValue(now.formatted(date:.omitted,time:.shortened))
        case .date: return ReadingValue(now.formatted(.dateTime.month(.abbreviated).day()))
        case .battery:
            if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
               let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
                for source in sources {
                    if let desc = IOPSGetPowerSourceDescription(info,source)?.takeUnretainedValue() as? [String:Any],
                       desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                       let v = desc[kIOPSCurrentCapacityKey] as? Int, let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0 {
                        let percent = 100*v/max
                        return ReadingValue("\(percent)%",percent)
                    }
                }
            }
        case .uptime:
            let minutes = Int(ProcessInfo.processInfo.systemUptime/60)
            return ReadingValue("\(minutes/60)h \(minutes%60)m",amount:Double(minutes))
        case .storage:
            if let capacity = try? URL(fileURLWithPath:"/").resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity {
                return ReadingValue(ByteCountFormatter.string(fromByteCount:Int64(capacity),countStyle:.file),amount:Double(capacity))
            }
        case .fans: return ReadingValue(meters.reading+" RPM",amount:Double(meters.reading))
        case .volume: return ReadingValue(meters.sound.muted == true ? "Muted" : meters.percent,amount:meters.sound.level.map { Double($0)*100 })
        case .airpods:
            guard library.bluetooth.gate.enabled else { return ReadingValue("Off") }
            let bt = library.bluetooth
            if bt.report?.powered == false { return ReadingValue("BT off") }
            if let device = bt.report?.preferred,device.airPods {
                if !device.connected { return ReadingValue("Offline") }
                if let battery = device.battery { return ReadingValue("\(battery)%",battery) }
                return ReadingValue("Connected")
            }
        case .tokens,.week:
            guard tokens.gate.enabled else { return ReadingValue("Off") }
            if let totals = tokens.totals {
                let count = kind == .tokens ? totals.today.total : totals.week.total
                return ReadingValue(TokenTotals.compact(count) + (tokens.stale ? " •" : " TOK"),amount:Double(count))
            }
        case .working,.attention,.done:
            guard library.tower.gate.enabled else { return ReadingValue("Off") }
            guard let live = library.tower.live else { break }
            let lane:TowerLane = kind == .working ? .working : kind == .attention ? .attention : .done
            return ReadingValue(String(live.count(lane)),amount:Double(live.count(lane)))
        case .focus: return ReadingValue(library.focus.active ? "Focused" : "Off",amount:library.focus.active ? 1 : 0)
        case .codex,.reset:
            guard tokens.gate.enabled else { return ReadingValue("Off") }
            guard let limit = tokens.totals?.limits.filter({ $0.provider == "openai" && $0.end > now.timeIntervalSince1970*1000 })
                .min(by:{ $0.end < $1.end }) else { break }
            let left = 100 - Int(min(100,max(0,limit.pct)).rounded())
            let mins = Int(ceil((limit.end/1000-now.timeIntervalSince1970)/60))
            let time = mins > 1440 ? "\(mins/1440)d \(mins/60%24)h" : "\(mins/60)h \(mins%60)m"
            return kind == .codex ? ReadingValue("\(left)%" + (tokens.stale ? " •" : ""),left) : ReadingValue(time,amount:Double(mins))
        }
        return ReadingValue("—")
    }
}

struct RecipeContent: View {
    let design:Recipe
    let badge:Bool
    @ObservedObject var meters: Instruments
    @ObservedObject var library:WidgetLibrary
    let id:UUID?
    @ObservedObject private var focus:FocusWidget
    @ObservedObject private var bluetooth:BluetoothWidget
    @ObservedObject private var tokens:TokenWidget
    @ObservedObject private var tower:TowerWidget
    @ObservedObject private var notes:WhisperNotes
    @ObservedObject private var network:NetworkMeter
    @ObservedObject private var metrics:MacMetrics
    let preview:Bool
    let sampleSession:CanvasSession?
    let explanation:Binding<Recipe.Reading?>?
    let open: ((Widget) -> Void)?
    let close: () -> Void
    init(_ design:Recipe,id:UUID? = nil,badge:Bool = false,meters:Instruments,library:WidgetLibrary,preview:Bool = false,sampleSession:CanvasSession? = nil,explanation:Binding<Recipe.Reading?>? = nil,open:((Widget)->Void)? = nil,close:@escaping () -> Void = {}) {
        self.id = id
        self.design = design
        self.badge = badge
        self.meters = meters
        self.library = library
        focus = library.focus
        bluetooth = library.bluetooth
        tokens = library.tokens
        tower = library.tower
        notes = library.notes
        network = library.network
        metrics = library.metrics
        self.preview = preview
        self.sampleSession = sampleSession
        self.explanation = explanation
        self.open = open
        self.close = close
    }
    var body:some View {
        TimelineView(.periodic(from:.now,by:20)) { context in
            let reader = Readings(meters:meters,library:library)
            if badge,let program = design.canvas {
                surface(program,reader,context.date)
            } else if badge && design.pairedLoad {
                LoadBadge(cpu:reader.value(.cpu,now:context.date,preview:preview).text,
                          gpu:reader.value(.gpu,now:context.date,preview:preview).text,design:design)
            } else if badge && design.pairedRates {
                NetworkRatesBadge(
                    down:reader.value(.download,now:context.date,id:id,preview:preview).text,
                    up:reader.value(.upload,now:context.date,id:id,preview:preview).text,design:design)
            } else if badge,let first = design.readings.first {
                let value = reader.value(first,now:context.date,id:id,preview:preview)
                HStack(spacing:6) {
                    if !preview && design.isNotes && notes.busy && library.showing == nil {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName:design.icon).foregroundStyle(value.color(design))
                    }
                    Text(first == .btConnected && Int(value.text) != nil ? value.text + (value.text == "1" ? " device" : " devices") : value.badgeText)
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
                        .foregroundStyle(value.strength?.color ?? Color.cream)
                }.font(.system(size:13,weight:.bold,design:.rounded)).padding(.horizontal,5)
            } else {
                VStack(spacing:7) {
                    if let program = design.canvas {
                        surface(program,reader,context.date)
                    } else {
                        standardRows(reader,context.date)
                    }
                    if let metric = explanation?.wrappedValue,design.readings.contains(metric) {
                        let value = reader.value(metric,now:context.date,id:id,preview:preview)
                        if let text = metric.explanation(value:value.text) {
                            ReadingExplanation(metric:metric,value:value,text:text)
                        }
                    }
                    actions
                }
            }
        }.onChange(of:design.readings,initial:true) {
            guard !preview else { return }
            if design.readings.contains(where: { $0.isTower }) { tower.refresh() }
            if design.usesBluetooth { bluetooth.refresh() }
            if design.readings.contains(where:{ [.tokens,.week,.codex,.reset].contains($0) }) { tokens.refresh() }
        }
    }

    @ViewBuilder private func surface(_ program:WidgetCanvas,_ reader:Readings,_ date:Date) -> some View {
        if let session = preview ? sampleSession : id.map(library.canvasSession) {
            let values = Dictionary(uniqueKeysWithValues:design.readings.map {
                ($0,reader.value($0,now:date,id:id,preview:preview))
            })
            let feed = !preview && values[.feed] != nil ? id.flatMap { library.feeds[$0] } : nil
            if program.scripted {
                ScriptSurface(program:program,tint:design.tint,badge:badge,preview:preview,
                              visible:!session.still && (preview || !badge || library.barVisible),
                              allowBackdrop:id.flatMap(library.record)?.allowed.contains(Recipe.themeScript) == true,
                              networkHistory:program.networkHistory == true && !preview ? network.history(for:design.readings) : [],
                              inputs:program.inputs(values,feed:feed,preview:preview),player:session.player)
                    .id(ObjectIdentifier(session.player))
            } else {
                CanvasSurface(program:program,tint:design.tint.color,badge:badge,preview:preview,
                              visible:preview || !badge || library.barVisible,readings:values,
                              feed:feed,session:session,explanation:explanation)
            }
        }
    }

    private func standardRows(_ reader:Readings,_ now:Date) -> some View {
        ForEach(design.readings,id:\.self) { metric in
            if design.pairedLoad {
                LoadHistory(metric:metric,text:reader.value(metric,now:now,preview:preview).text,
                            values:preview ? metric.sampleHistory : metrics.history.map { metric == .cpu ? $0.cpu : $0.gpu },
                            tint:metric == .cpu ? design.firstTint : design.secondTint,explanation:explanation)
            } else if metric == .whisper {
                WhisperPreview(notes:notes,lines:open == nil ? (design.readings.count == 4 ? 1 : 2) : 5,tint:design.tint.color,
                               preview:open == nil,settings:{ open?(.integrations) })
            } else {
                let value = reader.value(metric,now:now,id:id,preview:preview)
                HStack {
                    Label(metric.label,systemImage:metric.symbol).foregroundStyle(Color.dim)
                    Spacer()
                    Text(verbatim:value.detailText).lineLimit(1).minimumScaleFactor(0.82).monospacedDigit().fontWeight(.bold).foregroundStyle(value.color(design))
                    if let explanation,let text = metric.tooltip(for:value) {
                        ReadingInfoButton(metric:metric,selection:explanation,text:text)
                    }
                }.padding(.horizontal,10).frame(height:open == nil && design.readings.count == 4 ? 25 : 31)
                 .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:9))
            }
        }
    }

    @ViewBuilder private var actions:some View {
        if !design.actions.isEmpty {
            HStack(spacing:5) {
                ForEach(design.actions,id:\.self) { action in
                    Button {
                        guard let open, let id, library.design(id)?.actions.contains(action) == true else { return }
                        if let target = action.panel { open(target) }
                        else if action == .focus { if !focus.apply() { open(.app(focus.id)) } }
                        else if action == .copyNote { notes.copy(onSuccess:close) }
                        else if action == .mute { meters.mute() }
                        else if action == .openApp, let app = library.binding(id) {
                            WidgetLink.open(app) { success in if success { close() } }
                        }
                    } label: {
                        HStack(spacing:4) {
                            Image(systemName:action.symbol)
                            Text(buttonTitle(action)).lineLimit(1).minimumScaleFactor(0.75)
                        }.font(.system(size:11,weight:.semibold)).foregroundStyle(design.tint.color)
                            .padding(.horizontal,5)
                            .frame(maxWidth:.infinity).frame(height:30)
                            .background(design.tint.color.opacity(0.12),in:Capsule()).contentShape(Capsule())
                    }.disabled(open == nil || (action == .openApp && id.flatMap(library.binding) == nil) || (action == .copyNote && notes.text == nil) || (action == .mute && !meters.sound.canMute) || (action == .focus && focus.busy))
                }
            }.padding(.top,3)
        }
    }
    private func buttonTitle(_ action:Recipe.Action) -> String {
        if action == .bluetooth && design.usesBluetooth { return "Manage devices" }
        if preview { return action == .mute ? "Mute" : action.label }
        if action == .focus { return focus.actionTitle }
        if action == .mute { return meters.sound.muted == true ? "Unmute" : "Mute" }
        return action.label
    }
}
