import SwiftUI
import Darwin

struct Traffic: Codable, Equatable {
    var down:UInt64 = 0
    var up:UInt64 = 0
    var total:UInt64 { down + up }

    mutating func add(_ bytes:Traffic) {
        down += bytes.down
        up += bytes.up
    }

    // NET_RT_IFLIST2 supplies 64-bit counters. The older if_data counters
    // can wrap during a single large download. Skip tunnel and loopback copies.
    static func interfaces() -> [String:Traffic]? {
        var mib:[Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib,6,nil,&size,nil,0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating:0,count:size)
        return buffer.withUnsafeMutableBytes { raw in
            guard sysctl(&mib,6,raw.baseAddress,&size,nil,0) == 0 else { return nil }
            var result = [String:Traffic]()
            var start = 0
            while start < size {
                guard size-start >= 4 else { return nil }
                let length = Int(raw.loadUnaligned(fromByteOffset:start,as:UInt16.self))
                guard length >= 4, length <= size-start else { return nil }
                defer { start += length }
                guard raw[start+3] == RTM_IFINFO2 else { continue }
                let header = MemoryLayout<if_msghdr2>.size
                guard length >= header else { return nil }
                let message = raw.loadUnaligned(fromByteOffset:start,as:if_msghdr2.self)
                guard message.ifm_addrs & RTA_IFP != 0 else { continue }
                // The link-layer address immediately follows the interface header.
                let link = start + header
                let nameOffset = MemoryLayout<sockaddr_dl>.offset(of:\.sdl_data)!
                guard length >= header + nameOffset, raw[link+1] == AF_LINK else { continue }
                let count = Int(raw[link + MemoryLayout<sockaddr_dl>.offset(of:\.sdl_nlen)!])
                guard count > 2, nameOffset+count <= Int(raw[link]), header+nameOffset+count <= length else { continue }
                let bytes = raw[(link+nameOffset)..<(link+nameOffset+count)]
                guard bytes.starts(with:"en".utf8), bytes.dropFirst(2).allSatisfy({ (48...57).contains($0) }) else { continue }
                result[String(decoding:bytes,as:UTF8.self)] = Traffic(down:message.ifm_data.ifi_ibytes,up:message.ifm_data.ifi_obytes)
            }
            return result
        }
    }

    static func formatRate(_ bytesPerSecond:UInt64) -> String {
        let bits = Double(bytesPerSecond) * 8
        if bits >= 1_000_000 { return String(format:"%.1f Mbps",bits / 1_000_000) }
        if bits == 0 { return "0 Kbps" }
        if bits < 100 { return "<0.1 Kbps" }
        return String(format:"%.1f Kbps",bits / 1_000)
    }

    static func formatTotal(_ bytes:UInt64) -> String {
        if bytes == 0 { return "0 GB" }
        if bytes < 1_000_000 { return "<0.001 GB" }
        return String(format:bytes < 1_000_000_000 ? "%.3f GB" : "%.2f GB",Double(bytes) / 1_000_000_000)
    }
}

@MainActor final class NetworkMeter:ObservableObject {
    struct Day:Codable {
        var date:Date
        var bytes = Traffic()
    }
    private let defaults:UserDefaults
    private let read:() -> [String:Traffic]?
    private static let key = "networkDay"
    @Published private var previous:[String:Traffic]?
    private var sampledAt = Date.distantPast
    private var savedAt = Date.distantPast
    private var rateSamples:[(end:Date,seconds:TimeInterval,bytes:Traffic)] = []
    private struct Rate {
        let second:Int
        var down:Double?
        var up:Double?
    }
    private var recent:[Rate] = []
    private(set) var historyDirections:Set<Recipe.Reading> = []
    private(set) var started:Date?
    private(set) var day:Day
    private(set) var session = Traffic()
    private(set) var speed:Traffic?
    var available:Bool { previous != nil }

    init(defaults:UserDefaults,read:@escaping () -> [String:Traffic]? = Traffic.interfaces) {
        self.defaults = defaults
        self.read = read
        day = (try? JSONDecoder().decode(Day.self,from:defaults.data(forKey:Self.key) ?? Data())) ?? Day(date:.now)
    }

    func setActive(_ active:Bool,history:Set<Recipe.Reading> = [],now:Date = .now) {
        let directions = active ? history.intersection([.download,.upload]) : []
        if directions != historyDirections {
            historyDirections = directions
            if directions.isEmpty { recent.removeAll() }
            for i in recent.indices {
                if !directions.contains(.download) { recent[i].down = nil }
                if !directions.contains(.upload) { recent[i].up = nil }
            }
            recent.removeAll { $0.down == nil && $0.up == nil }
        }
        guard active != (started != nil) else { return }
        if active {
            started = now
            session = Traffic()
            tick(visible:true,now:now)
        } else {
            tick(visible:true,now:now)
            save(now)
            started = nil
            previous = nil
            resetRates()
        }
    }

    func resetSession(now:Date = .now) {
        guard started != nil else { return }
        tick(visible:true,now:now)
        session = Traffic()
        started = now
    }

    func tick(visible:Bool,now:Date = .now) {
        guard started != nil else { return }
        let elapsed = now.timeIntervalSince(sampledAt)
        if !visible && historyDirections.isEmpty && elapsed >= 0 && elapsed < 15 { return }
        let calendar = Calendar.current
        let sameDay = calendar.isDate(day.date,inSameDayAs:now)
        if !sameDay { day = Day(date:now) }
        let current = read()
        defer {
            if !historyDirections.isEmpty { recordRate(now) }
            previous = current
            sampledAt = now
            if !sameDay || now.timeIntervalSince(savedAt) >= 60 { save(now) }
        }
        guard let current, let previous else { resetRates(); return }
        var delta = Traffic()
        for (name,bytes) in current {
            guard let old = previous[name] else { continue }
            if bytes.down >= old.down { delta.down += bytes.down - old.down }
            if bytes.up >= old.up { delta.up += bytes.up - old.up }
        }
        session.add(delta)
        // Avoid attributing an overnight sleep gap to the new day.
        if sameDay || elapsed <= 20 { day.bytes.add(delta) }
        updateRates(delta,elapsed:elapsed,now:now)
    }

    // One sample per second, with gaps for unavailable counters and sleep.
    // Only the native meter runs while the Active bar is closed.
    private func recordRate(_ now:Date) {
        let second = Int(now.timeIntervalSince1970)
        recent.removeAll { $0.second < second - 60 || $0.second >= second }
        guard let speed else { return }
        recent.append(Rate(second:second,
                           down:historyDirections.contains(.download) ? Double(speed.down)*8/1_000_000 : nil,
                           up:historyDirections.contains(.upload) ? Double(speed.up)*8/1_000_000 : nil))
    }

    // Different widgets can have different grants even when sharing the meter.
    func history(for readings:[Recipe.Reading]) -> [[Double?]] {
        let down = readings.contains(.download), up = readings.contains(.upload)
        guard down || up else { return [] }
        return recent.compactMap { row in
            let d = down ? row.down : nil, u = up ? row.up : nil
            guard d != nil || u != nil else { return nil }
            return [Double(row.second),d,u]
        }
    }

    private func resetRates() {
        rateSamples.removeAll(keepingCapacity:true)
        speed = nil
    }

    // Weight by elapsed time so irregular timer ticks and extra reads on open
    // don't get the same influence as a full second of traffic.
    private func updateRates(_ delta:Traffic,elapsed:TimeInterval,now:Date) {
        guard elapsed > 0, elapsed <= 3 else { resetRates(); return }
        let cutoff = now.addingTimeInterval(-5)
        rateSamples.removeAll { $0.end <= cutoff }
        rateSamples.append((now,elapsed,delta))
        var down = 0.0, up = 0.0, duration = 0.0
        for sample in rateSamples {
            // Only the oldest interval can straddle the start of the window.
            let seconds = min(sample.seconds,sample.end.timeIntervalSince(cutoff))
            let weight = seconds / sample.seconds
            duration += seconds
            down += Double(sample.bytes.down) * weight
            up += Double(sample.bytes.up) * weight
        }
        guard duration >= 0.5 else { speed = nil; return }
        speed = Traffic(down:UInt64(down/duration),up:UInt64(up/duration))
    }

    private func save(_ now:Date) {
        if let data = try? JSONEncoder().encode(day) { defaults.set(data,forKey:Self.key) }
        savedAt = now
    }
}

struct NetworkRatesBadge:View {
    let down:String
    let up:String
    let design:Recipe

    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            rate(down,"arrow.down",design.firstTint)
            rate(up,"arrow.up",design.secondTint)
        }
        .font(.system(size:12,weight:.bold,design:.rounded))
        .monospacedDigit()
        .frame(width:98,alignment:.leading)
        .accessibilityElement(children:.ignore)
        .accessibilityValue("Download \(down), upload \(up)")
    }

    private func rate(_ text:String,_ symbol:String,_ color:Color) -> some View {
        HStack(spacing:5) {
            Image(systemName:symbol).foregroundStyle(color).frame(width:13)
            Text(text).lineLimit(1).minimumScaleFactor(0.85)
        }.frame(height:15)
    }
}

struct NetworkSummary:View {
    @ObservedObject var meter:NetworkMeter
    let design:Recipe

    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            if design.readings.contains(.dataToday) {
                HStack(spacing:10) {
                    Text("Today")
                    Label(Traffic.formatTotal(meter.day.bytes.down),systemImage:"arrow.down").foregroundStyle(Color.lime)
                    Label(Traffic.formatTotal(meter.day.bytes.up),systemImage:"arrow.up").foregroundStyle(Color.violet)
                }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            if design.readings.contains(.session) {
                HStack {
                    if let start = meter.started { Text("Since \(start.formatted(date:Calendar.current.isDateInToday(start) ? .omitted : .abbreviated,time:.shortened))") }
                    Spacer()
                    Button("Reset session") { meter.resetSession() }.foregroundStyle(Color.violet)
                }
            }
            Text(meter.available ? "5-second average · Wi-Fi and Ethernet, including local traffic. Counts while pinned or open." : "Network counters unavailable. Retrying…")
                .fixedSize(horizontal:false,vertical:true)
        }.font(.caption).foregroundStyle(Color.dim)
    }
}
