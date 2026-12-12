import Foundation

struct GrokBot: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
}

struct BotRoster: Sendable {
    let bots: [GrokBot]
    let last: String?

    // Grok Bot's desktop cache stores small account-scoped slices in files
    // named with unpadded lower-case base32. Only address the active account.
    static func filename(_ key:String) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
        var output = "", carry = 0, bits = 0
        for byte in key.utf8 {
            carry = (carry << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                output.append(alphabet[(carry >> bits) & 31])
            }
            carry &= (1 << bits) - 1
        }
        if bits > 0 { output.append(alphabet[(carry << (5-bits)) & 31]) }
        return output + ".blob"
    }

    private struct Slice<T:Decodable>: Decodable { let value:T }
    private struct Status: Decodable { let signedIn: Bool }
    private struct Selection: Decodable { let agentId:String }
    private struct Rows: Decodable { let rows:[Row] }
    private struct Row: Decodable {
        let id:String
        let name:String
        let isRemovedFromSidebar:Bool?
        let isHiddenFromSidebar:Bool?
        let isGroup:Bool?
    }

    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Grok Bot")

    static func read(from directory:URL = directory) throws -> BotRoster {
        let decoder = JSONDecoder()
        let status = directory.appendingPathComponent("desktop-status.json")
        if FileManager.default.fileExists(atPath:status.path),
           try !decoder.decode(Status.self,from:Data(contentsOf:status)).signedIn {
            return BotRoster(bots:[],last:nil)
        }
        let root = directory.appendingPathComponent("sand-client-persistence")
        func slice<T:Decodable>(_ key:String,_ type:T.Type) throws -> T {
            let url = root.appendingPathComponent(filename("sand.client.slice."+key))
            return try decoder.decode(Slice<T>.self,from:Data(contentsOf:url)).value
        }
        let account = try slice("client-meta.account-slot",String.self)
        let safe = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.!~*'()")
        guard let encoded = account.addingPercentEncoding(withAllowedCharacters:safe),!encoded.isEmpty else {
            return BotRoster(bots:[],last:nil)
        }
        let prefix = "account."+encoded+"."
        let rows = try slice(prefix+"roster.last-roster",Rows.self).rows
        var seen = Set<String>()
        let bots = rows.compactMap { row -> GrokBot? in
            guard row.isRemovedFromSidebar != true, row.isHiddenFromSidebar != true, row.isGroup != true,
                  !row.name.isEmpty, UUID(uuidString:row.id) != nil, seen.insert(row.id).inserted else { return nil }
            return GrokBot(id:row.id,name:row.name)
        }
        let last = try? slice(prefix+"selection.last-agent",Selection.self).agentId
        return BotRoster(bots:bots,last:last)
    }

    func unique(_ target:GrokBot) -> Bool {
        bots.contains(target) && bots.filter { $0.name.localizedCaseInsensitiveCompare(target.name) == .orderedSame }.count == 1
    }
}
