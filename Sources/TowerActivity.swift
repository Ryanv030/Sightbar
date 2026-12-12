import Foundation
import SQLite3

enum TowerLane: CaseIterable, Sendable {
    case working, attention, done
}

struct TowerThread: Identifiable, Equatable, Sendable {
    let id:String
    let url:URL
    let title:String
    let project:String
    let model:String
    let parentID:String?
    let lane:TowerLane
    let state:String
    let since:Date?

    func age(at now:Date) -> String {
        guard let since else { return "" }
        let s = max(0,Int(now.timeIntervalSince(since)))
        if lane == .done || state == "Failed" {
            if s < 60 { return "Just now" }
            if s >= 86400 { return "\(s/86400)d ago" }
            return s < 3600 ? "\(s/60)m ago" : "\(s/3600)h ago"
        }
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s/60)m \(s%60)s" }
        return "\(s/3600)h \((s/60)%60)m"
    }
}

// Local T3 desktop v2 projections. Keep the read transaction short and never
// load transcript rows, request bodies, credentials or entire JSON records.
struct TowerActivity: Equatable, Sendable {
    static let bundleID = Integration.tower.rawValue
    static let newChat = URL(string:"t3code://new")!
    static var directory:URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".t3/userdata",isDirectory:true)
    }
    enum Issue:Error { case missing, unreadable, incompatible, busy }
    // Only top-level conversations contribute to the sidebar counters.
    let threads:[TowerThread]
    let children:[String:[TowerThread]]
    func count(_ lane:TowerLane) -> Int { threads.filter { $0.lane == lane }.count }

    func visible(lane:TowerLane?,query:String,expanded:Set<String>) -> [TowerThread] {
        func matches(_ row:TowerThread) -> Bool {
            query.isEmpty || [row.title,row.project,row.model,row.state].contains { $0.localizedCaseInsensitiveContains(query) }
        }
        var rows:[TowerThread] = []
        for row in threads where lane == nil || row.lane == lane {
            if matches(row) { rows.append(row) }
            if expanded.contains(row.id), let agents = children[row.id] {
                rows.append(contentsOf:agents.filter(matches))
            }
        }
        return rows
    }

    static func link(environment:String,thread:String) -> URL? {
        // Delegated IDs may already contain literal percent escapes. The app
        // decodes each path segment once, so encode those percent signs too.
        guard UUID(uuidString:environment) != nil, !thread.isEmpty, thread.utf8.count < 4096,
              thread != ".", thread != "..", !thread.contains("/"), !thread.contains("\\"),
              thread.rangeOfCharacter(from:.controlCharacters) == nil,
              let encoded = thread.addingPercentEncoding(withAllowedCharacters:
                CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-_"))) else { return nil }
        return URL(string:"t3code://threads/\(environment)/\(encoded)")
    }

    // The CASE expressions match T3's active-shell expression index. Restrict
    // run lookups to open threads. A queued follow-up or cancelled steering
    // message can have a higher ordinal than the run that is still working.
    // Prefer a live run, then use T3's last-executed ordering and predicates.
    private static let query = """
    SELECT t.thread_id, substr(t.title,1,240), substr(p.title,1,100),
           json_extract(t.payload_json,'$.lineage.relationshipToParent'),
           json_extract(t.payload_json,'$.snoozedUntil'),
           coalesce(r.status,s.status),
           coalesce(json_extract(r.payload_json,'$.startedAt'),r.requested_at,s.started_at),
           coalesce(r.completed_at,s.completed_at),
           substr(coalesce(json_extract(r.payload_json,'$.modelSelection.model'),
                           json_extract(t.payload_json,'$.modelSelection.model')),1,64),
           q.kind, q.created_at,
           EXISTS (SELECT 1 FROM orchestration_v2_projection_subagents child
                    WHERE child.thread_id=t.thread_id AND child.status='running'),
           coalesce(json_extract(t.payload_json,'$.lineage.rootThreadId'),
                    json_extract(t.payload_json,'$.lineage.parentThreadId'))
      FROM orchestration_v2_projection_threads t
      LEFT JOIN projection_projects p ON p.project_id=t.project_id
      LEFT JOIN orchestration_v2_projection_runs r ON r.run_id=coalesce(
          (SELECT run_id FROM orchestration_v2_projection_runs
            WHERE thread_id=t.thread_id AND status IN ('queued','preparing','starting','running','waiting')
            ORDER BY (status='queued'), ordinal DESC LIMIT 1),
          (SELECT run_id FROM orchestration_v2_projection_runs
            WHERE thread_id=t.thread_id AND status <> 'queued' AND status <> 'rolled_back'
              AND NOT (status='cancelled' AND json_extract(payload_json,'$.startedAt') IS NULL)
            ORDER BY (completed_at IS NULL) DESC, completed_at DESC, ordinal DESC, run_id DESC LIMIT 1))
      LEFT JOIN orchestration_v2_projection_subagents s ON r.run_id IS NULL AND s.subagent_id=(
            SELECT subagent_id FROM orchestration_v2_projection_subagents
            WHERE child_thread_id=t.thread_id ORDER BY started_at DESC LIMIT 1)
      LEFT JOIN orchestration_v2_projection_runtime_requests q ON q.runtime_request_id=(
            SELECT runtime_request_id FROM orchestration_v2_projection_runtime_requests
            WHERE thread_id=t.thread_id AND status='pending' ORDER BY created_at LIMIT 1)
     WHERE t.deleted_at IS NULL AND t.archived_at IS NULL
       AND (CASE WHEN json_valid(t.payload_json) THEN json_extract(t.payload_json,'$.settledAt') END) IS NULL
       AND (CASE WHEN json_valid(t.payload_json) THEN json_extract(t.payload_json,'$.settledOverride') END) IS NOT 'settled'
     ORDER BY t.updated_at DESC
    """

    static func read(from directory:URL = directory,now:Date = Date()) throws -> Self {
        let database = directory.appendingPathComponent("statev2.sqlite")
        guard FileManager.default.fileExists(atPath:database.path),
              let environment = try? String(contentsOf:directory.appendingPathComponent("environment-id"),encoding:.utf8)
                .trimmingCharacters(in:.whitespacesAndNewlines), UUID(uuidString:environment) != nil else { throw Issue.missing }
        var connection:OpaquePointer?
        defer { sqlite3_close(connection) }
        guard sqlite3_open_v2(database.path,&connection,SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX,nil) == SQLITE_OK,
              let db = connection else { throw Issue.unreadable }
        sqlite3_busy_timeout(db,150)
        func problem() -> Issue {
            switch sqlite3_errcode(db) {
            case SQLITE_BUSY,SQLITE_LOCKED: return .busy
            case SQLITE_ERROR: return .incompatible
            default: return .unreadable
            }
        }
        var statement:OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db,query,-1,&statement,nil) == SQLITE_OK else { throw problem() }
        func text(_ column:Int32) -> String? {
            guard let value = sqlite3_column_text(statement,column) else { return nil }
            return String(cString:value)
        }
        func date(_ column:Int32) -> Date? {
            guard let stamp = text(column) else { return nil }
            return (try? Date(stamp,strategy:.iso8601.time(includingFractionalSeconds:true)))
                ?? (try? Date(stamp,strategy:.iso8601))
        }
        var groups:[TowerLane:[TowerThread]] = [:]
        var children:[String:[TowerThread]] = [:]
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            defer { result = sqlite3_step(statement) }
            guard let id = text(0), let url = link(environment:environment,thread:id),
                  let status = text(5), (date(4) ?? .distantPast) <= now else { continue }
            let lane:TowerLane, state:String, since:Date?
            if let kind = text(9) {
                lane = .attention
                state = kind == "user_input" ? "Question" : "Approval"
                since = date(10) ?? date(6)
            } else if status == "completed" && sqlite3_column_int(statement,11) == 1 {
                // T3 can finish the parent turn while delegated work continues.
                lane = .working
                state = "Delegating"
                since = date(6)
            } else {
                switch status {
                case "completed","failed":
                    guard let end = date(7) else { continue }
                    lane = status == "failed" ? .attention : .done
                    state = status == "failed" ? "Failed" : "Done"
                    since = end
                case "running","preparing","starting","queued","waiting":
                    lane = .working
                    state = status == "running" ? "Working" : status.capitalized
                    since = date(6)
                default: continue
                }
            }
            let title = text(1)?.split(whereSeparator:\.isWhitespace).joined(separator:" ") ?? ""
            let project = text(2) ?? ""
            let child = text(3) == "subagent"
            let parent = child ? text(12) : nil
            let thread = TowerThread(id:id,url:url,title:title.isEmpty ? "Untitled chat" : title,
                project:project.isEmpty ? "No project" : project,model:text(8) ?? "",parentID:parent,
                lane:lane,state:state,since:since)
            if let parent { children[parent,default:[]].append(thread) }
            else if !child { groups[lane,default:[]].append(thread) }
        }
        guard result == SQLITE_DONE else { throw problem() }
        let attention = (groups[.attention] ?? []).sorted { $0.state != "Failed" && $1.state == "Failed" }
        let done = (groups[.done] ?? []).sorted { ($0.since ?? .distantPast) > ($1.since ?? .distantPast) }
        return Self(threads:attention + (groups[.working] ?? []) + done,children:children)
    }
}
