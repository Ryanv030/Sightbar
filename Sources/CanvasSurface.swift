import SwiftUI

// One instance per installed widget. Nothing here is encoded, shared with
// other widgets, exported to an agent or retained after access changes.
@MainActor final class CanvasSession:ObservableObject {
    let player = ScriptPlayer()
    let started = Date()
    let still:Bool
    init(still:Bool = false) { self.still = still }
    @Published private(set) var state:[String:Double] = [:]
    @Published private(set) var samples:[CanvasSample] = []

    func update(_ key:String,value:Double?,in program:WidgetCanvas) {
        guard program.state?[key] != nil, let value, value.isFinite, abs(value) <= 1e15 else { return }
        state[key] = value
    }

    func record(_ sample:CanvasSample) {
        guard sample != samples.last else { return }
        var recent = samples.filter { $0.slot < sample.slot && sample.slot - $0.slot <= 12 }
        recent.append(sample)
        samples = recent
    }

    func reset() {
        player.reset()
        state = [:]
        samples = []
    }
}

struct CanvasSample:Equatable {
    let slot:Int
    let values:[String:Double]
    static func preview(_ sample:Self) -> [Self] {
        (0...12).map { ago in
            let values = sample.values.mapValues { value in
                value + min(9,abs(value)*0.12)*sin(Double(ago)*1.2 + value)*sin(Double(ago)*0.55)
            }
            return Self(slot:sample.slot-ago,values:values)
        }.reversed()
    }
}

private struct DrawLayer {
    let layer:WidgetCanvas.Layer
    let frame:CanvasFrame
    let tint:Color
    func number(_ key:String,_ fallback:Double = 0) -> Double {
        guard let expr = layer[key],let n = frame.evaluate(expr).number else { return fallback }
        return max(-2048,min(2048,n))
    }
    func text(_ key:String) -> String {
        layer[key].map { frame.evaluate($0).text } ?? ""
    }
    func color(_ key:String,_ fallback:Color) -> Color {
        let value = text(key)
        switch value {
        case "tint":return tint
        case "cream":return .cream
        case "dim":return .dim
        case "ink":return .ink
        case "clear":return .clear
        default:
            if let named = Recipe.Tint(rawValue:value) { return named.color }
            if value.first == "#",value.utf8.count == 7,let rgb = Int(value.dropFirst(),radix:16),rgb >= 0 {
                return Color(rgb)
            }
            return fallback
        }
    }
    var visible:Bool { layer["show"] == nil || number("show") != 0 }
    var x:Double { number("x") }
    var y:Double { number("y") }
    var width:Double { max(0,number("width")) }
    var height:Double { max(0,number("height")) }
    var size:Double { min(76,max(8,number("size",13))) }
    var origin:CGPoint { CGPoint(x:x,y:y) }
    var bounds:CGRect { CGRect(x:x,y:y,width:width,height:height) }
    var stroke:StrokeStyle {
        StrokeStyle(lineWidth:min(48,max(0.5,number("stroke",2))),lineCap:.round,lineJoin:.round)
    }

    func draw(_ original:GraphicsContext,samples:[CanvasSample]) {
        guard visible else { return }
        var ctx = original
        ctx.opacity = min(1,max(0,number("opacity",1)))
        let color = color("color",.cream)
        let type = layer["type"]?.literal
        var path = Path()
        switch type {
        case "text","symbol":
            let font = Font.system(size:size,weight:number("weight") >= 700 ? .bold :
                (number("weight") >= 600 ? .semibold : .medium),design:.rounded)
            let item = type == "text" ? Text(verbatim:text("text")) : Text(Image(systemName:text("name")))
            let content = ctx.resolve(item.font(font).monospacedDigit().foregroundColor(color))
            let align = text("align")
            let anchor:UnitPoint = align == "center" ? .center : align == "right" ? .trailing : .leading
            let measured = content.measure(in:CGSize(width:8192,height:100))
            let scale = width > 0 ? min(1,width/max(measured.width,1)) : 1
            ctx.translateBy(x:x,y:y)
            ctx.scaleBy(x:scale,y:scale)
            ctx.draw(content,at:.zero,anchor:anchor)
            return
        case "rect": path = Path(roundedRect:bounds,cornerRadius:min(max(0,number("radius")),min(width,height)/2))
        case "ellipse": path = Path(ellipseIn:bounds)
        case "arc":
            let start = number("start"),delta = max(-360,min(360,number("end") - start))
            guard delta != 0 else { return }
            path.addRelativeArc(center:origin,radius:max(0,number("radius")),startAngle:.degrees(start),delta:.degrees(delta))
        case "path":
            guard case .list(let points) = layer["points"] else { return }
            for i in stride(from:0,to:points.count,by:2) {
                guard let px = frame.evaluate(points[i]).number,let py = frame.evaluate(points[i+1]).number else { return }
                let point = CGPoint(x:x+min(2048,max(-2048,px)),y:y+min(2048,max(-2048,py)))
                if i == 0 { path.move(to:point) } else { path.addLine(to:point) }
            }
            if layer["stroke"] == nil { path.closeSubpath() }
        case "chart":
            let low = layer["min"].flatMap { frame.evaluate($0).number } ?? 0
            guard let high = layer["max"].flatMap({ frame.evaluate($0).number }),
                  high > low,let latest = samples.last?.slot else { return }
            let source = text("source")
            var last:Int?
            for sample in samples {
                guard let value = sample.values[source] else { last = nil; continue }
                let fraction = min(1,max(0,(value-low)/(high-low)))
                let p = CGPoint(x:x+width*(1-Double(latest-sample.slot)/12),y:y+height*(1-fraction))
                if last == sample.slot-1 { path.addLine(to:p) } else { path.move(to:p) }
                if sample.slot == latest {
                    ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(color))
                }
                last = sample.slot
            }
        default:return
        }
        if layer["stroke"] != nil || type == "arc" || type == "chart" {
            ctx.stroke(path,with:.color(color),style:stroke)
        } else if layer["gradient"] != nil {
            let box = path.boundingRect
            guard !box.isEmpty else { return }
            ctx.fill(path,with:.linearGradient(Gradient(colors:[color,self.color("gradient",color)]),
                startPoint:CGPoint(x:box.midX,y:box.minY),endPoint:CGPoint(x:box.midX,y:box.maxY)))
        } else {
            ctx.fill(path,with:.color(color))
        }
    }
}

struct CanvasSurface:View {
    let program:WidgetCanvas
    let tint:Color
    let badge:Bool
    let preview:Bool
    let visible:Bool
    let readings:[Recipe.Reading:ReadingValue]
    let feed:WidgetFeed?
    @ObservedObject var session:CanvasSession
    let explanation:Binding<Recipe.Reading?>?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var previewHelp:Recipe.Reading?

    private var layers:[WidgetCanvas.Layer] { badge ? program.badge : program.panel }
    private var width:CGFloat { badge ? 118 : 320 }
    private var height:CGFloat { badge ? 34 : CGFloat(program.height) }

    var body:some View {
        let inputs = program.inputs(readings,feed:feed,preview:preview)
        let animated = visible && !session.still && !reduced && layers.contains { $0.values.contains(where:\.animated) }
        let charts = (program.badge + program.panel).contains { $0["type"]?.literal == "chart" }
        let state = (program.state ?? [:]).merging(session.state) { _,current in current }
        let samples = session.samples
        // No app I/O or sampling on the animation clock. Only the pure drawing
        // expressions see the frame time. Controls retain real SwiftUI identity.
        TimelineView(.animation(minimumInterval:animated ? 1.0/15 : 5,paused:!animated && !(charts && visible && !preview))) { clock in
            let elapsed = max(0,clock.date.timeIntervalSince(session.started))
            let frame = CanvasFrame(inputs:inputs,state:state,time:animated ? elapsed : 0)
            let sample = CanvasSample(slot:Int(clock.date.timeIntervalSinceReferenceDate/5),values:inputs.compactMapValues(\.number))
            ZStack(alignment:.topLeading) {
                drawing(frame,samples:preview && charts ? CanvasSample.preview(sample) : samples)
                if !badge {
                    ForEach(layers.indices,id:\.self) { i in
                        control(DrawLayer(layer:layers[i],frame:frame,tint:tint))
                    }
                }
            }
            .frame(width:width,height:height,alignment:.topLeading).clipped().contentShape(Rectangle())
            .onChange(of:sample,initial:true) {
                if charts && visible && !preview { session.record(sample) }
            }
        }
        .frame(width:width,height:height)
        if preview,let source = previewHelp,let value = readings[source],let text = source.explanation(value:value.text) {
            ReadingExplanation(metric:source,value:value,text:text)
        }
    }

    private func drawing(_ frame:CanvasFrame,samples:[CanvasSample]) -> some View {
        let artwork = layers
        let accent = tint
        let summary = readings.sorted { $0.key.rawValue < $1.key.rawValue }.map { $0.key.label + " " + $0.value.detailText }
        return Canvas { ctx,_ in
            for layer in artwork {
                let copies:Int
                if case .number(let n) = layer["repeat"],let count = Int(exactly:n),(1...64).contains(count) { copies = count }
                else { copies = 1 }
                for i in 0..<copies {
                    var f = frame
                    f.index = i
                    DrawLayer(layer:layer,frame:f,tint:accent).draw(ctx,samples:samples)
                }
            }
        }.frame(width:width,height:height)
         .allowsHitTesting(false).accessibilityLabel(summary.joined(separator:", "))
    }

    @ViewBuilder private func control(_ item:DrawLayer) -> some View {
        if item.visible {
            if item.layer["type"]?.literal == "button",let key = item.layer["set"]?.literal,let expr = item.layer["value"] {
                Button {
                    session.update(key,value:item.frame.evaluate(expr).number,in:program)
                } label: {
                    Text(verbatim:item.text("text")).font(.system(size:item.size,weight:.semibold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal,4)
                        .frame(width:item.width,height:item.height).foregroundStyle(item.color("color",tint))
                        .background(item.color("background",tint.opacity(0.12)),in:RoundedRectangle(cornerRadius:max(0,item.number("radius",9))))
                        .contentShape(Rectangle())
                }.offset(x:item.x,y:item.y)
            } else if item.layer["type"]?.literal == "info",let source = Recipe.Reading(rawValue:item.text("source")),
                      let value = readings[source],let text = source.tooltip(for:value) {
                ReadingInfoButton(metric:source,selection:explanation ?? $previewHelp,text:text)
                    .offset(x:item.x,y:item.y)
            }
        }
    }
}
