import AppKit
import SwiftUI
import Carbon.HIToolbox

@main struct Checks {
    @MainActor static func checkPanelKeys() {
        var actions = [String]()
        let window = LauncherWindow(contentRect:NSRect(x:0,y:0,width:240,height:180),styleMask:.borderless,backing:.buffered,defer:false)
        let panel = VStack {
            Button("First") { actions.append("first") }
            Button("Disabled") { actions.append("disabled") }.disabled(true)
            Slider(value:.constant(0.5)).panelSlider { actions.append("slide \($0)") }
            Button("Last") { actions.append("last") }
        }.panelNavigation()
        let view = NSHostingView(rootView:panel)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        func press(_ code:Int,_ flags:NSEvent.ModifierFlags = [],repeating:Bool = false) {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
                windowNumber:window.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",
                isARepeat:repeating,keyCode:UInt16(code))!
            window.sendEvent(event)
        }
        press(kVK_Tab,.shift)
        press(kVK_Return)
        press(kVK_Return,repeating:true)
        press(kVK_Tab)
        press(kVK_Space)
        press(kVK_Tab)
        press(kVK_LeftArrow)
        press(kVK_RightArrow)
        press(kVK_Tab,.shift)
        press(kVK_Return)
        precondition(actions == ["last","first","slide -1","slide 1","first"])
        print("Passed panel navigation, disabled controls, keyboard activation and slider adjustments.")
    }

    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let bytes = withUnsafeBytes(of:Float(5769.8)) { Array($0) }
        precondition(Fans.decode(type:0x666c7420,bytes:bytes) == 5770)
        precondition(Fans.decode(type:0x66706532,bytes:[0x1f,0x40]) == 2000)
        precondition(Fans.decode(type:0x666c7420,bytes:[0,0,0,0]) == 0)
        precondition(Fans.decode(type:0x666c7420,bytes:[255,255,255,255]) == nil)
        precondition(Fans.decode(type:0x666c7420,bytes:[0]) == nil)
        precondition(Fans.decode(type:0,bytes:bytes) == nil)
        checkPanelKeys()
        checkWidgets()
        try! checkTower()
        try! checkRoster()
        let suite = "SightbarTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        try checkNetwork()
        try await checkWhisper(defaults)
        try! extensionsCheck(defaults)
        try oauthChecks()
        try await signOutChecks(defaults)
        checkLibrary(defaults)
        checkPersistent()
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

    @MainActor static func checkWhisper(_ defaults:UserDefaults) async throws {
        let helper = "com.apple.WorkflowKit.ShortcutsViewService"
        precondition(NoteHandoff.isHelper(helper) && !NoteHandoff.isHelper("com.apple.shortcuts"))
        precondition(NoteHandoff.decide(frontPID:11,bundle:helper,previous:12,busy:false) == .wait)
        precondition(NoteHandoff.decide(frontPID:nil,bundle:nil,previous:12,busy:true) == .wait)
        precondition(NoteHandoff.decide(frontPID:12,bundle:nil,previous:12,busy:true) == .wait)
        precondition(NoteHandoff.decide(frontPID:12,bundle:nil,previous:12,busy:false) == .restore)
        precondition(NoteHandoff.decide(frontPID:-1,bundle:nil,previous:12,busy:true) == .dismiss)
        precondition(NoteHandoff.decide(frontPID:-1,bundle:nil,previous:12,busy:false) == .dismiss)
        let example = try Data(contentsOf:URL(fileURLWithPath:"Examples/WhisperNotes.json"))
        let design = try Recipe.generated(String(decoding:example,as:UTF8.self))
        precondition(design == .whisper && Recipe.instruction.contains("copyNote"))
        var invalid = design
        invalid.readings = [.date]
        precondition((try? Recipe.parse(invalid.json)) == nil)
        precondition((try? Recipe.generated("null")) == nil)
        precondition(!Recipe.blank.valid)
        let sample = String(repeating:"Synthetic note 🎙️\n",count:100)
        let decoded = try WhisperNotes.decode(Data(sample.utf8))
        precondition(decoded == sample)
        for bytes in [Data(),Data(" \n".utf8),Data([0xff]),Data(count:WhisperNotes.limit+1)] {
            precondition((try? WhisperNotes.decode(bytes)) == nil)
        }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let notes = WhisperNotes(read:{ sample })
        notes.refresh()
        precondition(!notes.busy && notes.text == nil)
        notes.setAccess(true)
        notes.refresh()
        while notes.busy { await Task.yield() }
        precondition(notes.text == sample && notes.excerpt.count == 800 && board.string(forType:.string) == nil)
        var dismissed = false
        notes.copy(to:board) {
            precondition(board.string(forType:.string) == sample)
            dismissed = true
            notes.clear()
        }
        precondition(dismissed && notes.text == nil && board.string(forType:.string) == sample)
        notes.refresh()
        notes.setAccess(false)
        await Task.yield()
        board.clearContents()
        notes.copy(to:board) { preconditionFailure("Disabled copy dismissed the panel") }
        precondition(notes.text == nil && board.string(forType:.string) == nil)
        let failure = WhisperNotes(read:{ throw StudioError("Fixture failure") })
        failure.setAccess(true)
        failure.refresh()
        while failure.busy { await Task.yield() }
        precondition(failure.status == "Fixture failure" && failure.text == nil)
        let library = WidgetLibrary(defaults:defaults)
        precondition(!library.notes.enabled)
        library.setIntegrations([.whisper])
        precondition(library.notes.enabled && WidgetLibrary(defaults:defaults).notes.enabled)
        library.setIntegrations([])
        precondition(!library.notes.enabled)
        defaults.removeObject(forKey:"integrations")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let messages = Data("""
        [{"createdAt":3,"text":"third"},{"createdAt":9,"text":"discard","isDeleted":true},
         {"createdAt":7,"text":"   "},{"createdAt":4,"text":"fourth"},{"createdAt":1,"text":"old"},
         {"createdAt":6,"text":"latest"},{"createdAt":2,"text":"second"},{"createdAt":5,"text":"fifth"}]
        """.utf8)
        try messages.write(to:folder.appendingPathComponent("messages.json"))
        let suite = UUID().uuidString
        let local = UserDefaults(suiteName:suite)!
        defer { local.removePersistentDomain(forName:suite) }
        local.set(folder.path,forKey:"whisperLibraryFolder")
        local.set(["builtin:focus"],forKey:"widgetPins")
        let bar = WidgetLibrary(defaults:local)
        let item = bar.install(.whisper,id:nil,pin:true)!
        let focus = Widget.app(bar.focus.id)
        precondition(bar.stops == [ShelfStop(widget:focus),ShelfStop(widget:focus,menu:true),
                                   ShelfStop(widget:item),ShelfStop(widget:item,menu:true),ShelfStop(widget:.organize)])
        let history = WhisperNotes(defaults:local,read:{ "Shortcut fallback" })
        history.setAccess(true)
        history.refresh(recent:true) { history.copy(to:board) {} }
        while history.busy { await Task.yield() }
        precondition(history.entries.map(\.text) == ["latest","fifth","fourth","third","second"])
        precondition(board.string(forType:.string) == "latest")
        history.copy(history.entries[3].id,to:board) { history.clear() }
        precondition(history.entries.isEmpty && board.string(forType:.string) == "third")
        history.refresh(recent:true) { preconditionFailure("Cancelled copy") }
        history.clear()
        local.removeObject(forKey:"whisperLibraryFolder")
        history.refresh(recent:true)
        while history.busy { await Task.yield() }
        precondition(history.text == "Shortcut fallback" && history.entries.count == 1)
        print("Passed split controls, Whisper history, latest and selected copy, cancellation and fallback.")
    }

    @MainActor static func checkNetwork() throws {
        let suite = "SightbarNetworkTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let design = try Recipe.parse(Data(contentsOf:URL(fileURLWithPath:"Examples/Network.json")))
        precondition(design == .network && Recipe.starters.contains(design) && design.pairedRates)
        var custom = design
        custom.readings = [.session,.download,.upload,.dataToday]
        precondition(!custom.pairedRates)
        custom.readings = [.dataToday,.download]
        precondition(!custom.pairedRates)
        let midnight = Calendar.current.startOfDay(for:Date())
        func time(_ offset:Double) -> Date { midnight.addingTimeInterval(offset) }
        var sample:[String:Traffic]? = ["en0":Traffic(down:8_000_000_000,up:60)]
        var reads = 0
        let meter = NetworkMeter(defaults:defaults) { reads += 1; return sample }
        meter.tick(visible:true)
        precondition(reads == 0)
        meter.setActive(true,now:time(-10))
        sample = ["en0":Traffic(down:8_000_008_000,up:100),"en1":Traffic(down:500,up:500)]
        meter.tick(visible:false,now:time(-9))
        precondition(reads == 1)
        meter.tick(visible:true,now:time(-8))
        precondition(meter.speed == Traffic(down:4000,up:20) && meter.session.total == 8040)
        sample = ["en0":Traffic(down:2,up:102),"en1":Traffic(down:510,up:503)]
        meter.tick(visible:true,now:time(-7))
        precondition(meter.day.bytes == Traffic(down:8010,up:45))
        sample = ["en1":Traffic(down:530,up:513)]
        meter.tick(visible:true,now:time(1))
        precondition(meter.speed == nil && meter.day.bytes.total == 30 && meter.session.total == 8085)
        meter.resetSession(now:time(2))
        precondition(meter.session.total == 0 && meter.day.bytes.total == 30)
        sample = nil
        meter.tick(visible:true,now:time(3))
        precondition(!meter.available && meter.speed == nil)
        sample = ["en1":Traffic(down:9000,up:9000)]
        meter.tick(visible:true,now:time(4))
        precondition(meter.session.total == 0)
        meter.setActive(false,now:time(5))
        precondition(NetworkMeter(defaults:defaults).day.bytes.total == 30)
        precondition(Traffic.formatTotal(2_410_000_000) == "2.41 GB")
        precondition(Traffic.formatTotal(615_000_000) == "0.615 GB")
        precondition(Traffic.formatTotal(1) == "<0.001 GB")
        precondition(Traffic.formatRate(0) == "0 Kbps")
        precondition(Traffic.formatRate(1) == "<0.1 Kbps")
        precondition(Traffic.formatRate(25_000) == "200.0 Kbps")
        precondition(Traffic.formatRate(124_999).hasSuffix(" Kbps"))
        precondition(Traffic.formatRate(125_000) == "1.0 Mbps")
        precondition(Traffic.formatRate(12_500_000) == "100.0 Mbps")
        meter.setActive(true,now:time(6))
        sample = ["en1":Traffic(down:10_000,up:10_000)]
        meter.tick(visible:false,now:time(21))
        precondition(meter.speed == nil)
        sample = ["en1":Traffic(down:1_870_000,up:337_000)]
        meter.tick(visible:true,now:time(22.5))
        precondition(meter.speed == Traffic(down:1_240_000,up:218_000))
        meter.tick(visible:true,now:time(23.5))
        precondition(meter.speed == Traffic(down:744_000,up:130_800))
        for t in [24.5,25.5,26.5] { meter.tick(visible:true,now:time(t)) }
        // One second of the initial 1.5-second burst remains in the window.
        precondition(meter.speed == Traffic(down:248_000,up:43_600))
        meter.tick(visible:true,now:time(27.5))
        precondition(meter.speed == Traffic())
        precondition(meter.session == Traffic(down:1_861_000,up:328_000))
        sample = ["en1":Traffic(down:14_370_000,up:337_000)]
        meter.tick(visible:true,now:time(28.5))
        precondition(meter.speed == Traffic(down:2_500_000,up:0))
        meter.tick(visible:false,now:time(43.5))
        precondition(meter.speed == nil)
        meter.tick(visible:true,now:time(44.5))
        precondition(meter.speed == Traffic())
        meter.setActive(false,now:time(45))
        let library = WidgetLibrary(defaults:defaults)
        let item = library.install(design,id:nil,pin:false)!
        precondition(library.network.started == nil)
        library.showing = item
        let start = library.network.started
        precondition(start != nil)
        library.toggle(item)
        library.showing = nil
        precondition(library.network.started == start)
        guard case .custom(let id) = item else { fatalError() }
        library.install(.starters[0],id:id,pin:true)
        precondition(library.network.started == nil)
        print("Passed network totals, rates, resets, missing samples, rollover, persistence and pin lifecycle.")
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
        let original = library.pinned
        let pinned = library.install(sample,id:nil,pin:true)!
        guard case .custom(let id) = pinned else { fatalError() }
        precondition(library.pinned == original + [pinned])
        let newer = Recipe.starters[1]
        precondition(library.install(newer,id:id,pin:true) == pinned)
        let copy = WidgetLibrary(defaults:defaults)
        precondition(copy.saved.count == 1 && copy.design(id) == newer && copy.pinned == original + [pinned])
        let layouts = WidgetLibrary(defaults:defaults)
        for _ in 0..<12 { precondition(layouts.install(.network,id:nil,pin:true) != nil) }
        layouts.toggle(.app(layouts.focus.id))
        let longBar = WidgetLibrary(defaults:defaults)
        precondition(longBar.pinned.count == 18 && longBar.pinned == layouts.pinned)
        precondition(longBar.network.started != nil)
        let narrow = longBar.layout(available:420)
        precondition(narrow.pages.count > 1 && narrow.pages.flatMap { $0 } == longBar.pinned)
        for pin in longBar.pinned {
            longBar.highlighted = ShelfStop(widget:pin)
            let page = longBar.layout(available:420)
            precondition(page.visible.contains(pin))
            precondition(abs(page.offset(pin)) + pin.width/2 <= page.width/2)
        }
        copy.remove(id)
        precondition(copy.saved.isEmpty && !copy.pinned.contains(pinned))
        defaults.removeObject(forKey:"widgetPins")
        defaults.removeObject(forKey:"designs")
        defaults.removeObject(forKey:"integrations")
        let keeps = ["org.example.browser","org.example.editor"]
        defaults.set(Data("[]".utf8),forKey:"focusHidden")
        let focus = FocusWidget(defaults:defaults,running:{ [] })
        precondition(defaults.object(forKey:"focusHidden") == nil && focus.kept.isEmpty)
        precondition(!focus.apply() && focus.message != nil && !focus.active)
        focus.change(keeps[0])
        precondition(!focus.apply() && !focus.active)
        defaults.removeObject(forKey:"focusKeep")
        precondition(FocusPlan(kept:[],visible:["other"]) == nil)
        precondition(FocusPlan(kept:keeps,visible:["other"]) == nil)
        let firstPass = FocusPlan(kept:keeps,visible:keeps + ["other"])!
        precondition(firstPass.others == ["other"] && firstPass.anchor == keeps[0])
        precondition(FocusPlan(kept:keeps,visible:keeps)?.others == [])
        let nextPass = FocusPlan(kept:keeps,visible:[keeps[1],"new","other","other"])!
        precondition(nextPass.others == ["new","other"] && nextPass.anchor == keeps[1])
        precondition(FocusPlan(kept:keeps + ["new"],visible:keeps + ["new"])?.others == [])
        precondition(FanPreset.toggleTarget(automatic:true,full:false) == .full)
        precondition(FanPreset.toggleTarget(automatic:false,full:true) == .automatic)
        precondition(FanPreset.toggleTarget(automatic:true,full:true) == nil)
        precondition(FanPreset.toggleTarget(automatic:false,full:false) == nil)
        precondition(FanPreset.index(for:.full,in:["Automatic","Full blast","Others"]) == 1)
        precondition(FanPreset.index(for:.full,in:["Automatic","Full blast","Full blast"]) == nil)
        precondition(FanPreset.index(for:.automatic,in:["Automatic","Custom"]) == nil)
        let tray = ["Show Macs Fan Control","Fan presets:","  Automatic ","Full\u{a0}blast","More"]
        precondition(FanPreset.index(for:.automatic,in:tray) == 2)
        precondition(FanPreset.index(for:.full,in:tray) == 3)
        precondition(FanPreset.index(for:.full,in:tray + ["FULL BLAST"]) == nil)
        precondition(FanPreset.index(for:.full,in:["Automatic","Full blast custom"]) == nil)
        for outcome:FanPreset.Result in [.already,.missing,.noMenu,.disabled,.uncertain,.permission,.noIcon] {
            var presses = 0
            let result = FanPreset.switchOnce(request:{ presses += 1; return outcome },checkMark:{ fatalError() })
            precondition(presses == 1 && result == outcome)
        }
        for verified in [false,true] {
            var presses = 0
            let result = FanPreset.switchOnce(request:{ presses += 1; return .selected },checkMark:{ verified })
            precondition(presses == 1 && result == (verified ? .selected : .uncertain))
        }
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

    @MainActor static func checkPersistent() {
        let suite = "SightbarMenu-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set(true,forKey:"nativeLauncher")
        defaults.set(true,forKey:"showRPM")
        let library = WidgetLibrary(defaults:defaults)
        precondition(library.displayed == [.fans] && library.menuColor)
        library.menuColor = false
        let tower = Widget.app(library.tower.id)
        library.toggle(tower,inMenu:true)
        precondition(!library.menuNeedsTower)
        library.setIntegrations([.tower])
        library.toggle(tower,inMenu:true)
        let net = library.install(.network,id:nil,pin:false)!
        library.toggle(net,inMenu:true)
        library.move(net,by:-2,inMenu:true)
        precondition(library.displayed == [net,.fans,tower] && library.pinned == [.fans,.sound])
        precondition(library.menuNeedsTower && library.menuNeedsNetwork && library.network.started != nil)
        library.compact = true
        precondition(library.displayed.isEmpty && library.network.started == nil)
        let copy = WidgetLibrary(defaults:defaults)
        precondition(!copy.menuColor && copy.compact && copy.persistent == [net,.fans,tower])
        copy.compact = false
        precondition(copy.network.started != nil)
        copy.native = false
        precondition(copy.displayed.isEmpty && copy.network.started == nil)
        copy.native = true
        copy.setIntegrations([])
        precondition(copy.persistent == [net,.fans])
        if case .custom(let id) = net { copy.remove(id) }
        copy.toggle(.fans,inMenu:true)
        precondition(WidgetLibrary(defaults:defaults).persistent.isEmpty)
        let readings = [MenuReading(widget:tower,text:"T3  ▶︎4  !1  ✓6"),
                        MenuReading(widget:net,text:"↓ 125.4 Mbps",second:"↑ 36.2 Mbps"),
                        MenuReading(widget:.fans,text:"4200 RPM")]
        let strip = MenuStrip(readings,limit:360)
        precondition(strip.parts.count == 3 && strip.overflow.isEmpty && strip.target(at:10) == nil)
        for part in strip.parts { precondition(strip.target(at:part.range.lowerBound+5) == part.reading.widget) }
        let small = MenuStrip(readings,limit:140)
        precondition(!small.overflow.isEmpty && small.width <= 140 && small.target(at:small.width-4) == .organize)
        let t3 = MenuReading(widget:tower,text:"T3  ▶︎4 !1 ✓6",shortened:"▶︎4 !1 ✓6")
        let compact = MenuStrip([t3],limit:86)
        precondition(compact.parts.count == 1 && compact.parts[0].short && compact.width <= 86)
        let narrow = MenuStrip([t3,readings[1]],limit:42)
        precondition(narrow.width <= 42 && narrow.target(at:10) == nil && narrow.target(at:38) == tower)
        precondition(narrow.overflow == [net] && narrow.image(color:true).tiffRepresentation != nil)
        let tiny = MenuStrip([t3],limit:30)
        precondition(tiny.width <= 30 && tiny.target(at:12) == nil && tiny.overflow == [tower])
        precondition(strip.image(color:false).isTemplate && !strip.image(color:true).isTemplate)
        print("Passed persistent pins, independent ordering, access changes, compact mode, menu hit targets and overflow.")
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
        let row = library.layout(available:model.available)
        precondition(Shelf.width(model,library) == 456 && Shelf.height(model) == 44)
        precondition(row.offset(grok) == -164 && row.offset(.organize) == 206)
        library.move(.fans,by:-1)
        precondition(library.pinned == [grok, .fans, tokens, .sound])
        library.toggle(grok)
        precondition(library.lookup(grok.id) != nil && library.unpinned.contains(grok))
        precondition(WidgetLibrary(defaults:defaults).pinned == [.fans,tokens,.sound])
        for item in library.pinned { library.toggle(item) }
        precondition(library.layout(available:500).width == 44 && library.layout(available:500).offset(.organize) == 0)
        precondition(WidgetLibrary(defaults:defaults).pinned.isEmpty)
        library.toggle(.sound)
        library.toggle(.organize)
        precondition(library.pinned == [.sound] && library.layout(available:500).width == 157)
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
