import SwiftUI
import IOKit.ps

struct StudioError: LocalizedError {
    let message:String
    init(_ message:String) { self.message = message }
    var errorDescription:String? { message }
}

// This is the complete portable format. No URLs, commands, file paths,
// executable code or user data can enter an installed widget through it.
struct Recipe: Codable,Equatable {
    enum Reading:String,Codable,CaseIterable {
        case battery, storage, uptime, clock, date, fans, volume, airpods, tokens, week, codex, reset, focus, working, attention, done, whisper
        case dataToday, download, upload, session
        var isNetwork:Bool { [.dataToday,.download,.upload,.session].contains(self) }
        var isTower:Bool { self == .working || self == .attention || self == .done }
        var label:String {
            switch self {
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
        case focus, mute, bluetooth, fans, volume, tokens, grok, tower, copyNote
        var label:String {
            switch self {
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
            case .copyNote: return "doc.on.doc"
            case .mute: return "speaker.slash.fill"
            case .bluetooth: return "headphones"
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
            case .focus,.mute,.copyNote: return nil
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

    static let blank = Recipe(title:"",tint:.lime,readings:[],actions:[],warnBelow:0)
    var isNotes:Bool { readings == [.whisper] && actions == [.copyNote] }
    static let whisper = Recipe(title:"Whisper Notes",tint:.lavender,readings:[.whisper],actions:[.copyNote],warnBelow:0)
    static let network = Recipe(title:"Network",tint:.lime,readings:[.dataToday,.download,.upload,.session],actions:[],warnBelow:0)
    // Existing Network starters keep their daily total as the first panel row.
    var pairedRates:Bool {
        readings.first == .dataToday && readings.allSatisfy(\.isNetwork) &&
        readings.contains(.download) && readings.contains(.upload)
    }
    var usesNetwork:Bool { readings.contains(where: { $0.isNetwork }) }
    static let starters:[Recipe] = [
        .init(title:"AirPods & Volume",tint:.lime,readings:[.airpods,.volume],actions:[.bluetooth,.mute],warnBelow:20),
        .init(title:"Deep work",tint:.lavender,readings:[.focus,.clock,.tokens],actions:[.focus,.mute,.grok],warnBelow:0),
        .init(title:"Budget",tint:.lime,readings:[.codex,.reset,.tokens,.week],actions:[.tokens],warnBelow:15),
        .init(title:"Vitals",tint:.peach,readings:[.fans,.battery,.storage,.uptime],actions:[.fans,.volume],warnBelow:15),
        whisper, network
    ]
    var valid:Bool {
        title == title.trimmingCharacters(in:.whitespacesAndNewlines) && (1...32).contains(title.count)
        && !title.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        && (1...4).contains(readings.count) && Set(readings).count == readings.count
        && (!actions.contains(.copyNote) || readings.contains(.whisper))
        && actions.count <= 3 && Set(actions).count == actions.count && (0...100).contains(warnBelow)
    }
    var json:Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }
    static func parse(_ data:Data) throws -> Self {
        guard data.count <= 8192, let obj = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(obj.keys) == ["title","tint","readings","actions","warnBelow"],
              let recipe = try? JSONDecoder().decode(Self.self,from:data),recipe.valid else {
            throw StudioError("That design doesn’t fit this version. Try up to four readings and three controls.")
        }
        return recipe
    }
    static func generated(_ text:String) throws -> Self {
        var cleaned = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if cleaned.hasPrefix("```"),cleaned.hasSuffix("```") {
            cleaned = cleaned.components(separatedBy:"\n").dropFirst().dropLast().joined(separator:"\n")
        }
        if cleaned.trimmingCharacters(in:.whitespacesAndNewlines) == "null" {
            throw StudioError("Studio can only use the sources in Readings and Buttons. This request needs a new integration. No changes made.")
        }
        return try parse(Data(cleaned.utf8))
    }
    static var instruction:String {
        """
        Design a Sightbar macOS widget. Return ONLY a JSON object with exactly five fields:
        title (1 to 32 characters), tint (one of \(Tint.allCases.map(\.rawValue))),
        readings (1 to 4 distinct ids, first is the menu badge), actions (0 to 3 distinct ids),
        warnBelow (integer 0 to 100 for red warning below percentage, 0 disables).
        Available readings: \(Reading.allCases.map { $0.rawValue + "=" + $0.label }.joined(separator:", ")).
        Available actions: \(Action.allCases.map { $0.rawValue + "=" + $0.label }.joined(separator:", ")).
        Mac network readings: dataToday counts bytes sent and received today while monitoring, session counts
        both since the last start or reset, download and upload are current speeds in Mbps or Kbps.
        The Network starter [dataToday,download,upload,session] shows both transfer rates in the badge.
        For Whisper Notes (also "Whipsr Notes" or "WhisperNotes"), whisper previews the latest transcription
        and copyNote copies its entire text. Always include whisper with copyNote. With just whisper and copyNote the panel offers up to five recent notes.
        Example for previewing and copying the latest Whisper Notes note: \(String(decoding:Recipe.whisper.json,as:UTF8.self))
        All actions require a click. No code, markdown, outside sources or invented controls.
        Start fresh when asked for a new widget. For revisions keep unchanged fields.
        If the primary request cannot be met with these capabilities return only null.
        """
    }
    static func prompt(_ request:String,previous:Recipe?) -> String {
        let context = previous.map { "Revise this design: " + String(decoding:$0.json,as:UTF8.self) } ?? "Create a new widget."
        return context + "\nRequest: " + request
    }
}

struct SavedWidget:Identifiable,Codable,Equatable {
    let id:UUID
    var design:Recipe
}

struct ReadingValue {
    let text:String
    var percent:Int?
    init(_ text:String,_ percent:Int? = nil) { self.text = text; self.percent = percent }
    func color(_ recipe:Recipe) -> Color {
        if let percent, percent < recipe.warnBelow { return Color(0xFF8085) }
        return recipe.tint.color
    }
}

@MainActor struct Readings {
    let meters: Instruments
    let library:WidgetLibrary
    func value(_ kind:Recipe.Reading,now:Date,sampleNetwork:Bool = false) -> ReadingValue {
        let tokens = library.tokens
        switch kind {
        case .dataToday,.download,.upload,.session:
            let meter = library.network
            guard sampleNetwork || meter.available else { return ReadingValue("—") }
            if kind == .dataToday { return ReadingValue(Traffic.formatTotal(sampleNetwork ? 2_410_000_000 : meter.day.bytes.total)) }
            if kind == .session { return ReadingValue(Traffic.formatTotal(sampleNetwork ? 615_000_000 : meter.session.total)) }
            guard let speed = sampleNetwork ? Traffic(down:1_240_000,up:218_000) : meter.speed else { return ReadingValue("—") }
            return ReadingValue(Traffic.formatRate(kind == .download ? speed.down : speed.up))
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
            return ReadingValue("\(minutes/60)h \(minutes%60)m")
        case .storage:
            if let capacity = try? URL(fileURLWithPath:"/").resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity {
                return ReadingValue(ByteCountFormatter.string(fromByteCount:Int64(capacity),countStyle:.file))
            }
        case .fans: return ReadingValue(meters.reading+" RPM")
        case .volume: return ReadingValue(meters.sound.muted == true ? "Muted" : meters.percent)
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
                return ReadingValue(TokenTotals.compact(count) + (tokens.stale ? " •" : " TOK"))
            }
        case .working,.attention,.done:
            guard library.tower.gate.enabled else { return ReadingValue("Off") }
            guard let live = library.tower.live else { break }
            let lane:TowerLane = kind == .working ? .working : kind == .attention ? .attention : .done
            return ReadingValue(String(live.count(lane)))
        case .focus: return ReadingValue(library.focus.active ? "Focused" : "Off")
        case .codex,.reset:
            guard tokens.gate.enabled else { return ReadingValue("Off") }
            guard let limit = tokens.totals?.limits.filter({ $0.provider == "openai" && $0.end > now.timeIntervalSince1970*1000 })
                .min(by:{ $0.end < $1.end }) else { break }
            let left = 100 - Int(min(100,max(0,limit.pct)).rounded())
            let mins = Int(ceil((limit.end/1000-now.timeIntervalSince1970)/60))
            let time = mins > 1440 ? "\(mins/1440)d \(mins/60%24)h" : "\(mins/60)h \(mins%60)m"
            return kind == .codex ? ReadingValue("\(left)%" + (tokens.stale ? " •" : ""),left) : ReadingValue(time)
        }
        return ReadingValue("—")
    }
}

struct RecipeContent: View {
    let design:Recipe
    let badge:Bool
    @ObservedObject var meters: Instruments
    let library:WidgetLibrary
    @ObservedObject private var focus:FocusWidget
    @ObservedObject private var bluetooth:BluetoothWidget
    @ObservedObject private var tokens:TokenWidget
    @ObservedObject private var tower:TowerWidget
    @ObservedObject private var notes:WhisperNotes
    @ObservedObject private var network:NetworkMeter
    let preview:Bool
    let open: ((Widget) -> Void)?
    let close: () -> Void
    init(_ design:Recipe,badge:Bool = false,meters:Instruments,library:WidgetLibrary,preview:Bool = false,open:((Widget)->Void)? = nil,close:@escaping () -> Void = {}) {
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
        self.preview = preview
        self.open = open
        self.close = close
    }
    var body:some View {
        TimelineView(.periodic(from:.now,by:20)) { context in
            let reader = Readings(meters:meters,library:library)
            if badge && design.pairedRates {
                NetworkRatesBadge(
                    down:reader.value(.download,now:context.date,sampleNetwork:preview).text,
                    up:reader.value(.upload,now:context.date,sampleNetwork:preview).text)
            } else if badge,let first = design.readings.first {
                let value = reader.value(first,now:context.date,sampleNetwork:preview)
                HStack(spacing:6) {
                    if design.isNotes && notes.busy && library.showing == nil && !preview {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName:first.symbol).foregroundStyle(value.color(design))
                    }
                    Text(value.text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
                }.font(.system(size:13,weight:.bold,design:.rounded)).padding(.horizontal,5)
            } else {
                VStack(spacing:7) {
                    ForEach(design.readings,id:\.self) { metric in
                        if metric == .whisper {
                            WhisperPreview(notes:notes,lines:open == nil ? (design.readings.count == 4 ? 1 : 2) : 5,tint:design.tint.color,
                                           preview:open == nil,settings:{ open?(.integrations) })
                        } else {
                            let value = reader.value(metric,now:context.date,sampleNetwork:preview)
                            HStack {
                                Label(metric.label,systemImage:metric.symbol).foregroundStyle(Color.dim)
                                Spacer()
                                Text(value.text).monospacedDigit().fontWeight(.bold).foregroundStyle(value.color(design))
                            }.padding(.horizontal,10).frame(height:open == nil && design.readings.count == 4 ? 25 : 31)
                             .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:9))
                        }
                    }
                    if !design.actions.isEmpty {
                        HStack(spacing:5) {
                            ForEach(design.actions,id:\.self) { action in
                                Button {
                                    guard let open else { return }
                                    if let target = action.panel { open(target) }
                                    else if action == .focus { if !focus.apply() { open(.app(focus.id)) } }
                                    else if action == .copyNote { notes.copy(onSuccess:close) }
                                    else if action == .mute { meters.mute() }
                                } label: {
                                    HStack(spacing:4) {
                                        Image(systemName:action.symbol)
                                        Text(buttonTitle(action)).lineLimit(1).minimumScaleFactor(0.75)
                                    }.font(.system(size:11,weight:.semibold)).foregroundStyle(design.tint.color)
                                        .frame(maxWidth:.infinity).frame(height:30)
                                        .background(design.tint.color.opacity(0.12),in:Capsule()).contentShape(Capsule())
                                }.disabled(open == nil || (action == .copyNote && notes.text == nil) || (action == .mute && !meters.sound.canMute) || (action == .focus && focus.busy))
                            }
                        }.padding(.top,3)
                    }
                }
            }
        }.onChange(of:design.readings,initial:true) {
            if design.readings.contains(where: { $0.isTower }) { tower.refresh() }
            if design.readings.contains(.airpods) { bluetooth.refresh() }
            if design.readings.contains(where:{ [.tokens,.week,.codex,.reset].contains($0) }) { tokens.refresh() }
        }
    }
    private func buttonTitle(_ action:Recipe.Action) -> String {
        if action == .focus { return focus.actionTitle }
        if action == .mute { return meters.sound.muted == true ? "Unmute" : "Mute" }
        return action.label
    }
}
