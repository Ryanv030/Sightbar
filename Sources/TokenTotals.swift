import Foundation

struct TokenTotals: Sendable {
    struct Bucket: Sendable {
        var providers: [String:Int] = [:]
        var cached = 0
        var total: Int { providers.values.reduce(0,+) }
        mutating func add(_ name:String,_ count:Int,cache:Int) {
            providers[name,default:0] += count
            cached += cache
        }
    }
    struct Limit: Decodable, Sendable {
        let provider:String
        let key:String
        let label:String
        let start, end, at, pct: Double
        var title: String {
            let name = TokenTotals.name(provider)
            return label == "Weekly" ? name : name+" · "+label.replacingOccurrences(of:"Weekly ",with:"")
        }
    }
    private struct History: Decodable { let entries: [Limit] }
    enum ReadError: Error { case unknownFormat }
    let saved: Date
    var today = Bucket()
    var week = Bucket()
    var limits = [Limit]()

    static func name(_ key:String) -> String {
        ["anthropic":"Claude","openai":"Codex","grok":"Grok","antigravity":"Antigravity"][key] ?? key.capitalized
    }
    static func compact(_ value:Int) -> String {
        Double(value).formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(Locale(identifier:"en_US")))
    }

    // Token Meter v4 has already deduplicated the requests. Its last column
    // (hour-long writes) is a subset of cache writes, never an extra charge.
    static func parse(scan:Data, history:Data?, saved:Date, now:Date, calendar:Calendar = .current) throws -> Self {
        guard let json = try JSONSerialization.jsonObject(with:scan) as? [String:Any],
              json["v"] as? Int == 4, let rows = json["records"] as? [Any] else { throw ReadError.unknownFormat }
        let midnight = calendar.startOfDay(for:now)
        let day = midnight.timeIntervalSince1970*1000
        let week = calendar.date(byAdding:.day,value:-6,to:midnight)!.timeIntervalSince1970*1000
        let end = now.timeIntervalSince1970*1000
        var result = Self(saved:saved)
        for row in rows {
            guard let data = row as? [Any], data.count >= 8, let t = data[3] as? Double else { throw ReadError.unknownFormat }
            guard t >= week, t <= end else { continue }
            guard let provider = data[1] as? String, let input = data[4] as? Int, let write = data[5] as? Int,
                  let read = data[6] as? Int, let output = data[7] as? Int,
                  [input,write,read,output].allSatisfy({ (0...1_000_000_000_000).contains($0) }) else { throw ReadError.unknownFormat }
            let count = input + write + read + output
            result.week.add(provider,count,cache:read)
            if t >= day { result.today.add(provider,count,cache:read) }
        }
        if let history, let entries = try? JSONDecoder().decode(History.self,from:history).entries {
            var newest = [String:Limit]()
            for entry in entries where entry.start <= end && entry.end > end && entry.at <= end {
                let id = entry.provider + "/" + entry.key
                if entry.at > newest[id]?.at ?? 0 { newest[id] = entry }
            }
            result.limits = newest.values.sorted { $0.pct > $1.pct }
        }
        return result
    }

    static func load(previous:TokenTotals?, now:Date = Date()) throws -> Self {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Token Meter")
        let file = folder.appendingPathComponent("scan-cache.json")
        let saved = try file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate ?? .distantPast
        if let previous, previous.saved == saved, Calendar.current.isDate(saved,inSameDayAs:now),
           previous.limits.allSatisfy({ $0.end > now.timeIntervalSince1970*1000 }) { return previous }
        return try parse(scan:Data(contentsOf:file),history:try? Data(contentsOf:folder.appendingPathComponent("capacity-history.json")),saved:saved,now:now)
    }
}
