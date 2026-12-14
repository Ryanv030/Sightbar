import SwiftUI

// One status item keeps the glasses and their readouts in a predictable order.
// The optional monochrome template lets macOS choose the contrast.
struct MenuReading:Equatable {
    let widget:Widget
    let text:String
    var second:String? = nil
    var help:String = ""
    var shortened:String? = nil
    var strength:WiFiStrength? = nil

    @MainActor static func make(_ item:Widget,library:WidgetLibrary,meters:Instruments) -> Self {
        let reader = Readings(meters:meters,library:library)
        let now = Date()
        func value(_ metric:Recipe.Reading) -> String { reader.value(metric,now:now).text }
        let title = library.title(item)
        func single(_ text:String) -> Self { Self(widget:item,text:text,help:title + " · " + text) }
        switch item {
        case .fans: return single(value(.fans))
        case .sound: return single("♪ " + value(.volume))
        case .app(let id) where id == library.tower.id:
            let source = library.tower
            guard let live = source.live else {
                return Self(widget:item,text:"T3 —",help:source.summary)
            }
            let counts = "▶︎\(live.count(.working)) !\(live.count(.attention)) ✓\(live.count(.done))"
            return Self(widget:item,text:"T3  " + counts,help:source.summary,shortened:counts)
        case .app(let id) where id == library.bluetooth.id: return single(library.bluetooth.summary)
        case .app(let id) where id == library.focus.id: return single(library.focus.actionTitle)
        case .app(let id) where id == library.tokens.id: return single(value(.tokens))
        case .custom(let id):
            guard let design = library.design(id) else { return single("Paused") }
            guard let metric = design.readings.first else { return single(title) }
            if design.pairedLoad {
                let cpu = "CPU " + value(.cpu), gpu = "GPU " + value(.gpu)
                return Self(widget:item,text:cpu,second:gpu,help:cpu + " · " + gpu)
            }
            if metric == .wifiSignal {
                let signal = reader.value(metric,now:now)
                return Self(widget:item,text:"Wi-Fi " + signal.badgeText,help:title + " · " + signal.detailText,strength:signal.strength)
            }
            if metric == .btConnected || metric == .btPaired { return single("BT " + value(metric)) }
            if metric == .cpu || metric == .gpu { return single(metric.label + " " + value(metric)) }
            if design.pairedRates {
                let down = value(.download), up = value(.upload)
                return Self(widget:item,text:"↓ " + down,second:"↑ " + up,help:"Download " + down + " · Upload " + up)
            }
            return single(reader.value(metric,now:now,id:id).text)
        default: return single(title)
        }
    }
}

@MainActor struct MenuStrip {
    struct Part {
        let reading:MenuReading
        let range:Range<CGFloat>
        let short:Bool
    }
    let parts:[Part]
    let overflow:[Widget]
    let width:CGFloat
    private let stacked:Bool
    private var hasDots:Bool { !overflow.isEmpty && !stacked && width >= Self.glasses+19 }
    private static let glasses:CGFloat = 22
    private static let font = NSFont.monospacedDigitSystemFont(ofSize:12,weight:.semibold)
    private static let condensed = NSFont.monospacedDigitSystemFont(ofSize:10,weight:.semibold)
    private static let small = NSFont.monospacedDigitSystemFont(ofSize:9,weight:.semibold)

    init(_ readings:[MenuReading],limit:CGFloat) {
        var parts = [Part]()
        var x = Self.glasses
        for (index,reading) in readings.enumerated() {
            let measured = (reading.text as NSString).size(withAttributes:[.font:Self.font]).width
            var w = reading.second == nil ? min(135,ceil(measured))+14 : 85
            let room = limit-x-(index == readings.count-1 ? 0 : 19)
            var short = false
            if w > room,let text = reading.shortened {
                w = ceil((text as NSString).size(withAttributes:[.font:Self.condensed]).width)+8
                short = true
            }
            // A single narrow column next to the notch can still show all
            // three counts. The glasses keep their own click target.
            if w > room, index == 0, short, limit >= 40 {
                let width = min(55,limit)
                self.parts = [Part(reading:reading,range:17..<width,short:true)]
                self.stacked = true
                self.width = width
                self.overflow = readings.dropFirst().map(\.widget)
                return
            }
            guard w <= room else { break }
            parts.append(Part(reading:reading,range:x..<(x+w),short:short))
            x += w
        }
        stacked = false
        self.parts = parts
        overflow = readings.dropFirst(parts.count).map(\.widget)
        width = x + (overflow.isEmpty || x+19 > limit ? 0 : 19)
    }

    func target(at x:CGFloat) -> Widget? {
        if hasDots && x >= width-19 { return .organize }
        return parts.first { $0.range.contains(x) }?.reading.widget
    }

    func image(color:Bool,update:Bool = false) -> NSImage {
        let size = NSSize(width:width+(color ? 4 : 0),height:color ? 22 : 20)
        let image = NSImage(size:size,flipped:false) { bounds in
            let lime = NSColor(Color.lime)
            let violet = NSColor(Color.violet)
            let peach = NSColor(Color(0xFFBF85))
            let ink = color ? NSColor(Color.cream) : .black
            var glasses = NSImage(systemSymbolName:"sunglasses.fill",accessibilityDescription:nil)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            if color {
                NSColor(Color.ink).withAlphaComponent(0.94).setFill()
                NSBezierPath(roundedRect:bounds,xRadius:7,yRadius:7).fill()
                var transform = AffineTransform()
                transform.translate(x:2,y:1)
                (transform as NSAffineTransform).concat()
                glasses = glasses?.withSymbolConfiguration(.init(paletteColors:[lime]))
            }
            glasses?.draw(in:stacked ? NSRect(x:1,y:5,width:15,height:10) : NSRect(x:1,y:4,width:20,height:12))
            if update {
                (color ? peach : NSColor.black).setFill()
                NSBezierPath(ovalIn:NSRect(x:stacked ? 12 : 17,y:15,width:4,height:4)).fill()
            }
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            func draw(_ text:String,_ x:CGFloat,_ centerY:CGFloat,_ width:CGFloat,_ font:NSFont,counts:Bool = false,strength:WiFiStrength? = nil) {
                let height = ceil(font.ascender - font.descender)
                let rect = NSRect(x:x,y:floor(centerY-height/2),width:width,height:height+1)
                let line = NSMutableAttributedString(string:text,attributes:[.font:font,.foregroundColor:ink,.paragraphStyle:style])
                if color,let strength {
                    line.addAttribute(.foregroundColor,value:NSColor(strength.color),range:(text as NSString).range(of:strength.rawValue))
                }
                if color && counts {
                    for word in text.split(separator:" ") {
                        let tint:NSColor
                        if word.hasPrefix("▶︎") { tint = lime }
                        else if word.hasPrefix("!") { tint = peach }
                        else if word.hasPrefix("✓") { tint = violet }
                        else { continue }
                        line.addAttribute(.foregroundColor,value:tint,range:(text as NSString).range(of:String(word)))
                    }
                }
                line.draw(in:rect)
            }
            for part in parts {
                let x = part.range.lowerBound+8, w = part.range.upperBound-x-3
                if stacked,let counts = part.reading.shortened,let split = counts.lastIndex(of:" ") {
                    let first = String(counts[..<split])
                    let last = String(counts[counts.index(after:split)...])
                    let space = part.range.upperBound-part.range.lowerBound
                    let measured = [first,last].map { ($0 as NSString).size(withAttributes:[.font:Self.small]).width }.max()!
                    let font = NSFont.monospacedDigitSystemFont(ofSize:min(9,9*(space-1)/measured),weight:.semibold)
                    draw(first,part.range.lowerBound,14.5,space,font,counts:true)
                    draw(last,part.range.lowerBound,4.5,space,font,counts:true)
                } else if part.short,let counts = part.reading.shortened {
                    draw(counts,x-4,10,w+7,Self.condensed,counts:true)
                } else if let second = part.reading.second {
                    draw(part.reading.text,x,14.5,w,Self.small)
                    draw(second,x,4.5,w,Self.small)
                } else {
                    draw(part.reading.text,x,10,w,Self.font,counts:part.reading.shortened != nil,strength:part.reading.strength)
                }
                if part.range.lowerBound > Self.glasses {
                    ink.withAlphaComponent(0.32).setFill()
                    NSRect(x:part.range.lowerBound,y:4,width:1,height:12).fill()
                }
            }
            if hasDots { draw("•••",width-18,10,18,Self.font) }
            return true
        }
        image.isTemplate = !color
        return image
    }
}
