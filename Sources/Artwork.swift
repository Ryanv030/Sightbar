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

// An original, low-resolution portrait. Shared by the window and app icon.
struct Doorman: View {
    var smiling = false
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 48
            context.scaleBy(x: unit, y: unit)
            func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int) {
                context.fill(Path(CGRect(x:x,y:y,width:w,height:h)), with:.color(Color(color)))
            }
            let black = 0x100F1D, hair = 0x29233A, jacket = 0x312D49, light = 0x65588D
            let skin = 0xF69763, shade = 0xB54F4B, glow = 0xFFCD84, rim = 0xC295FF
            // Ears, neck and high fade
            box(17,21,15,12,black); box(19,23,11,9,shade)
            box(14,6,19,17,black); box(16,4,15,21,black); box(18,3,11,23,black)
            box(13,10,21,10,black); box(32,14,4,7,black)
            box(14,12,17,9,skin); box(16,10,13,13,skin); box(18,10,9,14,skin)
            box(27,11,3,11,shade); box(25,21,3,2,shade); box(32,15,3,4,skin)
            box(33,16,2,2,shade); box(15,11,2,9,glow); box(17,10,10,1,glow)
            box(15,7,17,3,hair); box(17,5,13,3,hair); box(18,4,10,1,light)
            box(16,6,5,1,light); box(28,7,4,4,hair); box(30,9,2,5,hair)
            box(30,6,1,2,rim); box(32,8,1,5,rim)
            // Shades and face
            box(11,13,21,2,black); box(12,15,8,3,black); box(13,18,6,1,black)
            box(21,15,9,3,black); box(22,18,7,1,black)
            for x in [14,23] {
                box(x,15,2,1,0xFAE5FF); box(x-1,16,2,1,0xAC99FF); box(x+2,16,1,1,light)
            }
            box(19,18,2,2,shade); box(20,18,2,1,glow)
            box(19,21,5,1,black)
            if smiling { box(24,20,1,1,black); box(20,22,3,1,0xFFF2D9) }
            box(32,19,2,3,0xCCFA83); box(34,21,1,4,rim); box(33,25,1,3,rim)
            // Shoulders and lapels
            box(12,27,23,20,black); box(8,29,31,18,black); box(5,31,37,16,black)
            box(3,34,41,13,black); box(2,38,43,10,black)
            box(10,30,26,16,jacket); box(6,32,35,13,jacket); box(4,35,39,10,jacket)
            box(6,32,5,1,light); box(4,35,2,4,light); box(35,30,4,1,rim)
            box(39,32,2,2,rim); box(41,34,2,3,rim); box(43,37,1,5,rim)
            box(15,26,4,6,black); box(28,26,4,6,black)
            box(18,28,11,4,0xFFF1CD); box(20,32,7,4,0xC7B0E5); box(21,36,5,2,0xFFF1CD)
            box(22,29,3,3,black); box(21,32,5,5,black)
            for i in 0..<5 {
                box(14+i,28+2*i,3,3,light); box(30-i,28+2*i,3,3,light)
            }
            box(33,35,5,2,0xCCFA83)
            // Folded arms
            box(9,38,30,9,black); box(5,40,37,5,black)
            box(9,39,7,4,shade); box(10,39,5,2,skin)
            box(30,38,6,5,shade); box(30,38,5,3,skin); box(30,38,4,1,glow)
            box(7,41,13,4,jacket); box(13,42,16,5,jacket)
            box(24,40,5,4,jacket); box(27,39,2,5,light)
            box(16,39,7,3,jacket); box(16,39,2,3,light)
            box(31,43,10,3,jacket); box(35,42,6,1,light)
        }
        .aspectRatio(1,contentMode:.fit)
        .accessibilityHidden(true)
    }
}

struct NightScene: View {
    let active: Bool
    var body: some View {
        ZStack(alignment:.bottomTrailing) {
            RadialGradient(colors:[Color(0x7947CF),Color(0x39255D),Color(0x211B33),Color.ink],
                           center:UnitPoint(x:0.81,y:0.82),startRadius:4,endRadius:252)
            Canvas { context, size in
                func pixel(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
                    context.fill(Path(CGRect(x:size.width+x,y:y,width:w,height:h)),with:.color(color))
                }
                for (x,y) in [(-162.0,42.0),(-36,65),(-126,19),(-24,27),(-191,81)] {
                    pixel(x-3,y,8,2,.violet); pixel(x,y-3,2,8,.violet)
                }
                for i in 0..<12 {
                    let x = -Double(i*18), y = 73 + Double((i*17)%36)
                    pixel(x,y,16,60,Color(0x251E3F))
                    pixel(x+3,y+4,3,5,.violet.opacity(0.65))
                    pixel(x+9,y+4,3,5,Color(0x965ED6))
                    pixel(x+3,y+14,3,5,Color(0x965ED6))
                }
            }
            Doorman(smiling:active).frame(width:120,height:120).padding(.trailing,36)
        }.clipped()
    }
}

@MainActor
func exportIcon(_ path: String) throws {
    let art = ZStack {
        RoundedRectangle(cornerRadius: 101)
            .fill(LinearGradient(colors:[Color(0xB694FC),Color(0x6943AE)], startPoint:.topLeading,endPoint:.bottomTrailing))
        Doorman().frame(width:384,height:384)
    }.frame(width:416,height:416).clipShape(RoundedRectangle(cornerRadius:101)).frame(width:512,height:512)
    let renderer = ImageRenderer(content: art)
    renderer.scale = 2
    guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
    try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to: URL(fileURLWithPath:path))
}
