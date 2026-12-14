import SwiftUI
import Carbon.HIToolbox

// Launch inside a throwaway app bundle to exercise the actual sandboxed
// service, never an in-process interpreter or the user's running application.
@main @MainActor struct ScriptChecks {
    static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let suite = "SightbarScript-" + UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        prefs.set([String](),forKey:"widgetPins")
        prefs.set([String](),forKey:"integrations")
        let library = WidgetLibrary(defaults:prefs,entries:[])
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let studio = StudioModel()
        let koi = try WidgetTools.load(URL(fileURLWithPath:"Examples/Canvas/Koi.json"))
        let pixels = try WidgetTools.load(URL(fileURLWithPath:"Examples/Canvas/Pixel.json"))
        let id = UUID()
        for design in [koi,pixels] {
            precondition(StudioModel.canvases.contains(design))
            studio.start()
            studio.copyForAgent(to:board)
            studio.updateReply(String(decoding:design.json,as:UTF8.self))
            studio.previewReply()
            precondition(studio.design == design && !studio.error)
            let access = WidgetAccessReview(design,current:nil)
            precondition(!access.selected.contains(Recipe.runScript))
            precondition(!access.selected.contains(Recipe.storeScript))
            precondition(!access.selected.contains(Recipe.themeScript))
            for (key,button) in access.choices where [Recipe.storeScript,Recipe.themeScript].contains(key) {
                button.state = .on
            }
            precondition(access.selected.isDisjoint(with:[Recipe.storeScript,Recipe.themeScript]))
            precondition(access.alert.buttons.first?.title == "Save paused")
            let dependent = access.choices.filter { [Recipe.storeScript,Recipe.themeScript].contains($0.0) }
            precondition(!dependent.isEmpty && dependent.allSatisfy { !$0.1.isEnabled })
            let runBox = access.choices.first { $0.0 == Recipe.runScript }!.1
            runBox.performClick(nil)
            precondition(access.selected.contains(Recipe.runScript) && dependent.allSatisfy { $0.1.isEnabled })
            runBox.performClick(nil)
            precondition(dependent.allSatisfy { !$0.1.isEnabled && $0.1.state == .off })
            let paused = SavedWidget(id:id,design:design,grants:access.selected)
            precondition(paused.active == nil)
            precondition((try? WidgetTools.renderSample(design)) == nil)
            let png = try WidgetTools.renderSample(design,runScript:true)
            precondition(png.count > 5000)
        }
        studio.copySample(nil,to:board)
        precondition(studio.error && studio.message?.contains("Run sample") == true && board.string(forType:.string) != nil)
        studio.editCode()
        let jsonDraft = studio.replyText
        studio.pasteDesign(from:board)
        precondition(!studio.acceptsWidgetPaste && studio.replyText == jsonDraft)
        studio.start(design:.scriptStarter)
        let title = studio.design.title
        studio.design.title = ""
        studio.editScript()
        precondition(!studio.editingScript)
        studio.design.title = title
        studio.editScript()
        precondition(studio.editingScript && studio.replyText.contains("panel.text"))
        studio.updateReply("badge.text('Hello',10,17);\npanel.text('Welcome',20,30)")
        studio.pasteDesign(from:board)
        precondition(!studio.acceptsWidgetPaste && studio.replyText.hasPrefix("badge.text"))
        studio.previewReply()
        precondition(studio.design.canvas?.script?.count == 2 && !studio.editingScript)
        let firstFrame = try DrawingService.shared.still(source:studio.design.canvas!.script!.joined(separator:"\n"),
            input:ScriptInput(studio.design.canvas!,tint:.sky,inputs:[:],preview:true,reduced:true))
        studio.copySample(firstFrame,to:board)
        precondition(board.data(forType:.png) != nil)
        let granted = SavedWidget(id:id,design:koi,grants:[Recipe.runScript,"read.download"])
        precondition(granted.active?.readings == [.download])
        precondition(granted.retainedAccess(for:pixels) == nil)
        precondition(SavedWidget(id:id,design:pixels,grants:[Recipe.runScript]).active == pixels)
        print("Passed real XPC drawing, structure, script opt-in and partial access.")

        let activity = try WidgetTools.load(URL(fileURLWithPath:"Examples/Canvas/NetworkActivity.json"))
        precondition(StudioModel.canvases.contains(activity))
        let chart = activity.canvas!
        let samples:[[Double?]] = (0...60).map { [Double($0),Double($0),nil] }
        let values = chart.inputs([.download:Recipe.Reading.download.sample],feed:nil,preview:false)
        let sampleInput = ScriptInput(chart,tint:.sky,inputs:values,preview:true,reduced:true,networkHistory:samples)
        precondition(sampleInput.networkHistory == [])
        let plain = ScriptInput(koi.canvas!,tint:.sky,inputs:values,preview:false,reduced:true,networkHistory:samples)
        precondition(plain.networkHistory == nil)
        var chartInput = ScriptInput(chart,tint:.sky,inputs:values,preview:false,reduced:false,networkHistory:samples)
        let source = chart.script!.joined(separator:"\n")
        for mode in ["both","download","upload"] {
            chartInput.event = ScriptEvent(type:"button",id:mode)
            chartInput.pointer = ScriptEvent(type:"hover",x:200,y:120)
            let frame = try DrawingService.shared.still(source:source,input:chartInput)
            precondition(frame.controls.count == 3 && !frame.state.contains("history"))
        }
        let denied = ScriptInput(chart,tint:.sky,inputs:[:],preview:false,reduced:true)
        _ = try DrawingService.shared.still(source:source,input:denied)
        print("Passed Network activity replay, partial access, empty inputs and preview isolation.")

        let program = pixels.canvas!
        let input = ScriptInput(program,tint:pixels.tint,inputs:[:],preview:true,reduced:true)
        func run(_ body:String) throws -> ScriptFrame {
            try DrawingService.shared.still(source:body,input:input)
        }
        func reject(_ body:String,_ reason:String) {
            do { _ = try run(body); preconditionFailure("Bad frame accepted") }
            catch { precondition(error.localizedDescription.contains(reason),error.localizedDescription) }
        }
        reject("panel.circle(0, 0, -2, 'sky')","Invalid drawing")
        reject("panel.restore()","Invalid drawing")
        reject("button('outside','Too wide',10,2,320,25)","inside")
        reject("panel.rect(","Syntax")
        reject("state.history = 'x'.repeat(17000)","16 KiB")
        reject("for (let i=0;i<800;i++) badge.text('x',1,2)","768")
        reject("while (true) {}","too long")
        reject("state.toJSON = () => []","JSON objects")
        reject("memory.toJSON = () => 42","JSON objects")
        precondition(!ScriptFrame.validObject("{bad",limit:8192))
        var live = ScriptInput(koi.canvas!,tint:.sky,inputs:[:],preview:false,reduced:true)
        precondition(!live.backdrop)
        _ = try DrawingService.shared.still(source:"bar.restore()",input:live)
        live = ScriptInput(koi.canvas!,tint:.sky,inputs:[:],preview:false,reduced:true,allowBackdrop:true)
        precondition(live.backdrop)
        precondition((try? DrawingService.shared.still(source:"bar.restore()",input:live)) == nil)
        let escaped = try run(#"state.value='\\'.repeat(8100); memory.value='"'.repeat(4000)"#)
        var next = input
        next.state = escaped.state
        next.memory = escaped.memory
        let roundTrip = try DrawingService.shared.still(source:"void 0",input:next)
        precondition(roundTrip.state == escaped.state && roundTrip.memory == escaped.memory)
        let adjustable = try run("slider('strength','Strength',0,0,140,0.7)")
        precondition(adjustable.controls.first?.value == 0.7)
        let fresh = try run("state.frame = (state.frame || 0) + 1")
        precondition(fresh.state == #"{"frame":1}"#)
        var literal = input
        literal.labels["feed"] = "A 'quoted' label with a }"
        let label = try DrawingService.shared.still(source:"state.value=labels.feed",input:literal)
        let text = try JSONDecoder().decode([String:String].self,from:Data(label.state.utf8))
        precondition(text["value"] == literal.labels["feed"])
        print("Passed malformed frames, interpreter deadline, recovery and literal data handling.")

        func until(_ message:String,_ done:()->Bool) async throws {
            for _ in 0..<150 {
                if done() { return }
                try await Task.sleep(for:.milliseconds(15))
            }
            throw StudioError(message)
        }
        library.install(pixels,id:id,pin:true,grants:pixels.permissions)
        let session = library.canvasSession(id), player = session.player
        let view = ScriptSurface(program:program,tint:pixels.tint,badge:false,preview:false,visible:true,inputs:[:],player:player).widgetCard()
        let host = NSHostingView(rootView:view)
        let window = LauncherWindow(contentRect:NSRect(origin:CGPoint(x:-5000,y:-5000),size:host.fittingSize),
                                    styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        try await until("Missing initial frame") { player.frame?.controls.count == 9 }
        func key(_ code:Int) {
            window.sendEvent(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                windowNumber:window.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",
                isARepeat:false,keyCode:UInt16(code))!)
        }
        try await Task.sleep(for:.milliseconds(120))
        key(kVK_Tab); key(kVK_Tab); key(kVK_Return)
        try await until("Keyboard did not activate coral") { player.frame?.state.contains(#""index":2"#) == true }
        for (type,x) in [("down",10.0),("drag",27.0),("up",44.0)] {
            player.send(ScriptEvent(type:type,x:x,y:10))
        }
        player.send(ScriptEvent(type:"leave"))
        let storage = ScriptPlayer.key(id)
        try await until("Missing fast stroke") { prefs.string(forKey:storage)?.contains(#""grid":"222"#) == true }
        let saved = prefs.string(forKey:storage)
        precondition(!String(decoding:pixels.json,as:UTF8.self).contains(saved!))
        window.orderOut(nil)
        var renamed = pixels
        renamed.title = "My art"
        library.install(renamed,id:id,pin:true,grants:pixels.permissions)
        precondition(prefs.string(forKey:storage) == saved)
        renamed.canvas?.fps = 5
        precondition(library.record(id)?.retainedAccess(for:renamed) == pixels.permissions)
        precondition(WidgetAccessReview(renamed,current:library.record(id)).selected == pixels.permissions)
        library.install(renamed,id:id,pin:true,grants:pixels.permissions)
        library.setIntegrations([.tokens])
        precondition(library.canvasSession(id) === session && prefs.string(forKey:storage) == saved)
        var changed = renamed
        changed.canvas?.script?.append("state.edited=true")
        precondition(library.record(id)?.retainedAccess(for:changed) == nil)
        precondition(!WidgetAccessReview(changed,current:library.record(id)).selected.contains(Recipe.runScript))
        let normal = UUID()
        library.install(.wifi,id:normal,pin:false,grants:Recipe.wifi.permissions)
        let legacy = try JSONDecoder().decode([SavedWidget].self,from:prefs.data(forKey:"designs")!)
        precondition(legacy.map(\.id) == [normal])
        precondition(WidgetLibrary(defaults:prefs,entries:[]).saved == library.saved)
        // Simulate the old app saving a changed library that knows nothing about canvases.
        prefs.set(Data("[]".utf8),forKey:"designs")
        let restored = WidgetLibrary(defaults:prefs,entries:[])
        precondition(restored.saved.map(\.id) == [id] && restored.design(id) == renamed)
        let second = restored.canvasSession(id).player
        let mount = UUID()
        second.attach(mount,program:program,input:input)
        try await until("Saved art did not reload") { second.frame?.memory == saved }
        second.detach(mount,panel:true)
        player.send(.init(type:"button",id:"clear"))
        library.install(pixels,id:id,pin:true,grants:[])
        precondition(library.design(id) == nil && prefs.string(forKey:storage) == nil && player.frame == nil)
        try await Task.sleep(for:.milliseconds(100))
        precondition(prefs.string(forKey:storage) == nil)
        let spare = ScriptPlayer()
        prefs.set("{invalid",forKey:storage)
        spare.connectStorage(prefs,id:id)
        precondition(prefs.string(forKey:storage) == nil)
        spare.attach(mount,program:program,input:input)
        try await until("Missing independent session") { spare.frame != nil }
        precondition(spare.frame?.memory == "{}")
        spare.detach(mount,panel:true)
        print("Passed keyboard, pointer events, saved state, per-widget isolation and revocation.")

        // Close at enqueue, during playback, and once the edit should already be saved.
        for delay in [0,10,150] {
            let token = UUID(), closing = ScriptPlayer()
            let key = ScriptPlayer.key(token)
            closing.connectStorage(prefs,id:token)
            closing.attach(token,program:program,input:input)
            try await until("Missing initial art") { closing.frame != nil }
            closing.send(.init(type:"down",x:10,y:10))
            closing.send(.init(type:"up",x:78,y:10))
            if delay > 0 { try await Task.sleep(for:.milliseconds(delay)) }
            closing.detach(token,panel:true)
            try await until("Lost stroke on close after \(delay) ms") {
                prefs.string(forKey:key)?.contains(#""grid":"11111"#) == true
            }
            closing.attach(token,program:program,input:input)
            closing.send(.init(type:"button",id:"undo"))
            closing.detach(token,panel:true)
            try await until("Lost undo on close") { prefs.string(forKey:key)?.contains(#""grid":"00000"#) == true }
        }
        let tracker = WidgetCanvas(script:[
            "if(event.x!=null) state.trace=(state.trace??'')+event.x+'/'+pointer.x+' ';",
            "if(event.type==='slider')memory.value=event.value;"
        ],height:120)
        let traced = ScriptPlayer()
        traced.connectStorage(prefs,id:mount)
        traced.attach(mount,program:tracker,input:ScriptInput(tracker,tint:.sky,inputs:[:],preview:false,reduced:true))
        for (type,x) in [("down",10.0),("drag",27.0),("up",44.0)] {
            traced.send(.init(type:type,x:x,y:10))
        }
        traced.send(.init(type:"leave"))
        try await until("Pointer moved ahead of its event") { traced.frame?.state.contains("10/10 27/27 44/44") == true }
        for n in 0...100 { traced.send(.init(type:"slider",id:"gain",value:Double(n)/100)) }
        try await until("Missing slider change") { traced.frame?.memory == #"{"value":1}"# }
        traced.detach(mount,panel:true)
        precondition(prefs.string(forKey:ScriptPlayer.key(mount)) == #"{"value":1}"#)
        traced.attach(mount,program:tracker,input:ScriptInput(tracker,tint:.sky,inputs:[:],preview:false,reduced:true))
        traced.send(.init(type:"slider",id:"gain",value:0.25))
        try await until("Missing second slider change") { traced.frame?.memory == #"{"value":0.25}"# }
        traced.send(.init(type:"slider",id:"gain",value:0.5))
        traced.reset(retire:true)
        prefs.removeObject(forKey:ScriptPlayer.key(mount))
        try await Task.sleep(for:.milliseconds(320))
        precondition(prefs.object(forKey:ScriptPlayer.key(mount)) == nil && traced.frame == nil)
        print("Passed immediate close, stroke interpolation, ordered pointer, undo, slider and FPS persistence.")

        var integrated = pixels
        integrated.readings = [.tokens]
        let tokenID = UUID()
        library.install(integrated,id:tokenID,pin:false,grants:integrated.permissions)
        let tokenSession = library.canvasSession(tokenID)
        let key = ScriptPlayer.key(tokenID)
        prefs.set("{}",forKey:key)
        library.setIntegrations([.tokens,.grok])
        precondition(library.canvasSession(tokenID) === tokenSession && prefs.string(forKey:key) != nil)
        library.setIntegrations([.grok])
        precondition(library.canvasSession(tokenID) !== tokenSession && prefs.string(forKey:key) == nil)
        print("Passed legacy library writes and integration-specific resets.")

        let motion = ScriptPlayer(), animation = koi.canvas!
        var animated = ScriptInput(animation,tint:koi.tint,inputs:[:],preview:true,reduced:false)
        motion.attach(mount,program:animation,input:animated)
        try await until("Missing animated frame") { motion.frame != nil }
        let initial = motion.frame?.state
        try await until("Animation did not advance") { motion.frame?.state != initial }
        motion.detach(mount,panel:true)
        let frozen = motion.frame?.state
        try await Task.sleep(for:.milliseconds(180))
        precondition(motion.frame?.state == frozen)
        animated.reduced = true
        motion.attach(mount,program:animation,input:animated)
        try await Task.sleep(for:.milliseconds(180))
        precondition(motion.frame?.state == frozen)
        motion.detach(mount,panel:true)
        let badgeID = UUID()
        // The hosted view follows the Mac's actual SwiftUI Reduce Motion setting.
        // Count redraws separately from movement so we can detect a hidden loop
        // and a fresh frame on reopen even when the fish must stay still.
        var badgeDesign = koi
        badgeDesign.canvas?.script?.append("state.draws=(state.draws??0)+1;state.reduced=reduced;")
        library.install(badgeDesign,id:badgeID,pin:true,grants:[Recipe.runScript])
        library.barVisible = true
        let meters = Instruments(sound:Sound(device:0,level:nil,muted:nil,name:"",canAdjust:false,canMute:false))
        let badge = RecipeContent(library.design(badgeID)!,id:badgeID,badge:true,meters:meters,library:library)
            .frame(width:118,height:34).modifier(Rail())
        let badgeHost = NSHostingView(rootView:badge)
        window.contentView = badgeHost
        window.orderBack(nil)
        let clock = library.canvasSession(badgeID).player
        try await until("Badge did not draw") { clock.frame != nil }
        struct BadgeState:Decodable { let draws:Int, reduced:Bool, t:Double }
        func badgeState() -> BadgeState? {
            guard let frame = clock.frame else { return nil }
            return try? JSONDecoder().decode(BadgeState.self,from:Data(frame.state.utf8))
        }
        guard let visible = badgeState() else { throw StudioError("Missing badge counters") }
        print("Hosted badge Reduce Motion:",visible.reduced)
        if visible.reduced {
            try await Task.sleep(for:.milliseconds(300))
            precondition(badgeState()?.t == 0 && badgeState()?.draws == visible.draws)
        } else {
            try await until("Badge did not animate with motion enabled") { (badgeState()?.t ?? 0) > visible.t }
        }
        window.orderOut(nil)
        library.barVisible = false
        try await Task.sleep(for:.milliseconds(150))
        guard let hidden = badgeState() else { throw StudioError("Badge lost its frame while hidden") }
        try await Task.sleep(for:.milliseconds(300))
        precondition(badgeState()?.draws == hidden.draws)
        library.barVisible = true
        window.orderBack(nil)
        try await until("Badge did not redraw on reopen") { (badgeState()?.draws ?? 0) > hidden.draws }
        if visible.reduced {
            precondition(badgeState()?.t == 0)
        } else {
            try await until("Badge did not resume motion") { (badgeState()?.t ?? 0) > hidden.t }
        }
        window.orderOut(nil)
        library.barVisible = false
        print("Passed animation, hidden panels, real Active bar hide/reopen and Reduce Motion.")
    }
}
