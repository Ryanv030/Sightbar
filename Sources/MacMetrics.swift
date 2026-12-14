import CoreWLAN
import Darwin
import IOKit
import SwiftUI

struct CPUTicks:Sendable {
    let user,system,idle,nice:UInt32

    static func read() -> Self? {
        var load = host_cpu_load_info()
        let capacity = MemoryLayout.size(ofValue:load) / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_,host) }
        let result = withUnsafeMutablePointer(to:&load) { pointer in
            pointer.withMemoryRebound(to:integer_t.self,capacity:capacity) {
                host_statistics(host,HOST_CPU_LOAD_INFO,$0,&count)
            }
        }
        guard result == KERN_SUCCESS, count == capacity else { return nil }
        let ticks = load.cpu_ticks
        return Self(user:ticks.0,system:ticks.1,idle:ticks.2,nice:ticks.3)
    }

    func usage(since old:Self) -> Int? {
        // Kernel counters are unsigned and can wrap independently.
        let busy = Double(user &- old.user) + Double(system &- old.system) + Double(nice &- old.nice)
        let total = busy + Double(idle &- old.idle)
        return total > 0 ? Int((100 * busy / total).rounded()) : nil
    }
}

enum GPUUsage {
    static func percent(_ value:Double) -> Int? {
        guard value.isFinite, (0...100).contains(value) else { return nil }
        return Int(value.rounded())
    }

    // Driver-provided and optional. Never substitute renderer load, CPU or zero.
    static func read() -> Int? {
        var iterator:io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOAccelerator"),&iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var busiest:Int?
        while true {
            let gpu = IOIteratorNext(iterator)
            guard gpu != 0 else { break }
            defer { IOObjectRelease(gpu) }
            guard let stats = IORegistryEntryCreateCFProperty(gpu,"PerformanceStatistics" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? [String:Any],
                  let raw = stats["Device Utilization %"] as? NSNumber,
                  let value = percent(raw.doubleValue) else { continue }
            busiest = max(busiest ?? 0,value)
        }
        return busiest
    }
}

// A guide to received signal strength, independent of internet throughput.
enum WiFiStrength:String,Sendable,CaseIterable {
    case excellent = "Excellent", good = "Good", fair = "Fair", weak = "Weak"

    // Both the badge and the guide use these inclusive limits.
    var range:ClosedRange<Int> {
        switch self {
        case .excellent: return -55 ... Int.max
        case .good: return -67 ... -56
        case .fair: return -74 ... -68
        case .weak: return Int.min ... -75
        }
    }

    init(dBm:Int) {
        self = Self.allCases.first { $0.range.contains(dBm) } ?? .weak
    }

    var color:Color {
        switch self {
        case .excellent: return .lime
        case .good: return Color(0x8CE3FF)
        case .fair: return Color(0xFFD16B)
        case .weak: return Color(0xFF858C)
        }
    }
}

struct WiFiLink:Equatable,Sendable {
    let powered:Bool
    let signal,noise,rate:Int?
    var strength:WiFiStrength? { signal.map(WiFiStrength.init(dBm:)) }
    var margin:Int? {
        guard let signal,let noise else { return nil }
        return signal - noise
    }
    init(powered:Bool,rssi:Int = 0,noise:Int = 0,rate:Double = 0) {
        self.powered = powered
        signal = powered && (-127 ... -1).contains(rssi) ? rssi : nil
        self.noise = signal != nil && (-127 ... -1).contains(noise) ? noise : nil
        self.rate = signal != nil && rate.isFinite && rate > 0 ? Int(exactly:rate.rounded()) : nil
    }
    static func read() -> Self? {
        guard let radio = CWWiFiClient.shared().interface() else { return nil }
        guard radio.powerOn() else { return Self(powered:false) }
        // Current link only. No scan, SSID, hardware address or test traffic.
        return Self(powered:true,rssi:radio.rssiValue(),noise:radio.noiseMeasurement(),rate:radio.transmitRate())
    }

    func number(_ reading:Recipe.Reading) -> Int? {
        switch reading {
        case .wifiSignal: return signal
        case .wifiNoise: return noise
        case .wifiSNR: return margin
        case .wifiRate: return rate
        default: return nil
        }
    }

    func text(_ reading:Recipe.Reading) -> String {
        guard let value = number(reading) else {
            return reading == .wifiSignal ? (powered ? "No link" : "Off") : "—"
        }
        switch reading {
        case .wifiSignal,.wifiNoise: return "\(value) dBm"
        case .wifiSNR: return "\(value) dB"
        case .wifiRate: return "\(value) Mbps"
        default: return "—"
        }
    }
}

extension Recipe.Reading {
    var isWiFi:Bool { [.wifiSignal,.wifiNoise,.wifiSNR,.wifiRate].contains(self) }
    var isMacMetric:Bool { self == .cpu || self == .gpu || isWiFi }
    var isBluetooth:Bool { self == .airpods || self == .btConnected || self == .btPaired }
}

@MainActor final class MacMetrics:ObservableObject {
    struct Load:Equatable {
        let cpu,gpu:Int?
    }
    @Published private(set) var history:[Load] = []
    @Published private(set) var wifi:WiFiLink?
    private var previous:CPUTicks?
    private var lastLoad = Date.distantPast
    private var lastWiFi = Date.distantPast
    private var pending = false
    private var generation = 0
    private(set) var selected = Set<Recipe.Reading>()

    func select(_ readings:Set<Recipe.Reading>) {
        let metrics = readings.filter(\.isMacMetric)
        guard metrics != selected else { return }
        selected = metrics
        generation += 1
        history = []
        wifi = nil
        previous = nil
        lastLoad = .distantPast
        lastWiFi = .distantPast
    }

    // Share one sample between menu, shelf and panels. CoreWLAN can block on IPC.
    func tick(visible:Bool,menu:Set<Recipe.Reading>,now:Date = .now) {
        guard !selected.isEmpty, !pending else { return }
        let active = visible ? selected : selected.intersection(menu)
        let cpu = active.contains(.cpu), gpu = active.contains(.gpu)
        let load = (cpu || gpu) && now.timeIntervalSince(lastLoad) >= 0.5
        let link = active.contains(where:\.isWiFi) && now.timeIntervalSince(lastWiFi) >= 5
        guard load || link else { return }
        pending = true
        let ticket = generation
        Task {
            let sample = await Task.detached(priority:.utility) {
                (load && cpu ? CPUTicks.read() : nil,load && gpu ? GPUUsage.read() : nil,link ? WiFiLink.read() : nil)
            }.value
            pending = false
            guard generation == ticket else { return }
            if link {
                lastWiFi = now
                if wifi != sample.2 { wifi = sample.2 }
            }
            if load {
                if now.timeIntervalSince(lastLoad) > 3 { previous = nil; history = [] }
                let usage = previous.flatMap { sample.0?.usage(since:$0) }
                previous = sample.0
                lastLoad = now
                history = Array(history.suffix(29)) + [Load(cpu:usage,gpu:sample.1)]
            }
        }
    }

    func text(_ reading:Recipe.Reading) -> String {
        if reading.isWiFi { return wifi?.text(reading) ?? "—" }
        let percent = reading == .cpu ? history.last?.cpu : history.last?.gpu
        return percent.map { "\($0)%" } ?? "—"
    }
}

struct LoadBadge:View {
    let cpu,gpu:String
    let design:Recipe
    var body:some View {
        VStack(spacing:0) {
            row("CPU",cpu,design.firstTint)
            row("GPU",gpu,design.secondTint)
        }.frame(width:80).monospacedDigit().accessibilityElement(children:.combine)
    }
    private func row(_ title:String,_ value:String,_ tint:Color) -> some View {
        HStack {
            Text(title).font(.system(size:10,weight:.heavy,design:.rounded)).foregroundStyle(tint)
            Spacer()
            Text(value).font(.system(size:12,weight:.bold,design:.rounded))
        }.frame(height:15)
    }
}

struct LoadHistory:View {
    let metric:Recipe.Reading
    let text:String
    let values:[Int?]
    let tint:Color
    let explanation:Binding<Recipe.Reading?>?
    var body:some View {
        VStack(spacing:6) {
            HStack {
                Label(metric.label,systemImage:metric.symbol).foregroundStyle(tint)
                Spacer()
                Text(text).monospacedDigit().fontWeight(.bold)
                if let explanation,let description = metric.explanation(value:text) {
                    ReadingInfoButton(metric:metric,selection:explanation,text:description)
                }
            }
            Canvas { context,size in
                let step = size.width / 30
                for i in 0..<30 {
                    let x = step * CGFloat(i)
                    let rect = CGRect(x:x,y:0,width:step * 0.72,height:size.height)
                    context.fill(Path(roundedRect:rect,cornerRadius:2),with:.color(.white.opacity(0.06)))
                    let index = i - (30 - values.count)
                    guard values.indices.contains(index),let value = values[index] else { continue }
                    let h = max(1,size.height * CGFloat(value) / 100)
                    let fill = CGRect(x:x,y:size.height - h,width:rect.width,height:h)
                    context.fill(Path(roundedRect:fill,cornerRadius:2),with:.color(tint.opacity(0.9)))
                }
            }.frame(height:26).accessibilityHidden(true)
        }.padding(9).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:10))
    }
}
