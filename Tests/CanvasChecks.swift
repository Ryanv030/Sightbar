import AppKit
import SwiftUI
import Carbon.HIToolbox

extension Checks {
    @MainActor static func checkCanvas() throws {
        let suite = "SightbarMiniApp-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let library = WidgetLibrary(defaults:defaults,entries:[])
        let studio = StudioModel()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let names = ["Canvas/SignalDial","Canvas/LinkHistory","Canvas/RoomCheck","Canvas/SessionGoals","AgentOrbit","ProjectPulse"]
        let designs = try names.map { try WidgetTools.load(URL(fileURLWithPath:"Examples/" + $0 + ".json")) }
        for design in designs {
            precondition(design.valid && design.canvas != nil)
            let copy = try Recipe.generated("```json\n" + String(decoding:design.json,as:UTF8.self) + "\n```")
            precondition(copy == design)
            studio.start(design:copy)
            precondition(studio.template == nil)
            studio.editCode()
            precondition(studio.editingCode && studio.canPreviewReply)
            studio.previewReply()
            precondition(!studio.error && !studio.editingCode && !studio.awaitingReply && studio.design == design)
            let id = UUID()
            let item = library.install(copy,id:id,pin:true,grants:copy.permissions)
            precondition(item == .custom(id) && library.design(id) == copy)
            precondition(SavedWidget(id:id,design:copy).active == nil)
            let restored = WidgetLibrary(defaults:defaults,entries:[])
            precondition(restored.design(id) == copy)
            precondition(restored.pinned.contains(.custom(id)))
        }
        let example = WidgetCanvas.guide.split(separator:"\n").last!
        let tally = try Recipe.parse(Data(example.utf8))
        let program = tally.canvas!
        let id = UUID()
        library.install(tally,id:id,pin:true,grants:tally.permissions)
        let first = library.canvasSession(id)
        let other = library.canvasSession(UUID())
        let frame = CanvasFrame(inputs:[:],state:program.state!,time:0)
        precondition(frame.evaluate(program.badge[0]["text"]!).text == "Done  0")
        let panel = CanvasSurface(program:program,tint:.lime,badge:false,preview:false,visible:true,
                                  readings:[.clock:Recipe.Reading.clock.sample],feed:nil,session:first,explanation:nil)
            .widgetCard()
        let host = NSHostingView(rootView:panel)
        let window = LauncherWindow(contentRect:NSRect(origin:.zero,size:host.fittingSize),styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func press(_ code:Int) {
            window.sendEvent(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                windowNumber:window.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",
                isARepeat:false,keyCode:UInt16(code))!)
        }
        press(kVK_Tab)
        press(kVK_Return)
        precondition(first.state == ["count":1] && other.state.isEmpty)
        let after = CanvasFrame(inputs:[:],state:library.canvasSession(id).state,time:0)
        precondition(after.evaluate(program.badge[0]["text"]!).text == "Done  1")
        first.update("unknown",value:2,in:program)
        first.update("count",value:.infinity,in:program)
        precondition(first.state == ["count":1])
        for i in 0..<20 { first.record(CanvasSample(slot:i,values:["value":Double(i)])) }
        precondition(first.samples.count == 13 && first.samples.first?.slot == 7)
        first.record(CanvasSample(slot:19,values:[:]))
        precondition(first.samples.count == 13 && first.samples.last?.values.isEmpty == true)
        first.record(CanvasSample(slot:35,values:[:]))
        precondition(first.samples.count == 1)
        library.install(tally,id:id,pin:true,grants:[])
        precondition(library.design(id) == nil && library.canvasSession(id).state.isEmpty && library.canvasSession(id).samples.isEmpty)

        // Revisions and access changes never copy live data or previous approval into JSON.
        guard let physical = realpath(FileManager.default.temporaryDirectory.path,nil) else {
            throw StudioError("Test directory unavailable.")
        }
        defer { free(physical) }
        let file = URL(fileURLWithPath:String(cString:physical)).appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at:file) }
        let run = designs.last!
        try Data(#"{"value":"local","fields":{"passed":9,"failed":0,"project":"local-project-only","other":12,"total":"wrong type"}}"#.utf8).write(to:file)
        guard let feed = WidgetFeed.read(file) else { throw StudioError("Valid structured input was rejected.") }
        let sample:[Recipe.Reading:ReadingValue] = [.feed:Recipe.Reading.feed.sample]
        let inputs = run.canvas!.inputs(sample,feed:feed,preview:false)
        precondition(inputs["feed.passed"]?.number == 9 && inputs["feed.project"]?.text == "local-project-only")
        precondition(inputs["feed.total"] == nil && inputs["feed.other"] == nil)
        precondition(run.canvas!.inputs(sample,feed:feed,preview:true)["feed.passed"]?.number == 34)
        precondition(run.canvas!.inputs([:],feed:feed,preview:false).isEmpty)
        studio.start(design:run)
        studio.copyForAgent(to:board)
        let prompt = board.string(forType:.string)!
        precondition(!prompt.contains("local-project-only") && prompt.contains("feed.passed"))
        for bad in [#"{"value":"ok","fields":{"nested":{}}}"#,#"{"value":"ok","fields":{"not a name":3}}"#,#"{"value":"ok","fields":{"x":true}}"#] {
            try Data(bad.utf8).write(to:file)
            precondition(WidgetFeed.read(file) == nil)
        }

        let base = try JSONSerialization.jsonObject(with:tally.json) as! [String:Any]
        func reject(_ field:String,_ object:Any) throws {
            var root = base
            var canvas = root["canvas"] as! [String:Any]
            canvas[field] = object
            root["canvas"] = canvas
            let data = try JSONSerialization.data(withJSONObject:root)
            precondition((try? Recipe.parse(data)) == nil)
        }
        try reject("version",8)
        try reject("height",6000)
        try reject("script","do something")
        try reject("fields",["extra":1])
        try reject("badge",[["type":"button","x":0,"y":0,"width":60,"height":30,"text":"OK","set":"count","value":1]])
        try reject("panel",[["type":"button","x":0,"y":80,"width":60,"height":30,"text":"OK","set":"count","value":1]])
        let label:[String:Any] = ["type":"text","x":12,"y":20,"text":"Test"]
        for (key,value) in [("text","$battery" as Any),("text","@unknown"),("text",["call","app"]),
                            ("text",["if",1]),("repeat",65),("repeat",-1),("url","remote"),("type","web")] {
            var bad = label
            bad[key] = value
            try reject("panel",[bad])
        }
        try reject("panel",Array(repeating:label,count:81))
        var deep:Any = 1
        for _ in 0..<20 { deep = ["not",deep] as [Any] }
        try reject("panel",[["type":"text","x":0,"y":0,"text":deep]])
        let zero = WidgetExpression.number(0)
        precondition(frame.evaluate(.list([.string("/"),.number(1),zero])) == .missing)
        precondition(frame.evaluate(.list([.string(">"),.string("$wifiSignal"),.number(-67)])) == .missing)
        precondition(frame.evaluate(.list([.string("if"),zero,.string("a"),.string("b")])).text == "b")
        let active = SavedWidget(id:id,design:designs[0],grants:[Recipe.Reading.wifiSignal.accessKey])
        precondition(active.active?.readings == [.wifiSignal])
        precondition(active.retainedAccess(for:designs[1]) == nil)
        print("Passed canvas round trips, Studio, native keyboard input, isolated state, bounded evaluation, permissions and app feeds.")
    }
}
