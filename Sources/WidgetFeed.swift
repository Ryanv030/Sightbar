import Foundation

// A producer can supply a few independent values, for example the name
// of a project and its completed and total jobs. They are always data.
enum WidgetField:Codable,Equatable,Sendable {
    case text(String),number(Double)

    static func validName(_ key:String) -> Bool {
        key.range(of:"^[a-zA-Z][a-zA-Z0-9_]{0,23}$",options:.regularExpression) != nil
    }
    static func validText(_ value:String) -> Bool {
        (1...32).contains(value.count) &&
            !value.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains) &&
            value == value.trimmingCharacters(in:.whitespacesAndNewlines)
    }

    init(from decoder:Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Double.self),n.isFinite,abs(n) <= 1e15 { self = .number(n) }
        else if let s = try? c.decode(String.self),Self.validText(s) { self = .text(s) }
        else { throw DecodingError.dataCorruptedError(in:c,debugDescription:"Expected a short label or a finite number.") }
    }
    func encode(to encoder:Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .text(let s):try c.encode(s)
        case .number(let n):try c.encode(n)
        }
    }
    var atom:CanvasAtom {
        switch self {
        case .text(let s):return CanvasAtom(text:s,number:nil)
        case .number(let n):return .numeric(n)
        }
    }
    func matches(_ sample:Self) -> Bool {
        switch (self,sample) {
        case (.text,.text),(.number,.number):return true
        default:return false
        }
    }
}

// A producer writes one small file. A recipe can neither choose its path
// nor tell Sightbar how to run or contact that producer.
struct WidgetFeed:Equatable,Sendable {
    let value:String
    let modified:Date
    let fields:[String:WidgetField]

    private struct Payload:Decodable {
        let value:String
        let fields:[String:WidgetField]?
    }
    static func file(_ id:UUID) -> URL {
        URL.applicationSupportDirectory.appending(path:"Sightbar/Widgets/\(id.uuidString)/value.json")
    }
    static func read(_ url:URL) -> Self? {
        let fd = open(url.path,O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? handle.close() }
        var status = stat()
        guard fstat(fd,&status) == 0, status.st_mode & S_IFMT == S_IFREG, status.st_size <= 1024,
              let data = try? handle.read(upToCount:1025), data.count <= 1024,
              let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              Set(json.keys).isSubset(of:["value","fields"]), !(json["fields"] is NSNull),
              let payload = try? JSONDecoder().decode(Payload.self,from:data),
              WidgetField.validText(payload.value) else { return nil }
        let fields = payload.fields ?? [:]
        guard fields.count <= 12,fields.keys.allSatisfy(WidgetField.validName) else { return nil }
        return Self(value:payload.value,modified:Date(timeIntervalSince1970:TimeInterval(status.st_mtimespec.tv_sec)),fields:fields)
    }
}

@MainActor final class WidgetFeeds {
    private var tasks:[UUID:Task<Void,Never>] = [:]
    func retain(_ ids:Set<UUID>) {
        for id in tasks.keys where !ids.contains(id) { tasks.removeValue(forKey:id)?.cancel() }
    }
    func refresh(_ id:UUID,completion:@escaping (WidgetFeed?) -> Void) {
        guard tasks[id] == nil else { return }
        tasks[id] = Task { [weak self] in
            let feed = await Task.detached(priority:.utility) { WidgetFeed.read(WidgetFeed.file(id)) }.value
            guard !Task.isCancelled else { return }
            self?.tasks[id] = nil
            completion(feed)
        }
    }
}
