import Foundation
import SQLite3

extension Checks {
    @MainActor static func checkTower() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let environment = UUID().uuidString
        try (environment + "\n").write(to:root.appendingPathComponent("environment-id"),atomically:true,encoding:.utf8)
        let database = root.appendingPathComponent("statev2.sqlite")
        func expect(_ error:TowerActivity.Issue) {
            do { _ = try TowerActivity.read(from:root); preconditionFailure("Expected a read error") }
            catch let result as TowerActivity.Issue { precondition(result == error) }
            catch { preconditionFailure("Unexpected failure") }
        }
        expect(.missing)
        precondition(!FileManager.default.fileExists(atPath:database.path))
        let delegated = "thread:delegated-task:command%3Amcp%3A123"
        let url = TowerActivity.link(environment:environment,thread:delegated)!
        precondition(url.absoluteString == "t3code://threads/\(environment)/thread%3Adelegated-task%3Acommand%253Amcp%253A123")
        precondition(url.lastPathComponent == delegated)
        let special = TowerActivity.link(environment:environment,thread:"one?prompt=hello#123")!
        precondition(special.query == nil && special.fragment == nil && special.lastPathComponent == "one?prompt=hello#123")
        for bad in ["","..","one/two","x\n"] { precondition(TowerActivity.link(environment:environment,thread:bad) == nil) }
        precondition(TowerActivity.link(environment:"invalid",thread:"chat") == nil)
        precondition(TowerActivity.newChat.absoluteString == "t3code://new")

        var db:OpaquePointer?
        precondition(sqlite3_open(database.path,&db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        func execute(_ sql:String) {
            precondition(sqlite3_exec(db,sql,nil,nil,nil) == SQLITE_OK,String(cString:sqlite3_errmsg(db)))
        }
        expect(.incompatible)
        execute("BEGIN EXCLUSIVE")
        expect(.busy)
        execute("ROLLBACK")
        execute("""
        PRAGMA journal_mode=WAL;
        CREATE TABLE projection_projects(project_id TEXT PRIMARY KEY,title TEXT);
        INSERT INTO projection_projects VALUES('p','Fixture');
        CREATE TABLE orchestration_v2_projection_threads(thread_id TEXT PRIMARY KEY,project_id TEXT,title TEXT,
            deleted_at TEXT,archived_at TEXT,payload_json TEXT,updated_at TEXT);
        CREATE TABLE orchestration_v2_projection_runs(run_id TEXT PRIMARY KEY,thread_id TEXT,status TEXT,
            ordinal INTEGER,payload_json TEXT,requested_at TEXT,completed_at TEXT);
        CREATE TABLE orchestration_v2_projection_subagents(subagent_id TEXT PRIMARY KEY,thread_id TEXT,
            child_thread_id TEXT,status TEXT,started_at TEXT,completed_at TEXT);
        CREATE TABLE orchestration_v2_projection_runtime_requests(runtime_request_id TEXT PRIMARY KEY,thread_id TEXT,
            kind TEXT,status TEXT,created_at TEXT);
        """)
        let empty = try TowerActivity.read(from:root)
        precondition(empty.threads.isEmpty)
        let now = try Date("2026-07-02T12:00:00Z",strategy:.iso8601)
        func thread(_ key:String,_ status:String,_ payload:String = "{}",end:String = "2026-07-02T11:58:00Z") {
            execute("""
            INSERT INTO orchestration_v2_projection_threads VALUES('\(key)','p','  Example   title ',NULL,NULL,'\(payload)','\(end)');
            INSERT INTO orchestration_v2_projection_runs VALUES('\(key)','\(key)','\(status)',2,
            '{"startedAt":"2026-07-02T11:57:00.000Z","modelSelection":{"model":"example"}}','2026-07-02T11:56:00Z','\(end)');
            """)
        }
        thread("working","running")
        thread("question","running")
        thread("approval","running")
        thread("finished","completed")
        thread("old","completed",end:"2026-07-01T12:00:00Z")
        thread("fork","running",#"{"lineage":{"relationshipToParent":"fork","parentThreadId":"working"}}"#)
        for n in 1...3 {
            thread("finished-child-\(n)","completed",#"{"lineage":{"relationshipToParent":"subagent","rootThreadId":"parent"}}"#)
        }
        thread("cancelled","cancelled")
        thread("interrupted","interrupted")
        thread("error","failed")
        thread("snoozed","running",#"{"snoozedUntil":"2026-07-03T01:00:00.000Z"}"#)
        thread("settled","completed",#"{"settledAt":"2026-07-02T11:59:00Z"}"#)
        thread("override","completed",#"{"settledOverride":"settled"}"#)
        thread("archived","running")
        thread("deleted","running")
        thread("parent","completed")
        execute("""
        UPDATE orchestration_v2_projection_threads SET archived_at='y' WHERE thread_id='archived';
        UPDATE orchestration_v2_projection_threads SET deleted_at='y' WHERE thread_id='deleted';
        INSERT INTO orchestration_v2_projection_runs VALUES('prior','working','completed',1,'{}',NULL,'2026-07-02T11:55:00Z');
        UPDATE orchestration_v2_projection_runs SET completed_at=NULL WHERE status='running';
        INSERT INTO orchestration_v2_projection_runs VALUES
            ('steer','working','cancelled',3,'{}','2026-07-02T11:58:30Z','2026-07-02T11:58:31Z'),
            ('abandoned','finished','cancelled',3,'{}','2026-07-02T11:58:30Z','2026-07-02T11:58:31Z'),
            ('next','fork','queued',3,'{}','2026-07-02T11:58:30Z',NULL);
        INSERT INTO orchestration_v2_projection_runtime_requests VALUES
            ('r1','question','user_input','pending','2026-07-02T11:59:30Z'),
            ('r2','question','command','pending','2026-07-02T11:59:31Z'),
            ('r3','approval','command','pending','2026-07-02T11:59:32Z'),
            ('r4','working','command','resolved','2026-07-02T11:59:32Z');
        INSERT INTO orchestration_v2_projection_threads VALUES('\(delegated)',NULL,'Child',NULL,NULL,
            '{"lineage":{"relationshipToParent":"subagent","parentThreadId":"parent"}}','2026-07-02T11:59:00Z');
        INSERT INTO orchestration_v2_projection_subagents VALUES('a','parent','\(delegated)','running','2026-07-02T11:59:00Z',NULL);
        """)
        // A read-only connection must see committed WAL state but never a partial update.
        execute("BEGIN IMMEDIATE; UPDATE orchestration_v2_projection_runtime_requests SET status='resolved'")
        let activity = try TowerActivity.read(from:root,now:now)
        precondition(activity.count(.working) == 3 && activity.count(.attention) == 3 && activity.count(.done) == 2)
        let rows = Dictionary(uniqueKeysWithValues:activity.threads.map { ($0.id,$0) })
        precondition(activity.threads.prefix(2).allSatisfy { ["Question","Approval"].contains($0.state) })
        precondition(rows["parent"]?.state == "Delegating" && rows[delegated] == nil && rows["fork"]?.state == "Working")
        precondition(activity.children["parent"]?.count == 4 && activity.children["parent"]?.contains { $0.url == url } == true)
        precondition(activity.visible(lane:.working,query:"",expanded:[]).count == 3)
        precondition(activity.visible(lane:.working,query:"",expanded:["parent"]).count == 7)
        precondition(activity.visible(lane:.done,query:"",expanded:["parent"]).count == 2)
        precondition(activity.visible(lane:nil,query:"chILd",expanded:["parent"]).map(\.id) == [delegated])
        precondition(rows["old"]?.age(at:now) == "1d ago")
        precondition(rows["finished"]?.age(at:now) == "2m ago" && rows["question"]?.age(at:now) == "30s")
        precondition(rows["working"]?.age(at:now) == "3m 0s" && rows["working"]?.model == "example")
        precondition(rows["working"]?.title == "Example title" && rows["working"]?.project == "Fixture")
        execute("COMMIT")
        let refreshed = try TowerActivity.read(from:root,now:now)
        precondition(refreshed.count(.attention) == 1 && refreshed.count(.working) == 5)

        // Reproduce seven main chats in progress, one done, and three completed helpers.
        execute("UPDATE orchestration_v2_projection_threads SET deleted_at='y' WHERE thread_id IN ('old','error')")
        thread("another","running")
        thread("last","running")
        let sidebar = try TowerActivity.read(from:root,now:now)
        precondition(sidebar.count(.working) == 7 && sidebar.count(.attention) == 0 && sidebar.count(.done) == 1)
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let library = WidgetLibrary(defaults:defaults)
        let item = Widget.app(TowerActivity.bundleID)
        precondition(library.unpinned.contains(item) && library.lookup(item.id) === library.tower)
        precondition(!library.needsTower && library.tower.showInHandle)
        library.tower.showInHandle = false
        precondition(!WidgetLibrary(defaults:defaults).tower.showInHandle)
        library.showing = item
        precondition(!library.needsTower)
        library.setIntegrations([.tower])
        precondition(library.needsTower)
        library.showing = nil
        let design = Recipe(title:"Agents",tint:.lime,readings:[.working,.attention,.done],actions:[.tower],warnBelow:0)
        let copy = try Recipe.parse(design.json)
        precondition(copy == design && copy.actions.first?.panel == item)
        precondition(library.install(copy,id:nil,pin:true,grants:copy.permissions) != nil && library.needsTower)
        let example = try Recipe.parse(Data(contentsOf:URL(fileURLWithPath:"Examples/AgentDesk.json")))
        precondition(example.actions.contains(.tower) && example.readings.filter(\.isTower).count == 3)
        print("Passed T3 activity, pending requests, child agents, time filters, links, WAL isolation, failure states and Studio.")
    }
}
