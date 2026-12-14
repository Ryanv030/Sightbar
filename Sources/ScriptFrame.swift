import SwiftUI

// This is the entire output language of the worker. Decode it as untrusted
// data even when the frame came from a built-in example.
private let invalidDrawing = StudioError("Invalid drawing. Check coordinates, colors and argument order.")

enum ScriptPaint:Decodable {
    case solid(String)
    case linear(CGPoint,CGPoint,[String])
    case radial(CGPoint,Double,[String])

    static func color(_ name:String,_ tint:Color) -> Color {
        switch name {
        case "tint":return tint
        case "ink":return .ink
        case "dim":return .dim
        case "cream":return .cream
        case "clear":return .clear
        default:
            if let shade = Recipe.Tint(rawValue:name) { return shade.color }
            guard name.first == "#", [7,9].contains(name.utf8.count),
                  name.dropFirst().utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
                  let rgb = Int(name.dropFirst().prefix(6),radix:16) else { return .cream }
            let opacity = name.count == 9 ? Int(name.suffix(2),radix:16) ?? 255 : 255
            return Color(rgb).opacity(Double(opacity)/255)
        }
    }

    init(from decoder:Decoder) throws {
        if let value = try? decoder.singleValueContainer().decode(String.self),value.utf8.count <= 12 {
            self = .solid(value)
            return
        }
        var c = try decoder.unkeyedContainer()
        let type = try c.decode(String.self)
        let origin = try c.xy()
        var end = CGPoint.zero, radius:Double = 0
        switch type {
        case "linear":end = try c.xy()
        case "radial":radius = try c.scalar(0.01...2048)
        default:throw invalidDrawing
        }
        var colors:[String] = []
        while !c.isAtEnd {
            let name = try c.decode(String.self)
            guard name.utf8.count <= 12,colors.count < 8 else { throw invalidDrawing }
            colors.append(name)
        }
        guard colors.count >= 2 else { throw invalidDrawing }
        self = type == "linear" ? .linear(origin,end,colors) : .radial(origin,radius,colors)
    }

    func shading(_ tint:Color) -> GraphicsContext.Shading {
        func gradient(_ names:[String]) -> Gradient { Gradient(colors:names.map { Self.color($0,tint) }) }
        switch self {
        case .solid(let name):return .color(Self.color(name,tint))
        case .linear(let start,let end,let colors):
            return .linearGradient(gradient(colors),startPoint:start,endPoint:end)
        case .radial(let center,let radius,let colors):
            return .radialGradient(gradient(colors),center:center,startRadius:0,endRadius:radius)
        }
    }
}

private extension UnkeyedDecodingContainer {
    mutating func scalar(_ range:ClosedRange<Double> = -4096...4096) throws -> Double {
        let value = try decode(Double.self)
        guard value.isFinite,range.contains(value) else { throw invalidDrawing }
        return value
    }
    mutating func xy() throws -> CGPoint { try CGPoint(x:scalar(),y:scalar()) }
    mutating func box() throws -> Path {
        let p = try xy(), w = try scalar(0...2048), h = try scalar(0...2048), r = try scalar(0...2048)
        return Path(roundedRect:CGRect(x:p.x,y:p.y,width:w,height:h),cornerRadius:min(r,min(w,h)/2))
    }
}

private enum ScriptMark:Decodable {
    case shape(Path,ScriptPaint,Double,Double,Int)
    case label(String,CGPoint,Double,String,Double,Double,ScriptPaint,Double)
    case save,restore,transform(CGAffineTransform),clip(Path)

    init(from decoder:Decoder) throws {
        var c = try decoder.unkeyedContainer()
        let op = try c.decode(String.self)
        switch op {
        case "save":self = .save
        case "restore":self = .restore
        case "clip":self = .clip(try c.box())
        case "translate":self = .transform(try CGAffineTransform(translationX:c.scalar(),y:c.scalar()))
        case "scale":self = .transform(try CGAffineTransform(scaleX:c.scalar(-32...32),y:c.scalar(-32...32)))
        case "rotate":self = .transform(try CGAffineTransform(rotationAngle:c.scalar(-1e12...1e12)))
        default:
            let paint = try c.decode(ScriptPaint.self)
            let weight = try c.scalar(0...64), alpha = try c.scalar(0...1)
            var path = Path(), cost = 1
            switch op {
            case "rect":path = try c.box()
            case "ellipse":
                let p = try c.xy(), rx = try c.scalar(0...2048), ry = try c.scalar(0...2048)
                path = Path(ellipseIn:CGRect(x:p.x-rx,y:p.y-ry,width:rx*2,height:ry*2))
            case "arc":
                let p = try c.xy(), r = try c.scalar(0...2048)
                let a = try c.scalar(-1e12...1e12), b = try c.scalar(-1e12...1e12)
                path.addRelativeArc(center:p,radius:r,startAngle:.radians(a.truncatingRemainder(dividingBy:2 * .pi)),
                                    delta:.radians(min(2 * .pi,max(-2 * .pi,b-a))))
            case "path":
                while !c.isAtEnd {
                    cost += 1
                    let cmd = try c.decode(String.self)
                    guard cost <= 513,cmd == "M" || path.currentPoint != nil else { throw invalidDrawing }
                    switch cmd {
                    case "M":path.move(to:try c.xy())
                    case "L":path.addLine(to:try c.xy())
                    case "Q":
                        let cp = try c.xy()
                        path.addQuadCurve(to:try c.xy(),control:cp)
                    case "C":
                        let a = try c.xy(), b = try c.xy()
                        path.addCurve(to:try c.xy(),control1:a,control2:b)
                    case "Z":path.closeSubpath()
                    default:throw invalidDrawing
                    }
                }
            case "text":
                let p = try c.xy(), size = try c.scalar(4...128), align = try c.decode(String.self)
                let bold = try c.scalar(100...900),width = try c.scalar(0...1024),text = try c.decode(String.self)
                guard ["left","center","right"].contains(align),text.utf8.count <= 512,
                      !text.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),c.isAtEnd else { throw invalidDrawing }
                self = .label(text,p,size,align,bold,width,paint,alpha)
                return
            default:throw invalidDrawing
            }
            self = .shape(path,paint,weight,alpha,cost)
        }
        guard c.isAtEnd else { throw invalidDrawing }
    }
}

struct ScriptPicture:Decodable {
    private let marks:[ScriptMark]
    init(from decoder:Decoder) throws {
        var list = try decoder.unkeyedContainer()
        guard (list.count ?? 0) <= 768 else { throw StudioError("Use at most 768 commands per surface.") }
        var result:[ScriptMark] = [], stack:[CGAffineTransform] = []
        var transform = CGAffineTransform.identity, clips = 0, budget = 4096, labels = 0
        while !list.isAtEnd {
            let mark = try list.decode(ScriptMark.self)
            switch mark {
            case .save:
                guard stack.count < 16 else { throw invalidDrawing }
                stack.append(transform)
            case .restore:
                guard let last = stack.popLast() else { throw invalidDrawing }
                transform = last
            case .transform(let delta):
                transform = delta.concatenating(transform)
                let t = transform
                guard max(abs(t.tx),abs(t.ty)) <= 8192,max(abs(t.a),abs(t.b),abs(t.c),abs(t.d)) <= 16,
                      abs(t.a*t.d - t.b*t.c) >= 0.00001 else { throw invalidDrawing }
            case .clip: clips += 1
            case .shape(_,_,_,_,let cost):budget -= cost
            case .label:labels += 1
            }
            guard budget >= 0,clips <= 16,labels <= 64 else { throw StudioError("Reduce path, label or clipping detail.") }
            result.append(mark)
        }
        guard stack.isEmpty else { throw StudioError("Match each save() with restore().") }
        marks = result
    }

    func draw(_ graphics:GraphicsContext,tint:Color) {
        var ctx = graphics, stack:[GraphicsContext] = []
        for mark in marks {
            switch mark {
            case .save:stack.append(ctx)
            case .restore:if let saved = stack.popLast() { ctx = saved }
            case .clip(let box):ctx.clip(to:box)
            case .transform(let delta):ctx.concatenate(delta)
            case .shape(let path,let paint,let stroke,let alpha,_):
                var g = ctx
                g.opacity = alpha
                if stroke == 0 { g.fill(path,with:paint.shading(tint)) }
                else { g.stroke(path,with:paint.shading(tint),style:StrokeStyle(lineWidth:stroke,lineCap:.round,lineJoin:.round)) }
            case .label(let text,let p,let size,let alignment,let bold,let width,let paint,let alpha):
                var g = ctx
                g.opacity = alpha
                let weight:Font.Weight = bold >= 800 ? .heavy : bold >= 700 ? .bold : bold >= 600 ? .semibold : bold >= 500 ? .medium : .regular
                var item = g.resolve(Text(verbatim:text).font(.system(size:size,weight:weight,design:.rounded)).monospacedDigit())
                item.shading = paint.shading(tint)
                g.translateBy(x:p.x,y:p.y)
                if width > 0 {
                    let w = item.measure(in:CGSize(width:8192,height:180)).width
                    let factor = min(1,width/max(1,w))
                    g.scaleBy(x:factor,y:factor)
                }
                g.draw(item,at:.zero,anchor:alignment == "center" ? .center : alignment == "right" ? .trailing : .leading)
            }
        }
    }
}

struct ScriptControl:Decodable,Identifiable {
    let id:String, kind:String, label:String
    let x:Double,y:Double,w:Double,h:Double
    let bg:String?,fg:String?,value:Double?
    var rect:CGRect { CGRect(x:x,y:y,width:w,height:h) }
}

struct ScriptFrame:Decodable {
    let panel:ScriptPicture, badge:ScriptPicture, bar:ScriptPicture
    let controls:[ScriptControl]
    let state:String, memory:String

    static func validObject(_ json:String,limit:Int) -> Bool {
        guard json.utf8.count <= limit else { return false }
        if json == "{}" { return true }
        return (try? JSONSerialization.jsonObject(with:Data(json.utf8))) is [String:Any]
    }

    static func read(_ bytes:Data,height:Int) throws -> Self {
        guard bytes.count <= 131072 else { throw invalidDrawing }
        let frame = try JSONDecoder().decode(Self.self,from:bytes)
        guard validObject(frame.state,limit:16384), validObject(frame.memory,limit:8192) else {
            throw StudioError("Use JSON objects for state (16 KiB) and memory (8 KiB).")
        }
        guard frame.controls.count <= 12 else { throw StudioError("Use at most 12 controls.") }
        for (i,c) in frame.controls.enumerated() {
            guard WidgetField.validName(c.id),!c.label.isEmpty,c.label.utf8.count <= 128,
                  !c.label.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),
                  c.kind == "button" || (c.kind == "slider" && (0...1).contains(c.value ?? -1)),
                  c.x >= 0,c.y >= 0,c.w >= 24,c.h >= 24,c.x+c.w <= 320,c.y+c.h <= Double(height),
                  frame.controls.prefix(i).allSatisfy({ $0.id != c.id && !$0.rect.intersects(c.rect.insetBy(dx:0.1,dy:0.1)) }) else {
                throw StudioError("Keep buttons and sliders separate, inside the panel, with unique IDs.")
            }
        }
        return frame
    }
}
