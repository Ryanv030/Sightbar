import SwiftUI

extension Color {
    init(_ rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
    }
    static let cream = Color(0xFFF8E8)
    static let lime = Color(0xCCFA83)
    static let dim = Color(0xADA9BF)
    static let violet = Color(0xC5ADFF)
    static let ink = Color(0x16151E)
}

// The same swept silhouette as the lime handle, with a signal in each lens.
// The compact version drops the reflections at menu and list sizes.
private struct SightbarIcon:View {
    let compact:Bool

    private var shades:Path {
        var half = Path()
        half.move(to:CGPoint(x:256,y:197))
        half.addCurve(to:CGPoint(x:89,y:171),control1:CGPoint(x:208,y:197),control2:CGPoint(x:188,y:166))
        half.addQuadCurve(to:CGPoint(x:79,y:184),control:CGPoint(x:77,y:171))
        half.addLine(to:CGPoint(x:84,y:209))
        half.addCurve(to:CGPoint(x:139,y:323),control1:CGPoint(x:105,y:221),control2:CGPoint(x:91,y:305))
        half.addCurve(to:CGPoint(x:224,y:300),control1:CGPoint(x:169,y:334),control2:CGPoint(x:207,y:335))
        half.addCurve(to:CGPoint(x:256,y:234),control1:CGPoint(x:242,y:264),control2:CGPoint(x:239,y:234))
        var shape = half
        shape.addPath(half,transform:CGAffineTransform(a:-1,b:0,c:0,d:1,tx:512,ty:0))
        return shape
    }

    var body:some View {
        let tile = RoundedRectangle(cornerRadius:96,style:.continuous)
        let frame = shades
        ZStack {
            tile.fill(LinearGradient(colors:[Color(0x4E396F),Color(0x2A203F),.ink,Color(0x30244D)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(tile.strokeBorder(LinearGradient(colors:[Color.violet.opacity(0.64),.white.opacity(0.06),Color.violet.opacity(0.36)],
                                                           startPoint:.top,endPoint:.bottom),lineWidth:3))
                .padding(48)
            if !compact {
                frame.fill(Color(0x61953D)).offset(y:6)
                    .shadow(color:.black.opacity(0.64),radius:11,y:14)
            }
            frame.fill(LinearGradient(colors:[Color(0xE4FFA3),.lime,Color(0xA3E562)],
                                      startPoint:.top,endPoint:.bottom))
            if !compact {
                Canvas { context,_ in
                    context.clip(to:frame)
                    // Specular edge and diagonal glints across the two lenses.
                    context.stroke(frame,with:.color(.white.opacity(0.44)),lineWidth:5)
                    for x in [166,357] {
                        var shine = Path()
                        shine.move(to:CGPoint(x:x,y:165))
                        shine.addLine(to:CGPoint(x:x-97,y:337))
                        context.stroke(shine,with:.color(.white.opacity(0.22)),lineWidth:24)
                        let glint = shine.offsetBy(dx:24,dy:0)
                        context.stroke(glint,with:.color(.white.opacity(0.22)),lineWidth:7)
                    }
                    for (center,heights) in [(170,[18,44,70,34,18]),(342,[18,36,58,78,26])] {
                        for (index,height) in heights.enumerated() {
                            let rect = CGRect(x:center-42+index*18,y:252-height/2,width:12,height:height)
                            context.fill(Path(roundedRect:rect,cornerRadius:6),with:.color(Color(0x2A203F)))
                        }
                    }
                }
            }
        }.frame(width:512,height:512)
    }
}

@MainActor
func exportIcon(_ path:String,smallPath:String? = nil) throws {
    func write(_ path:String,compact:Bool) throws {
        let renderer = ImageRenderer(content:SightbarIcon(compact:compact))
        renderer.scale = compact ? 0.25 : 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to:URL(fileURLWithPath:path))
    }
    try write(path,compact:false)
    if let smallPath { try write(smallPath,compact:true) }
}
