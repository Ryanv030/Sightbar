import SwiftUI

extension WidgetTools {
    // The CLI can explicitly run one scripted frame. Studio may only copy the
    // already approved sample frame. This renderer never uses live data.
    @MainActor static func renderSample(_ design:Recipe,runScript:Bool = false,captured:ScriptFrame? = nil) throws -> Data {
        _ = NSApplication.shared
        let suite = "Sightbar.Sample." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName:suite) else { throw StudioError("Sample preferences unavailable.") }
        defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set([String](),forKey:"integrations")
        defaults.set([String](),forKey:"widgetPins")
        defaults.set([String](),forKey:"persistentPins")
        let library = WidgetLibrary(defaults:defaults,entries:[])
        let meters = Instruments(sound:Sound(device:0,level:nil,muted:nil,name:"",canAdjust:false,canMute:false))
        let samples = CanvasSession(still:true)
        if let captured { samples.player.still(captured) }
        else if let program = design.canvas,let lines = program.script {
            guard runScript else { throw StudioError("Review the script first. Pass --run-script to run with sample data.") }
            let readings = Dictionary(uniqueKeysWithValues:design.readings.map { ($0,$0.sample) })
            let input = ScriptInput(program,tint:design.tint,inputs:program.inputs(readings,feed:nil,preview:true),preview:true,reduced:true)
            samples.player.still(try DrawingService.shared.still(source:lines.joined(separator:"\n"),input:input))
        }
        let preview = VStack(spacing:10) {
            RecipeContent(design,badge:true,meters:meters,library:library,preview:true,sampleSession:samples)
                .frame(width:118,height:34).modifier(Rail())
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Label(design.title,systemImage:design.icon).font(.system(size:15,weight:.bold,design:.rounded))
                        .lineLimit(1)
                    Spacer()
                    Text("SAMPLE").font(.system(size:10,weight:.bold)).tracking(1).foregroundStyle(Color.dim)
                }
                RecipeContent(design,meters:meters,library:library,preview:true,sampleSession:samples)
            }.frame(width:320).padding(17).modifier(Rail())
        }.buttonStyle(.plain).foregroundStyle(Color.cream).font(.system(size:12,weight:.medium))
            .environment(\.colorScheme,.dark)
        let renderer = ImageRenderer(content:preview)
        renderer.scale = 2
        guard let image = renderer.cgImage,let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])
            else { throw StudioError("Couldn’t render the widget preview.") }
        return data
    }
}
