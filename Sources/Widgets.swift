import SwiftUI

enum Widget: Hashable, Identifiable {
    case fans, sound, app(String), organize, studio, integrations, custom(UUID)

    var id: String {
        switch self {
        case .fans: return "builtin:fan"
        case .sound: return "builtin:sound"
        case .app(let id): return id
        case .integrations: return "builtin:integrations"
        case .studio: return "builtin:studio"
        case .custom(let id): return "recipe:" + id.uuidString
        case .organize: return "builtin:organize"
        }
    }
    var width: CGFloat {
        switch self {
        case .organize: return 34
        case .app,.custom,.studio,.integrations: return 118
        case .fans: return 42
        case .sound: return 106
        }
    }
}

@MainActor final class Instruments: ObservableObject {
    nonisolated static let fanApp = "com.crystalidea.macsfancontrol"
    let controls = FanControls()
    @Published private(set) var history: [[Int?]] = []
    @Published private(set) var sound:Sound
    init(sound:Sound = .read()) { self.sound = sound }
    @Published var soundError = false
    @Published var selected = UserDefaults.standard.integer(forKey:"selectedFan") {
        didSet { UserDefaults.standard.set(selected,forKey:"selectedFan") }
    }
    @Published var showRPM = UserDefaults.standard.object(forKey:"showRPM") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showRPM,forKey:"showRPM") }
    }
    private var timer: Timer?
    private var pending = false
    private var sampledAt = Date.distantPast
    var current: [Int?] { history.last ?? [] }
    var index: Int { current.indices.contains(selected) ? selected : 0 }
    var reading: String { current.indices.contains(index) ? current[index].map(String.init) ?? "—" : "—" }
    var percent: String { sound.level.map { "\(Int(($0*100).rounded()))%" } ?? "—" }

    func start(library:WidgetLibrary,visible:@escaping () -> Bool,menuTick:@escaping () -> Void) {
        sample()
        var tick = 0
        let timer = Timer(timeInterval:1,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                tick += 1
                let open = visible()
                library.sampleMetrics(visible:open)
                if library.network.started != nil { library.network.tick(visible:open || library.menuNeedsNetwork) }
                if open || library.menuNeedsSound { self.sound = .read() }
                if tick.isMultiple(of:3) && (open || library.menuNeedsFans || (!library.native && self.showRPM)) { self.sample() }
                if !library.displayed.isEmpty { menuTick() }
            }
        }
        timer.tolerance = 0.2
        self.timer = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    func refreshFansIfNeeded() {
        if Date().timeIntervalSince(sampledAt) > 4 { sample() }
    }

    private func sample() {
        guard !pending else { return }
        pending = true
        Task {
            let speeds = await Task.detached(priority:.utility) { Fans.sample() }.value
            let now = Date()
            if now.timeIntervalSince(sampledAt) > 5 { history = [] }
            sampledAt = now
            history = Array((history+[speeds]).suffix(21))
            pending = false
        }
    }

    func refreshSound() { sound = .read(); soundError = false }
    func adjust(_ value: Float) {
        soundError = !sound.setVolume(value)
        sound = .read()
    }
    func mute() {
        soundError = !sound.toggleMute()
        sound = .read()
    }
}

struct Gauge: View {
    @ObservedObject var meters: Instruments
    var body: some View {
        let muted = meters.sound.muted == true
        HStack(spacing:7) {
            Image(systemName:muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .foregroundStyle(Color.violet).font(.system(size:16))
            Text(muted ? "Muted" : meters.percent)
                .font(.system(size:13,weight:.bold,design:.rounded)).monospacedDigit()
            if !muted {
                ProgressView(value:Double(meters.sound.level ?? 0)).frame(width:27).tint(Color.violet)
            }
        }.accessibilityLabel("Sound, \(meters.percent)")
    }
}

private struct FanGraph: View {
    let samples: [[Int?]]
    let index: Int
    var body: some View {
        Canvas { context,size in
            for n in 0...2 {
                let y = size.height*CGFloat(n)/2
                context.fill(Path(CGRect(x:0,y:y,width:size.width,height:1)),with:.color(.white.opacity(0.08)))
            }
            let values = samples.map { $0.indices.contains(index) ? $0[index] : nil }
            let valid = values.compactMap { $0 }
            guard let high = valid.max(),let low = valid.min() else { return }
            let span = CGFloat(max(200,high-low+80))
            let center = CGFloat(high+low)/2
            var line = Path()
            var resume = false
            for (i,value) in values.enumerated() {
                guard let value else { resume = false; continue }
                let point = CGPoint(x:size.width*CGFloat(21-values.count+i)/20,y:size.height*(0.5-(CGFloat(value)-center)/span))
                if resume { line.addLine(to:point) } else { line.move(to:point) }
                resume = true
                if i == values.count-1 {
                    context.fill(Path(ellipseIn:CGRect(x:point.x-3,y:point.y-3,width:6,height:6)),with:.color(Color.lime))
                }
            }
            context.stroke(line,with:.color(Color.lime),style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
        }.frame(height:39).padding(.horizontal,3)
    }
}

struct WidgetPanel: View {
    @ObservedObject var meters: Instruments
    let widget: Widget
    let close: () -> Void
    let openApp: () -> Void
    let openMenu: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Label(widget == .fans ? "Fan speeds" : "Sound output",systemImage:widget == .fans ? "fanblades.fill" : "speaker.wave.2.fill")
                    .font(.system(size:15,weight:.bold,design:.rounded))
                Spacer()
                Button(action:close) { Image(systemName:"xmark.circle.fill").foregroundStyle(Color.dim).font(.system(size:16)) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }
            if widget == .fans { fanDetails } else { audioDetails }
        }
        .panelNavigation().foregroundStyle(Color.cream).font(.system(size:12,weight:.medium))
        .padding(17).frame(width:324).modifier(Rail()).preferredColorScheme(.dark)
    }

    @ViewBuilder private var fanDetails: some View {
        if meters.current.isEmpty {
            Text("Fan readings unavailable").foregroundStyle(Color.dim)
        } else {
            HStack(spacing:8) {
                ForEach(meters.current.indices.prefix(2),id:\.self) { i in
                    let picked = i == meters.index
                    Button { meters.selected = i } label: {
                        VStack(alignment:.leading,spacing:4) {
                            HStack {
                                Text("Fan \(i+1)")
                                Spacer()
                                if picked { Image(systemName:"pin.fill").font(.caption) }
                            }.foregroundStyle(picked ? Color.lime : Color.dim)
                            HStack(alignment:.firstTextBaseline,spacing:4) {
                                Text(meters.current[i].map(String.init) ?? "—").font(.system(size:22,weight:.bold,design:.rounded)).monospacedDigit()
                                Text("RPM").font(.caption).foregroundStyle(Color.dim)
                            }
                        }.padding(10).background((picked ? Color.lime : Color.white).opacity(picked ? 0.1 : 0.05),in:RoundedRectangle(cornerRadius:10))
                    }.help("Pin Fan \(i+1) beside the sunglasses")
                }
            }
            FanGraph(samples:meters.history,index:meters.index)
            HStack {
                Text("Fan \(meters.index+1)  ·  Last minute")
                Spacer()
                Text("Every 3s")
            }.font(.caption).foregroundStyle(Color.dim)
        }
        Divider()
        FanButtons(controls:meters.controls)
        HStack {
            Button("Open Macs Fan Control",action:openApp).foregroundStyle(Color.lime)
            Spacer()
            Button(AXIsProcessTrusted() ? "App menu" : "Enable menus…",action:openMenu).foregroundStyle(Color.violet)
        }
    }

    @ViewBuilder private var audioDetails: some View {
        HStack {
            Text(meters.sound.name).lineLimit(1).foregroundStyle(Color.dim)
            Spacer()
            Text(meters.percent).monospacedDigit().foregroundStyle(Color.violet)
        }
        Slider(value:Binding(get:{ meters.sound.level ?? 0 },set:{ meters.adjust($0) }),in:0...1)
            .panelSlider { delta in
                if let volume = meters.sound.level { meters.adjust(min(1,max(0,volume + Float(delta)*0.05))) }
            }
            .tint(Color.violet).disabled(!meters.sound.canAdjust)
        if meters.soundError || !meters.sound.canAdjust {
            Text("Volume unavailable for this output.").foregroundStyle(Color.dim)
        }
        HStack {
            Button(meters.sound.muted == true ? "Unmute" : "Mute",action:meters.mute)
                .foregroundStyle(Color.lime).disabled(!meters.sound.canMute)
            Spacer()
            Button("Sound settings",action:openApp).foregroundStyle(Color.violet)
        }
    }
}
