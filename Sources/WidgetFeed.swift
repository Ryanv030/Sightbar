import Foundation

// A producer writes one small file. A recipe can neither choose its path
// nor tell Sightbar how to run or contact that producer.
struct WidgetFeed:Equatable,Sendable {
    let value:String
    let modified:Date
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
              let json = try? JSONDecoder().decode([String:String].self,from:data),
              json.count == 1, let value = json["value"], (1...32).contains(value.count),
              !value.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),
              value == value.trimmingCharacters(in:.whitespacesAndNewlines) else { return nil }
        return Self(value:value,modified:Date(timeIntervalSince1970:TimeInterval(status.st_mtimespec.tv_sec)))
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
