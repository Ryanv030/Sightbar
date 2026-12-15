import AppKit
import SwiftUI
import Carbon.HIToolbox

@main struct Checks {
    @MainActor static func checkGlobalShortcuts() {
        let suite = "SightbarKeys-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        func launch(blocked:[HotChord] = []) -> GlobalShortcuts {
            let keys = GlobalShortcuts(defaults:defaults)
            keys.bind = { _,key in key.map { !blocked.contains($0) } ?? true }
            keys.start()
            return keys
        }
        let original = launch()
        precondition(original.active.count == 6 && original.label(.bar) == "⌥ Space")
        precondition(original.label(.focus) == "⌃⌥F" && original.label(.backup) == "⌃⌥B")
        let fallback = launch(blocked:[ShortcutAction.bar.standard,ShortcutAction.tower.standard])
        precondition(fallback.label(.bar) == "⌃ Space" && fallback.label(.tower) == "⌃⌥⇧T")
        defaults.set("Off",forKey:"quickKey")
        precondition(launch().label(.bar) == "Off")
        defaults.set("⌃ `",forKey:"quickKey")
        let keys = launch()
        precondition(keys.active[.bar]?.code == kVK_ANSI_Grave)
        let win = LauncherWindow(contentRect:.init(x:0,y:0,width:260,height:160),styleMask:.borderless,backing:.buffered,defer:false)
        win.capture = keys.capture
        var escaped = false
        win.key = { _ in escaped = true; return true }
        func press(_ code:Int,_ flags:NSEvent.ModifierFlags = [],_ text:String = "") {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
                windowNumber:win.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,
                isARepeat:false,keyCode:UInt16(code))!
            win.sendEvent(event)
        }
        keys.begin(.bar)
        press(kVK_ANSI_C,.command,"c")
        precondition(keys.recording == .bar && keys.error != nil)
        press(kVK_Space)
        precondition(keys.recording == .bar && keys.active[.bar]?.code == kVK_ANSI_Grave)
        press(kVK_Escape)
        precondition(keys.recording == nil && !escaped)
        keys.begin(.bar)
        press(kVK_ANSI_K,[.command,.shift],"K")
        let custom = HotChord(kVK_ANSI_K,cmdKey | shiftKey,"K")
        precondition(keys.active[.bar] == custom && keys.recording == nil)
        precondition(launch().active[.bar] == custom)
        let conflict = launch(blocked:[custom])
        precondition(conflict.unavailable.contains(.bar) && conflict.active[.bar] == nil)
        keys.begin(.bar)
        precondition(keys.captureRegistered(.focus) && keys.error != nil && keys.active[.bar] == custom)
        precondition(!keys.captureRegistered(.focus))
        keys.bind = { _,_ in false }
        keys.assign(HotChord(kVK_Space,controlKey,"Space"),to:.bar)
        precondition(keys.error != nil && keys.active[.bar] == custom && launch().active[.bar] == custom)
        keys.bind = { _,_ in true }
        keys.assign(nil,to:.backup)
        keys.assign(ShortcutAction.backup.standard,to:.grok)
        let restored = launch()
        precondition(restored.label(.backup) == "Off" && restored.active[.grok] == ShortcutAction.backup.standard)
        restored.reset(.backup)
        precondition(restored.error != nil && restored.active[.backup] == nil)
        restored.reset(.grok)
        restored.reset(.backup)
        restored.reset(.bar)
        precondition(launch().active == original.active)
        print("Passed shortcut recording, migration, conflicts, fallback, disable, persistence and reset.")
    }

    @MainActor static func checkShelfDrag() {
        let suite = "SightbarDrag-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let model = GuestList(defaults:defaults,apps:[])
        let library = WidgetLibrary(defaults:defaults)
        let focus = Widget.app(library.focus.id)
        library.toggle(focus)
        let menu = library.persistent
        var clicks = [ShelfStop]()
        let shelf = Shelf(model:model,library:library,meters:Instruments(),launch:{ _,_ in },
                          widget:{ _ in },activate:{ clicks.append($0) },permission:{},back:{},hint:{ _ in })
        let window = LauncherWindow(contentRect:NSRect(x:0,y:0,width:Shelf.width(model,library),height:44),
                                    styleMask:.borderless,backing:.buffered,defer:false)
        let view = NSHostingView(rootView:shelf)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        RunLoop.main.run(until:Date().addingTimeInterval(0.05))
        func mouse(_ type:NSEvent.EventType,_ x:CGFloat,_ y:CGFloat = 22) {
            window.sendEvent(NSEvent.mouseEvent(with:type,location:NSPoint(x:x,y:y),modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,
                context:nil,eventNumber:0,clickCount:1,pressure:1)!)
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:Date().addingTimeInterval(0.02))
        }
        func x(_ item:Widget) -> CGFloat {
            let row = library.layout(available:model.available)
            return row.width/2 + row.offset(item)
        }
        let arrow = x(focus) + focus.width/2 - 12
        mouse(.leftMouseDown,arrow)
        mouse(.leftMouseUp,arrow)
        precondition(clicks == [ShelfStop(widget:focus,menu:true)])
        mouse(.leftMouseDown,arrow)
        mouse(.leftMouseDragged,arrow-12)
        mouse(.leftMouseDragged,x(.fans)-5)
        precondition(library.pinned == [.fans,.sound,focus])
        mouse(.leftMouseUp,x(.fans)-5)
        precondition(library.pinned == [focus,.fans,.sound] && library.persistent == menu)
        precondition(WidgetLibrary(defaults:defaults).pinned == library.pinned)
        mouse(.leftMouseDown,x(focus))
        mouse(.leftMouseDragged,x(.sound))
        mouse(.leftMouseUp,x(.sound))
        precondition(library.pinned == [.fans,.sound,focus])
        mouse(.leftMouseDown,x(.fans))
        mouse(.leftMouseDragged,x(.fans)+10)
        mouse(.leftMouseUp,x(.fans)+10)
        mouse(.leftMouseDown,x(.fans))
        mouse(.leftMouseDragged,x(focus))
        mouse(.leftMouseDragged,x(focus),-20)
        mouse(.leftMouseUp,x(focus),-20)
        precondition(library.pinned == [.fans,.sound,focus] && clicks.count == 1)
        mouse(.leftMouseDown,x(.fans))
        mouse(.leftMouseUp,x(.fans))
        precondition(clicks.last == ShelfStop(widget:.fans))
        print("Passed active bar clicks, bidirectional dragging and independent saved order.")
    }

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

    @MainActor static func checkReadingHelp() {
        for metric in Recipe.macTemplates.flatMap(\.readings) {
            precondition(metric.explanation(value:metric.sample.text)?.isEmpty == false)
        }
        precondition(Recipe.Reading.wifiSNR.explanation(value:"37 dB")?.contains("37 dB") == true)
        precondition(Recipe.Reading.wifiNoise.explanation(value:"—")?.contains("hasn’t reported") == true)
        precondition(Recipe.Reading.wifiSignal.explanation(value:"Off")?.contains("off") == true)
        precondition(Recipe.Reading.wifiSignal.explanation(value:"No link")?.contains("Join") == true)
        precondition(Recipe.Reading.whisper.explanation(value:"private") == nil)
        for metric in Recipe.wifi.readings {
            let unavailable = ReadingValue(wifi:nil,reading:metric)
            precondition(metric.tooltip(for:unavailable) == metric.explanation(value:"—"))
            if metric == .wifiRate {
                precondition(metric.wifiGuide.isEmpty && metric.tooltip(for:metric.sample)?.contains("866") == true)
                continue
            }
            for n in -127...127 {
                precondition(metric.wifiGuide.filter { $0.range.contains(n) }.count == 1)
            }
        }
        func checkRange(_ metric:Recipe.Reading,_ signal:Int,_ noise:Int,_ label:String) {
            let link = WiFiLink(powered:true,rssi:signal,noise:noise)
            let value = ReadingValue(wifi:link,reading:metric)
            let lines = metric.tooltip(for:value)?.split(separator:"\n").filter { $0.hasPrefix("✓ ") } ?? []
            precondition(lines.count == 1 && lines[0].hasPrefix("✓ " + label + " · "))
        }
        for (noise,label) in [(-90,"Quiet"),(-89,"Moderate"),(-81,"Moderate"),(-80,"Noisy")] {
            checkRange(.wifiNoise,-60,noise,label)
        }
        for (gap,label) in [(25,"Good for calls"),(24,"OK for browsing"),(20,"OK for browsing"),(19,"May cut out")] {
            checkRange(.wifiSNR,-90 + gap,-90,label)
        }
        var selection:Recipe.Reading?
        var closed = false
        let binding = Binding<Recipe.Reading?>(get:{ selection },set:{ selection = $0 })
        let panel = VStack {
            ForEach(Recipe.wifi.readings,id:\.self) { metric in
                ReadingInfoButton(metric:metric,selection:binding,text:metric.tooltip(for:metric.sample)!)
            }
        }.widgetCard(dismissInfo:{
            guard selection != nil else { return false }
            selection = nil
            return true
        })
        let window = LauncherWindow(contentRect:NSRect(x:0,y:0,width:354,height:180),styleMask:.borderless,backing:.buffered,defer:false)
        window.key = { event in
            guard event.keyCode == kVK_Escape else { return false }
            closed = true
            return true
        }
        let host = NSHostingView(rootView:panel)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func press(_ code:Int,_ flags:NSEvent.ModifierFlags = []) {
            window.sendEvent(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,
                windowNumber:window.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",
                isARepeat:false,keyCode:UInt16(code))!)
        }
        for metric in Recipe.wifi.readings {
            press(kVK_Tab)
            press(kVK_Return)
            precondition(selection == metric)
        }
        press(kVK_Tab,.shift)
        press(kVK_Space)
        precondition(selection == .wifiSNR)
        press(kVK_Space)
        precondition(selection == nil)
        press(kVK_Return)
        press(kVK_Escape)
        precondition(selection == nil && !closed)
        press(kVK_Escape)
        precondition(closed)
        print("Passed reading explanations, Wi-Fi states, keyboard navigation and dismissal.")
    }

    @MainActor static func checkWidgetAccess() throws {
        let suite = "WidgetReview-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let id = UUID()
        let restricted = SavedWidget(id:id,design:.processors,grants:[Recipe.Reading.cpu.accessKey])
        var styled = Recipe.processors
        styled.title = "Machine load"
        styled.tint = .pink
        precondition(StudioModel().accessForSave(styled,current:restricted) == [Recipe.Reading.cpu.accessKey])
        precondition(SavedWidget(id:id,design:.processors,grants:[]).retainedAccess(for:styled) == [])
        styled.readings = [.gpu]
        precondition(restricted.retainedAccess(for:styled) == [])
        styled.actions = [.mute]
        precondition(restricted.retainedAccess(for:styled) == nil)
        precondition(restricted.retainedAccess(for:.wifi) == nil)
        let blocked = MenuAccessReport(trusted:false,finderMenu:false,fan:.unchecked)
        let missing = MenuAccessReport(trusted:true,finderMenu:true,fan:.unavailable)
        let ready = MenuAccessReport(trusted:true,finderMenu:true,fan:.ready)
        precondition(blocked.title != ready.title && missing.title == ready.title)
        precondition(ready.details != missing.details && !missing.details.contains("remove"))
        let legacy = SavedWidget(id:id,design:.whisper)
        defaults.set(try JSONEncoder().encode([legacy]),forKey:"designs")
        let bar = WidgetLibrary(defaults:defaults)
        let item = Widget.custom(id)
        precondition(bar.design(id) == .whisper && bar.hasMenu(item))
        bar.install(.whisper,id:id,pin:true,grants:[Recipe.Reading.whisper.accessKey])
        precondition(bar.design(id)?.actions == [] && !bar.hasMenu(item))
        let review = WidgetAccessReview(.whisper,current:bar.record(id))
        review.alert.layout()
        precondition(review.alert.accessoryView!.frame.height > 30)
        precondition(review.selected == [Recipe.Reading.whisper.accessKey])
        review.choices[1].1.performClick(nil)
        precondition(review.selected == Recipe.whisper.permissions)
        review.choices[0].1.performClick(nil)
        precondition(review.selected.isEmpty)
        bar.install(.whisper,id:id,pin:true,grants:[Recipe.Action.copyNote.accessKey])
        precondition(bar.design(id) == nil && !bar.hasMenu(item) && bar.record(id)?.design == .whisper)
        let copy = WidgetLibrary(defaults:defaults)
        precondition(copy.design(id) == nil && copy.pinned.contains(item) && copy.title(item) == "Whisper Notes")
        let recipe = Recipe(title:"Queue",tint:.sky,readings:[.feed,.download],actions:[.openApp],warnBelow:0,symbol:"hammer.fill")
        let parsed = try Recipe.parse(recipe.json)
        precondition(parsed == recipe && SavedWidget(id:id,design:recipe).active?.readings == [.download])
        precondition(SavedWidget(id:id,design:recipe).active?.actions == [])
        for symbol in Recipe.symbols { precondition(NSImage(systemSymbolName:symbol,accessibilityDescription:nil) != nil) }
        var json = try JSONSerialization.jsonObject(with:recipe.json) as! [String:Any]
        for (field,value) in ["symbol":"not.a.symbol","appID":"org.example","path":"value.json","grants":"all"] {
            var bad = json
            bad[field] = value
            precondition((try? Recipe.parse(JSONSerialization.data(withJSONObject:bad))) == nil)
        }
        json["symbol"] = NSNull()
        precondition((try? Recipe.parse(JSONSerialization.data(withJSONObject:json))) == nil)
        bar.install(recipe,id:id,pin:true,grants:recipe.permissions)
        bar.bind("org.example",to:id)
        precondition(bar.binding(id) == "org.example" && bar.network.started != nil)
        let persisted = WidgetLibrary(defaults:defaults)
        precondition(persisted.binding(id) == "org.example" && persisted.record(id)?.design.json == recipe.json)
        bar.install(recipe,id:id,pin:true,grants:[Recipe.Reading.feed.accessKey])
        precondition(bar.network.started == nil && bar.binding(id) == nil && bar.record(id)?.appID == nil)
        precondition(bar.design(id)?.readings == [.feed] && bar.design(id)?.actions == [])
        bar.install(recipe,id:id,pin:true,grants:[])
        precondition(bar.design(id) == nil && bar.icon(item) == "lock.fill")
        let reader = Readings(meters:Instruments(),library:bar)
        for reading in Recipe.Reading.allCases {
            precondition(reader.value(reading,now:Date(),preview:true).text == reading.sample.text)
        }
        // macOS normally returns /var/... here. Use the physical path because
        // the feed reader deliberately refuses symlinks in any component.
        let temp = realpath(FileManager.default.temporaryDirectory.path,nil)!
        defer { free(temp) }
        let folder = URL(fileURLWithPath:String(cString:temp)).appendingPathComponent(suite)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let url = folder.appendingPathComponent("value.json")
        precondition(WidgetFeed.read(url) == nil && WidgetFeed.read(folder) == nil)
        try Data(#"{"value":"3 ready"}"#.utf8).write(to:url,options:.atomic)
        precondition(WidgetFeed.read(url)?.value == "3 ready")
        let link = folder.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:url)
        precondition(WidgetFeed.read(link) == nil)
        for value in ["","a\nb"," too long ",String(repeating:"a",count:33)] {
            try JSONEncoder().encode(["value":value]).write(to:url,options:.atomic)
            precondition(WidgetFeed.read(url) == nil)
        }
        try Data(#"{"value":"a","other":"b"}"#.utf8).write(to:url,options:.atomic)
        precondition(WidgetFeed.read(url) == nil)
        try (Data(#"{"value":"abc"}"#.utf8) + Data(repeating:32,count:1025)).write(to:url,options:.atomic)
        precondition(WidgetFeed.read(url) == nil)
        print("Passed legacy access, partial grants, paused shortcuts, binding isolation, preview samples and local feeds.")
    }

    @MainActor static func checkReleases() throws {
        let data = Data("""
        [
          {"tag_name":"v0.13.0-beta.10","draft":false,"prerelease":true},
          {"tag_name":"v0.13.0-beta.2","draft":false,"prerelease":true},
          {"tag_name":"v0.12.10","draft":false,"prerelease":false},
          {"tag_name":"v9.0.0","draft":true,"prerelease":false},
          {"tag_name":"v9.0.0/foo","draft":false,"prerelease":false},
          {"tag_name":"v0.12.9","draft":false,"prerelease":false}
        ]
        """.utf8)
        let stable = try PublicRelease.latest(data,installed:"0.12.9",includeBetas:false)
        let beta = try PublicRelease.latest(data,installed:"0.12.9",includeBetas:true)
        let same = try PublicRelease.latest(data,installed:"0.12.10",includeBetas:false)
        let newer = try PublicRelease.latest(data,installed:"0.13.0",includeBetas:true)
        precondition(stable == "v0.12.10" && beta == "v0.13.0-beta.10" && same == nil && newer == nil)
        let betaOne = ReleaseVersion.installed(["CFBundleShortVersionString":"0.14.0","SightbarBeta":1])
        let final = ReleaseVersion.installed(["CFBundleShortVersionString":"0.14.0"])
        precondition(betaOne == "0.14.0-beta.1" && final == "0.14.0")
        precondition(ReleaseVersion.installed(["CFBundleShortVersionString":"0.14.0","SightbarBeta":-1]).isEmpty)
        let preview = Data(#"[{"tag_name":"v0.14.0-beta.2","draft":false,"prerelease":true}]"#.utf8)
        let publicBuild = Data(#"[{"tag_name":"v0.14.0","draft":false,"prerelease":false}]"#.utf8)
        let next = try PublicRelease.latest(preview,installed:betaOne,includeBetas:true)
        let upgrade = try PublicRelease.latest(publicBuild,installed:next!,includeBetas:false)
        let earlier = try PublicRelease.latest(preview,installed:final,includeBetas:true)
        precondition(next == "v0.14.0-beta.2" && upgrade == "v0.14.0" && earlier == nil)
        let suite = "Updates-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set(next,forKey:"availableRelease")
        precondition(ReleaseChecker(defaults:defaults,installed:betaOne).available == next)
        precondition(ReleaseChecker(defaults:defaults,installed:"0.13.0").available == nil)
        defaults.set(false,forKey:"betaReleases")
        precondition(ReleaseChecker(defaults:defaults,installed:betaOne).available == nil)
        defaults.set("v0.12.10",forKey:"availableRelease")
        let checker = ReleaseChecker(defaults:defaults,installed:"0.12.1")
        let now = Date()
        precondition(!checker.due(now) && checker.available == "v0.12.10")
        defaults.set(true,forKey:"dailyReleaseCheck")
        precondition(checker.due(now))
        defaults.set(now,forKey:"lastReleaseCheck")
        precondition(!checker.due(now.addingTimeInterval(86399)) && checker.due(now.addingTimeInterval(86400)))
        precondition(ReleaseChecker(defaults:defaults,installed:"0.12.10").available == nil)
        print("Passed version ordering, channels, ignored drafts and daily update preferences.")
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
        checkGlobalShortcuts()
        try checkWidgetAccess()
        try checkReleases()
        checkPanelKeys()
        checkShelfDrag()
        checkReadingHelp()
        try checkCanvas()
        checkWidgets()
        try! checkTower()
        try! checkRoster()
        let suite = "SightbarTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        try checkNetwork()
        try checkMacWidgets()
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
        precondition(design == .whisper && WidgetTools.guide.contains("copyNote"))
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
        let item = bar.install(.whisper,id:nil,pin:true,grants:Recipe.whisper.permissions)!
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

    @MainActor static func checkMacWidgets() throws {
        let suite = "SightbarMacTests-" + UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let library = WidgetLibrary(defaults:prefs,entries:[])
        let meters = Instruments()
        let reader = Readings(meters:meters,library:library)
        for (name,design) in zip(["Network","Bluetooth","Processors","WiFi"],Recipe.macTemplates) {
            let file = try WidgetTools.load(URL(fileURLWithPath:"Examples/"+name+".json"))
            precondition(file == design)
            for metric in design.readings {
                precondition(reader.value(metric,now:.now,preview:true).text != "—")
            }
        }
        precondition(library.metrics.selected.isEmpty && library.bluetooth.report == nil)
        precondition(reader.value(.btConnected,now:.now).text == "Disabled")
        let start = CPUTicks(user:.max,system:2,idle:2,nice:0)
        precondition(start.usage(since:start) == nil)
        precondition(CPUTicks(user:0,system:3,idle:8,nice:0).usage(since:start) == 25)
        precondition(GPUUsage.percent(37.7) == 38 && GPUUsage.percent(0) == 0)
        precondition(GPUUsage.percent(.nan) == nil && GPUUsage.percent(101) == nil)
        let link = WiFiLink(powered:true,rssi:-65,noise:-92,rate:866.7)
        precondition(link.text(.wifiSNR) == "27 dB" && link.text(.wifiRate) == "867 Mbps")
        precondition(link.text(.wifiSignal) == "-65 dBm" && link.text(.wifiNoise) == "-92 dBm")
        for (rssi,expected) in [(-55,WiFiStrength.excellent),(-56,.good),(-67,.good),(-68,.fair),(-74,.fair),(-75,.weak)] {
            let value = ReadingValue(wifi:WiFiLink(powered:true,rssi:rssi),reading:.wifiSignal)
            precondition(value.strength == expected && value.badgeText == expected.rawValue)
            precondition(Recipe.Reading.wifiSignal.tooltip(for:value)?.contains("✓ " + expected.rawValue) == true)
            precondition(value.detailText == expected.rawValue + " · " + String(rssi) + " dBm")
        }
        precondition(Recipe.Reading.wifiSignal.sample.badgeText == "Excellent")
        precondition(ReadingValue(wifi:nil,reading:.wifiSignal).badgeText == "—")
        let off = WiFiLink(powered:false,rssi:-65,noise:-92,rate:144)
        precondition(off.text(.wifiSignal) == "Off" && off.margin == nil && off.rate == nil)
        let missing = WiFiLink(powered:true,rssi:0,noise:-92,rate:144)
        precondition(off.strength == nil && ReadingValue(wifi:off,reading:.wifiSignal).badgeText == "Off")
        precondition(missing.strength == nil && ReadingValue(wifi:missing,reading:.wifiSignal).badgeText == "No link")
        precondition(missing.signal == nil && missing.noise == nil && missing.rate == nil)
        precondition(WiFiLink(powered:true,rssi:-45,noise:0,rate:.nan).margin == nil)
        let id = UUID()
        let item = library.install(.processors,id:id,pin:false,grants:Recipe.processors.permissions)!
        precondition(library.metrics.selected.isEmpty)
        library.showing = item
        precondition(library.metrics.selected == [.cpu,.gpu] && library.network.started == nil)
        let badge = MenuReading.make(item,library:library,meters:meters)
        precondition(badge.text.hasPrefix("CPU ") && badge.second?.hasPrefix("GPU ") == true)
        library.showing = nil
        precondition(library.metrics.selected.isEmpty)
        library.toggle(item,inMenu:true)
        precondition(library.metrics.selected == [.cpu,.gpu])
        library.install(.processors,id:id,pin:false,grants:[Recipe.Reading.cpu.accessKey])
        precondition(library.metrics.selected == [.cpu] && library.design(id)?.pairedLoad == false)
        library.install(.wifi,id:id,pin:true,grants:[Recipe.Reading.wifiSignal.accessKey])
        precondition(library.metrics.selected == [.wifiSignal] && library.network.started == nil)
        library.install(.wifi,id:id,pin:true,grants:[])
        precondition(library.metrics.selected.isEmpty && library.design(id) == nil)
        library.remove(id)
        precondition(library.metrics.wifi == nil && library.metrics.history.isEmpty)
        print("Passed CPU deltas, GPU bounds, Wi-Fi telemetry, Bluetooth access, Mac templates and per-reading lifecycle.")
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
        let item = library.install(design,id:nil,pin:false,grants:design.permissions)!
        precondition(library.network.started == nil)
        library.showing = item
        let start = library.network.started
        precondition(start != nil)
        library.toggle(item)
        library.showing = nil
        precondition(library.network.started == start)
        guard case .custom(let id) = item else { fatalError() }
        library.install(.starters[0],id:id,pin:true,grants:Recipe.starters[0].permissions)
        precondition(library.network.started == nil)
        let activity = try WidgetTools.load(URL(fileURLWithPath:"Examples/Canvas/NetworkActivity.json"))
        precondition(activity.canvas?.networkHistory == true)
        var invalid = activity
        invalid.readings = [.session]
        precondition(!invalid.valid)
        library.install(activity,id:id,pin:true,grants:activity.permissions.subtracting([Recipe.runScript]))
        precondition(library.network.started == nil)
        library.install(activity,id:id,pin:true,grants:[Recipe.runScript,"read.download"])
        precondition(library.network.historyDirections == [.download])
        library.install(activity,id:id,pin:true,grants:activity.permissions)
        precondition(library.network.historyDirections == [.download,.upload])
        library.toggle(item)
        precondition(library.network.started == nil && library.network.historyDirections.isEmpty)

        sample = ["en0":Traffic()]
        meter.setActive(true,history:[.download,.upload],now:time(60))
        for i in 1...70 {
            sample = ["en0":Traffic(down:UInt64(i)*125_000,up:UInt64(i)*250_000)]
            meter.tick(visible:false,now:time(Double(i+60)))
        }
        let rates = meter.history(for:activity.readings)
        precondition(rates.count == 61 && rates.first == [time(70).timeIntervalSince1970,1,2])
        precondition(meter.history(for:[.download]).last == [time(130).timeIntervalSince1970,1,nil])
        precondition(meter.history(for:[.upload]).last == [time(130).timeIntervalSince1970,nil,2])
        precondition(meter.history(for:[.session]).isEmpty)
        meter.tick(visible:true,now:time(130.25))
        precondition(meter.history(for:activity.readings).count == 61)
        meter.setActive(true,history:[.upload])
        precondition(meter.history(for:[.download]).isEmpty && meter.history(for:[.upload]).count == 61)
        meter.setActive(true,history:[.download,.upload])
        precondition(meter.history(for:[.download]).isEmpty)
        sample = nil
        meter.tick(visible:false,now:time(131))
        precondition(meter.history(for:[.upload]).count == 60)
        sample = ["en0":Traffic()]
        meter.tick(visible:false,now:time(132))
        meter.tick(visible:false,now:time(133))
        precondition(meter.history(for:[.download]) == [[time(133).timeIntervalSince1970,0,nil]])
        meter.tick(visible:false,now:time(200))
        precondition(meter.history(for:activity.readings).isEmpty)
        meter.tick(visible:false,now:time(201))
        precondition(meter.history(for:activity.readings).count == 1)
        meter.setActive(true)
        precondition(meter.history(for:activity.readings).isEmpty)
        meter.setActive(false,now:time(202))
        print("Passed network totals, rates, history, direction grants, resets, missing samples, rollover, persistence and pin lifecycle.")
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
        let pinned = library.install(sample,id:nil,pin:true,grants:sample.permissions)!
        guard case .custom(let id) = pinned else { fatalError() }
        precondition(library.pinned == original + [pinned])
        let newer = Recipe.starters[1]
        precondition(library.install(newer,id:id,pin:true,grants:newer.permissions) == pinned)
        let copy = WidgetLibrary(defaults:defaults)
        precondition(copy.saved.count == 1 && copy.design(id) == newer && copy.pinned == original + [pinned])
        let layouts = WidgetLibrary(defaults:defaults)
        for _ in 0..<12 { precondition(layouts.install(.network,id:nil,pin:true,grants:Recipe.network.permissions) != nil) }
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
        precondition(report.connectedCount == 1 && report.deviceSummary == "1 device")
        precondition(BluetoothReport(powered:false,devices:[]).deviceSummary == "BT off")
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
        let net = library.install(.network,id:nil,pin:false,grants:Recipe.network.permissions)!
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
