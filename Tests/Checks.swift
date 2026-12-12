import AppKit

@main struct Checks {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let bytes = withUnsafeBytes(of:Float(5769.8)) { Array($0) }
        precondition(Fans.decode(type:0x666c7420,bytes:bytes) == 5770)
        precondition(Fans.decode(type:0x66706532,bytes:[0x1f,0x40]) == 2000)
        precondition(Fans.decode(type:0x666c7420,bytes:[0,0,0,0]) == 0)
        precondition(Fans.decode(type:0x666c7420,bytes:[255,255,255,255]) == nil)
        precondition(Fans.decode(type:0x666c7420,bytes:[0]) == nil)
        precondition(Fans.decode(type:0,bytes:bytes) == nil)
        checkWidgets()
        try! checkTower()
        try! checkRoster()
        let suite = "SightbarTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        try! extensionsCheck(defaults)
        try oauthChecks()
        try await signOutChecks(defaults)
        checkLibrary(defaults)
        let ids = ["1Password","Messages","Chrome","Xcode","Figma","Slack"]
        let tabs: [Group] = [.tools,.chat,.web,.dev,.create,.chat]
        let apps = ids.enumerated().map { i,name in
            Guest(id:name,name:name,icon:NSImage(),url:URL(fileURLWithPath:"/tmp"),suggested:tabs[i],accessory:false)
        }
        let model = GuestList(defaults:defaults,apps:apps)
        precondition(model.filtered.count == apps.count)
        model.choose(.chat)
        precondition(model.visible.map(\.id) == ["Messages","Slack"])
        model.move("Slack",to:0,within:model.visible.map(\.id))
        precondition(model.visible.map(\.id) == ["Slack","Messages"])
        model.assign("Chrome",to:.chat)
        precondition(model.visible.count == 3)
        let copy = GuestList(defaults:defaults,apps:apps)
        precondition(copy.order == model.order && copy.category(apps[2]) == .chat)
        model.query = "1pass"
        precondition(model.visible.map(\.id) == ["1Password"])
        model.choose(.all)
        precondition(model.query.isEmpty)
        model.assign("Chrome",to:nil)
        precondition(model.category(apps[2]) == .web)
        model.available = 175
        precondition(model.pageCount == 3)
        precondition(BrowseKey.next.target(in:[String](),from:nil) == nil)
        precondition(BrowseKey.previous.target(in:[1,2,3],from:nil) == 3)
        precondition(BrowseKey.previous.target(in:[1,2,3],from:1) == 3)
        precondition(BrowseKey.next.target(in:[1,2,3],from:3) == 1)
        precondition(BrowseKey.open.target(in:[3,1,2],from:2) == 2)
        precondition(BrowseKey.open.target(in:[3,1],from:2) == nil)
        precondition(BrowseKey.next.target(in:[3,1],from:2) == 3)
        precondition(model.navigate(.open)?.id == model.ordered.first?.id)
        for _ in 0...model.capacity { _ = model.navigate(.next) }
        precondition(model.page == 1 && model.navigate(.open)?.id == model.visible.first?.id)
        _ = model.navigate(.previous)
        precondition(model.page == 0 && model.navigate(.open)?.id == model.visible.last?.id)
        model.choose(.all)
        _ = model.navigate(.previous)
        precondition(model.page == model.pageCount-1 && model.highlighted == model.ordered.last?.id)
        model.query = "chrome"
        precondition(model.highlighted == nil && model.navigate(.open)?.id == "Chrome")
        model.choose(.all)
        print("Passed keyboard cycling, identity changes, paging and filtered Return.")
        var pages = [String]()
        for page in 0..<model.pageCount { model.page = page; pages += model.visible.map(\.id) }
        precondition(pages == model.ordered.map(\.id))
        model.choose(.tools)
        precondition(model.page == 0 && model.visible.first?.name == "1Password")
        model.resetOrder()
        precondition(model.order.isEmpty)
        let running = Guest.running()
        precondition(Set(running.map(\.id)).count == running.count)
        print("Passed grouping, category overrides, search, sorting, persistence, paging and deduplication.")
    }

    @MainActor static func extensionsCheck(_ defaults:UserDefaults) throws {
        let sample = Recipe.starters[0]
        for starter in Recipe.starters {
            let copy = try Recipe.parse(starter.json)
            precondition(copy == starter)
        }
        var obj = try JSONSerialization.jsonObject(with:sample.json) as! [String:Any]
        func rejected(_ candidate:[String:Any]) -> Bool {
            (try? Recipe.parse(JSONSerialization.data(withJSONObject:candidate))) == nil
        }
        obj["script"] = "invalid"
        precondition(rejected(obj))
        obj.removeValue(forKey:"script")
        obj["actions"] = ["launch"]
        precondition(rejected(obj))
        obj["actions"] = []
        obj["readings"] = []
        precondition(rejected(obj))
        obj["readings"] = ["tokens","tokens"]
        precondition(rejected(obj))
        obj["readings"] = ["battery"]
        obj["warnBelow"] = 101
        precondition(rejected(obj))
        precondition((try? Recipe.parse(Data(repeating:1,count:8193))) == nil)
        defaults.set([Integration.grok.rawValue,Integration.tokens.rawValue],forKey:"integrations")
        defaults.set([Integration.grok.rawValue,Integration.tokens.rawValue,Widget.fans.id,Widget.sound.id],forKey:"widgetPins")
        let library = WidgetLibrary(defaults:defaults)
        precondition(library.install(sample,id:nil,pin:true) == nil)
        let replaced = library.pinned[1]
        let pinned = library.install(sample,id:nil,pin:true,replace:replaced)!
        guard case .custom(let id) = pinned else { fatalError() }
        precondition(library.unpinned.contains(replaced))
        let newer = Recipe.starters[1]
        precondition(library.install(newer,id:id,pin:true) == pinned)
        let copy = WidgetLibrary(defaults:defaults)
        precondition(copy.saved.count == 1 && copy.design(id) == newer && copy.pinned[1] == pinned)
        copy.remove(id)
        precondition(copy.saved.isEmpty && !copy.pinned.contains(pinned))
        defaults.removeObject(forKey:"widgetPins")
        defaults.removeObject(forKey:"designs")
        defaults.removeObject(forKey:"integrations")
        let keeps = ["org.example.browser","org.example.editor"]
        let focus = FocusWidget(defaults:defaults)
        precondition(focus.kept.isEmpty)
        focus.toggle()
        precondition(focus.message != nil && !focus.active)
        precondition(!FocusWidget.shouldHide("other",kept:[],alreadyHidden:false,regular:true))
        for id in keeps { precondition(!FocusWidget.shouldHide(id,kept:keeps,alreadyHidden:false,regular:true)) }
        precondition(!FocusWidget.shouldHide("other",kept:keeps,alreadyHidden:true,regular:true))
        precondition(!FocusWidget.shouldHide("other",kept:keeps,alreadyHidden:false,regular:false))
        precondition(FocusWidget.shouldHide("other",kept:keeps,alreadyHidden:false,regular:true))
        precondition(FanPreset.index(for:.full,in:["Automatic","Full blast","Others"]) == 1)
        precondition(FanPreset.index(for:.full,in:["Automatic","Full blast","Full blast"]) == nil)
        precondition(FanPreset.index(for:.automatic,in:["Automatic","Custom"]) == nil)
        let raw = Data("""
        {"SPBluetoothDataType":[{"controller_properties":{"controller_state":"attrib_on"},
          "device_not_connected":[{"AirPods":{"device_batteryLevelLeft":"54%","device_batteryLevelRight":"21%","device_batteryLevelCase":"120%","device_address":"AA:BB:CC:DD:EE:FF"}}],
          "device_connected":[{"Phone":{"device_address":"00:00:00:00:00:01"}},{"Unknown":{"device_address":"invalid"}}]}]}
        """.utf8)
        let report = BluetoothReport.parse(raw)!
        precondition(report.devices.count == 2 && report.preferred?.battery == 21 && report.preferred?.cells["Case"] == nil)
        precondition(report.preferred?.detail.hasPrefix("Last seen") == true && report.devices.last?.connected == true)
        precondition(BluetoothReport.parse(Data()) == nil)
        print("Passed schema restrictions, widget installation, editing, removal, Focus rules, presets and Bluetooth.")
    }

    static func oauthChecks() throws {
        let attempt = PlanLogin.Attempt(client:nil,redirect:"http://127.0.0.1:1/auth/callback",hostID:"urn:uuid:"+UUID().uuidString)
        let base = "/auth/callback?state="+attempt.state+"&code=c"
        let (_,client) = try attempt.result(base+"&client_id=issued")
        precondition(client == "issued" && (try? attempt.result(base)) == nil)
        precondition((try? attempt.result(base+"&client_id=issued&state=new")) == nil)
        precondition((try? attempt.result("/auth/callback?state=bad&client_id=issued&code=c")) == nil)
        let url = try attempt.url(hint:nil)
        precondition(!url.absoluteString.contains(attempt.verifier) && url.absoluteString.contains("S256"))
        let returning = PlanLogin.Attempt(client:"issued",redirect:attempt.redirect,hostID:attempt.hostID)
        precondition((try? returning.result("/auth/callback?state="+returning.state+"&code=c&client_id=other")) == nil)
        let claims:[String:Any] = ["iss":PlanLogin.issuer,"aud":"issued","exp":Date().timeIntervalSince1970+60,"sub":"s","nonce":attempt.nonce]
        let sub = try PlanLogin.validateClaims(claims,client:"issued",nonce:attempt.nonce,subject:nil)
        precondition(sub == "s")
        precondition((try? PlanLogin.validateClaims(claims,client:"issued",nonce:"other",subject:nil)) == nil)
        precondition((try? PlanLogin.validateClaims(claims,client:"issued",nonce:attempt.nonce,subject:"other")) == nil)
        precondition((try? PlanLogin.verifiedClaims("header.payload.invalid",keys:[])) == nil)
        var stream = PlanStream()
        let interim = try stream.consume(#"data: {"type":"response.output_text.delta","delta":"pending"}"#)
        let complete = try stream.consume(#"data: {"type":"response.completed"}"#)
        precondition(interim == nil && complete == "pending")
        do { _ = try stream.consume(#"data: {"type":"response.failed"}"#); fatalError() } catch is StudioError {}
        print("Passed OAuth state, PKCE, issued client, account binding and streaming checks.")
    }

    @MainActor static func signOutChecks(_ defaults:UserDefaults) async throws {
        let fixture = Registration(client:"fixture",subject:"subject",label:"Example",identity:"hint",
                                   access:"access",refresh:"refresh",expires:Date(),scopes:PlanLogin.planScope)
        precondition(fixture.signInHint == "hint")
        for statuses in [[200],[503,200],[400],[0,0]] {
            defaults.set(fixture.client,forKey:"studioClient")
            let plan = ChatPlan(prefs:defaults,profile:fixture)
            var saved:Registration?
            var attempts = 0
            let ok = try await plan.signOut(save:{ saved = $0 },revoke:{ request in
                precondition(plan.activeID == nil && plan.label == nil && saved == nil)
                precondition(request.url?.lastPathComponent == "revoke" && request.httpMethod == "POST")
                let status = statuses[attempts]
                attempts += 1
                if status == 0 { throw URLError(.notConnectedToInternet) }
                return status
            })
            precondition(attempts == statuses.count && ok == (statuses.last == 200))
            let clean = try JSONDecoder().decode(Registration.self,from:JSONEncoder().encode(saved!))
            precondition(clean.access.isEmpty && !clean.authorized && clean.refresh == nil && clean.identity == nil && clean.scopes.isEmpty)
            precondition(clean.client == fixture.client && clean.subject == fixture.subject)
            let login = PlanLogin.Attempt(client:clean.client,redirect:"http://127.0.0.1:1/auth/callback",hostID:"fixture")
            let url = try login.url(hint:clean.signInHint)
            precondition(!url.absoluteString.contains("id_token_hint"))
        }
        var localOnly = fixture
        localOnly.refresh = nil
        let plan = ChatPlan(prefs:defaults,profile:localOnly)
        do {
            _ = try await plan.signOut(save:{ _ in throw StudioError("locked") },revoke:{ _ in fatalError() })
            fatalError("A Keychain write failure must be reported")
        } catch is StudioError {
            precondition(defaults.stringArray(forKey:"studioSignOutPending") == [fixture.client])
            precondition(plan.label == nil)
        }
        print("Passed local sign-out, revocation retry, offline handling and returning login checks.")
    }

    @MainActor static func checkLibrary(_ defaults:UserDefaults) {
        let model = GuestList(defaults:defaults,apps:[])
        let grok = Widget.app("com.anysphere.sand")
        let tokens = Widget.app("local.tokenmeter.app")
        let first = WidgetLibrary(defaults:defaults)
        precondition(!first.reviewedIntegrations && first.enabled.isEmpty && first.pinned == [.fans,.sound])
        first.toggle(grok)
        precondition(!first.pinned.contains(grok) && first.requiresAccess(grok) == .grok)
        for case let widget as any IntegratedWidget in first.entries {
            precondition(!widget.gate.enabled)
            widget.refresh()
        }
        precondition(!first.bluetooth.scanning && !first.tower.busy && !first.tower.running && !first.tokens.busy)
        first.setIntegrations([.tokens])
        precondition(first.tokens.gate.enabled && !first.tower.gate.enabled && first.reviewedIntegrations)
        let grant = first.tokens.gate.grant
        defaults.set([tokens.id,grok.id],forKey:"widgetPins")
        let restored = WidgetLibrary(defaults:defaults)
        precondition(restored.enabled == [.tokens] && restored.pinned == [tokens])
        restored.setIntegrations([])
        precondition(restored.pinned.isEmpty && !restored.tokens.gate.enabled)
        precondition(WidgetLibrary(defaults:defaults).pinned.isEmpty)
        first.setIntegrations([])
        first.setIntegrations([.grok,.tokens])
        precondition(first.tokens.gate.grant != grant)
        defaults.set([grok.id,tokens.id,Widget.fans.id,Widget.sound.id],forKey:"widgetPins")
        let library = WidgetLibrary(defaults:defaults)
        precondition(library.pinned == [grok, tokens, .fans, .sound])
        precondition(Shelf.width(model,library) == 520 && Shelf.height(model) == 44)
        precondition(library.offset(grok) == -196 && library.offset(.organize) == 238)
        library.move(.fans,by:-1)
        precondition(library.pinned == [grok, .fans, tokens, .sound])
        library.toggle(grok)
        precondition(library.lookup(grok.id) != nil && library.unpinned.contains(grok))
        precondition(WidgetLibrary(defaults:defaults).pinned == [.fans,tokens,.sound])
        for item in library.pinned { library.toggle(item) }
        precondition(library.width == 44 && library.offset(.organize) == 0)
        precondition(WidgetLibrary(defaults:defaults).pinned.isEmpty)
        library.toggle(.sound)
        library.toggle(.organize)
        precondition(library.pinned == [.sound] && library.width == 157)
        defaults.set(["missing",grok.id,grok.id,tokens.id],forKey:"widgetPins")
        precondition(WidgetLibrary(defaults:defaults).pinned == [grok,tokens])
        defaults.removeObject(forKey:"widgetPins")
        defaults.set([tokens.id],forKey:"hiddenWidgets")
        precondition(WidgetLibrary(defaults:defaults).pinned == [.fans,.sound])
        model.browsingApps = true
        precondition(Shelf.height(model) == 98 && Shelf.width(model,library) == Shelf.controls)
        var granted = false
        let bot = GrokWidget(checkAccess:{ granted })
        bot.draft = "Keep this test draft"
        precondition(!bot.trusted)
        granted = true
        bot.openAccessibility()
        precondition(bot.trusted && bot.notice == nil && !bot.busy)
        granted = false
        precondition(!bot.refreshAccess() && !bot.trusted && bot.draft == "Keep this test draft")
        print("Passed compact layout, ordering, pin persistence, migration, empty state and access changes.")
    }

    static func checkRoster() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let root = folder.appendingPathComponent("sand-client-persistence")
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        precondition(BotRoster.filename("foo") == "mzxw6.blob")
        func save(_ key:String, _ value: Any) throws {
            let name = BotRoster.filename("sand.client.slice."+key)
            try JSONSerialization.data(withJSONObject:["value":value]).write(to:root.appendingPathComponent(name))
        }
        try save("client-meta.account-slot","account|test")
        let id = UUID().uuidString
        let target = GrokBot(id:id,name:"Example")
        let rows:[[String:Any]] = [["id":id,"name":"Example"],
                                  ["id":UUID().uuidString,"name":"Removed","isRemovedFromSidebar":true],
                                  ["id":UUID().uuidString,"name":"Group","isGroup":true],
                                  ["id":id,"name":"Duplicate"]]
        try save("account.account%7Ctest.roster.last-roster",["rows":rows])
        try save("account.account%7Ctest.selection.last-agent",["agentId":id])
        let roster = try BotRoster.read(from:folder)
        precondition(roster.bots == [target] && roster.last == id)
        func allows(_ header:String = "Example",_ draft:String = "message",_ enabled:Bool = true,
                    _ action:String = "Send message") -> Bool {
            GrokDelivery.verifies(target:target,message:"message",roster:roster,heading:header,draft:draft,enabled:enabled,label:action)
        }
        precondition(allows() && !allows("Elsewhere") && !allows("Example","previous draft"))
        precondition(!allows("Example","message",false) && !allows("Example","message",true,"Stop"))
        precondition(!BotRoster(bots:[target,GrokBot(id:UUID().uuidString,name:"example")],last:nil).unique(target))
        try Data(#"{"signedIn":false}"#.utf8).write(to:folder.appendingPathComponent("desktop-status.json"))
        let signedOut = try BotRoster.read(from:folder)
        precondition(signedOut.bots.isEmpty)
        print("Passed account isolation, roster filtering and send preconditions.")
    }

    static func checkWidgets() {
        let message = "C++ & 20%? # ☀️"
        let link = GrokDraft.link(message,target:"https://grok.com/bot/test-42")!
        let fields = URLComponents(url:link,resolvingAgainstBaseURL:false)!.queryItems!
        precondition(link.scheme == "grokbot" && link.path == "/v1/prompt")
        precondition(fields == [URLQueryItem(name:"id",value:"test-42"),URLQueryItem(name:"text",value:message)])
        precondition(GrokDraft.link("Test",target:"")!.absoluteString == "grokbot://app/v1/prompt?text=Test")
        precondition(GrokDraft.link("  ",target:"") == nil)
        precondition(GrokDraft.link("hello",target:"https://example.org/bot/test") == nil)
        precondition(GrokDraft.link(String(repeating:"x",count:1001),target:"") == nil)

        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"America/Chicago")!
        let now = Date(timeIntervalSince1970:1797060000)
        let day = calendar.startOfDay(for:now)
        let week = calendar.date(byAdding:.day,value:-6,to:day)!
        func row(_ t:Date) -> [Any] { ["id","openai","test",t.timeIntervalSince1970*1000,1,3,7,5,2] }
        let records = [row(day),row(day.addingTimeInterval(-1)),row(week),row(week.addingTimeInterval(-1)),row(now.addingTimeInterval(60))]
        let data = try! JSONSerialization.data(withJSONObject:["v":4,"records":records])
        let history = Data(#"{"entries":[{"provider":"openai","key":"primary","label":"Weekly","start":1,"end":1797070000000,"at":1797050000000,"pct":27},{"provider":"openai","key":"primary","label":"Weekly","start":1,"end":1797070000000,"at":1797040000000,"pct":5},{"provider":"grok","key":"credits","label":"Weekly","start":1,"end":1797030000000,"at":1797020000000,"pct":72}]}"#.utf8)
        let totals = try! TokenTotals.parse(scan:data,history:history,saved:now,now:now,calendar:calendar)
        precondition(totals.today.total == 16 && totals.week.total == 48 && totals.week.cached == 21)
        precondition(totals.limits.count == 1 && totals.limits.first?.pct == 27)
        precondition((try? TokenTotals.parse(scan:Data("{}".utf8),history:nil,saved:now,now:now)) == nil)
        print("Passed Grok link encoding, bot selection, token totals, day boundaries and active limits.")
    }
}
