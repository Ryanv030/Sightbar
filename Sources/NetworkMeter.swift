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

    static func format(_ bytes:UInt64) -> String {
        var value = Double(bytes)
        var unit = 0
        let units = ["B","KB","MB","GB","TB"]
        while value >= 999.5 && unit < units.count-1 { value /= 1000; unit += 1 }
        let places = unit == 0 || value >= 100 ? 0 : value >= 10 ? 1 : 2
        return String(format:"%.*f %@",places,value,units[unit])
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

    func setActive(_ active:Bool,now:Date = .now) {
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
            speed = nil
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
        if !visible && elapsed >= 0 && elapsed < 15 { return }
        let calendar = Calendar.current
        let sameDay = calendar.isDate(day.date,inSameDayAs:now)
        if !sameDay { day = Day(date:now) }
        let current = read()
        defer {
            previous = current
            sampledAt = now
            if !sameDay || now.timeIntervalSince(savedAt) >= 60 { save(now) }
        }
        speed = nil
        guard let current, let previous else { return }
        var delta = Traffic()
        for (name,bytes) in current {
            guard let old = previous[name] else { continue }
            if bytes.down >= old.down { delta.down += bytes.down - old.down }
            if bytes.up >= old.up { delta.up += bytes.up - old.up }
        }
        session.add(delta)
        // Avoid attributing an overnight sleep gap to the new day.
        if sameDay || elapsed <= 20 { day.bytes.add(delta) }
        if elapsed >= 0.1 && elapsed <= 3 {
            speed = Traffic(down:UInt64(Double(delta.down)/elapsed),up:UInt64(Double(delta.up)/elapsed))
        }
    }

    private func save(_ now:Date) {
        if let data = try? JSONEncoder().encode(day) { defaults.set(data,forKey:Self.key) }
        savedAt = now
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
                    Label(Traffic.format(meter.day.bytes.down),systemImage:"arrow.down").foregroundStyle(Color.lime)
                    Label(Traffic.format(meter.day.bytes.up),systemImage:"arrow.up").foregroundStyle(Color.violet)
                }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            if design.readings.contains(.session) {
                HStack {
                    if let start = meter.started { Text("Since \(start.formatted(date:Calendar.current.isDateInToday(start) ? .omitted : .abbreviated,time:.shortened))") }
                    Spacer()
                    Button("Reset session") { meter.resetSession() }.foregroundStyle(Color.violet)
                }
            }
            Text(meter.available ? "Wi-Fi and Ethernet, including local traffic. Counts while pinned or open." : "Network counters unavailable. Retrying…")
                .fixedSize(horizontal:false,vertical:true)
        }.font(.caption).foregroundStyle(Color.dim)
    }
}
