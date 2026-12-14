import SwiftUI

struct ScriptBackdrop:View {
    @ObservedObject var player:ScriptPlayer
    let tint:Color
    var body:some View {
        Canvas { ctx,size in
            ctx.scaleBy(x:size.width/640,y:size.height/44)
            player.frame?.bar.draw(ctx,tint:tint)
        }.opacity(0.46).clipShape(RoundedRectangle(cornerRadius:18,style:.continuous))
         .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct ScriptSurface:View {
    let program:WidgetCanvas
    let tint:Recipe.Tint
    let badge:Bool
    let preview:Bool
    let visible:Bool
    var allowBackdrop = false
    var networkHistory:[[Double?]] = []
    let inputs:[String:CanvasAtom]
    @ObservedObject var player:ScriptPlayer
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var mount = UUID()
    @State private var dragging = false

    var body:some View {
        let input = ScriptInput(program,tint:tint,inputs:inputs,preview:preview,reduced:reduced,allowBackdrop:allowBackdrop,
                                networkHistory:networkHistory)
        let summary = input.labels.sorted { $0.key < $1.key }.map { $0.key + " " + $0.value }.joined(separator:", ")
        ZStack(alignment:.topLeading) {
            if let failure = player.failure {
                if badge {
                    Label("Stopped",systemImage:"pause.circle").foregroundStyle(Recipe.Tint.peach.color)
                } else {
                    VStack(spacing:5) {
                        Text(failure).font(.caption).multilineTextAlignment(.center)
                        Button("Restart drawing") { player.retry() }.foregroundStyle(Color.lime)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            } else if let frame = player.frame {
                let picture = badge ? frame.badge : frame.panel
                let artwork = Canvas { context,_ in picture.draw(context,tint:tint.color) }
                    .accessibilityLabel(summary)
                if badge {
                    artwork.allowsHitTesting(false)
                } else {
                    artwork.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:0,coordinateSpace:.local)
                            .onChanged { value in
                                pointer(dragging ? "drag" : "down",value.location)
                                dragging = true
                            }
                            .onEnded { value in
                                pointer("up",value.location)
                                dragging = false
                            })
                        .onContinuousHover { phase in
                            guard !dragging else { return }
                            switch phase {
                            case .active(let position):pointer("hover",position)
                            case .ended:player.send(ScriptEvent(type:"leave"))
                            }
                        }
                    ForEach(frame.controls) { item in
                        control(item).offset(x:item.x,y:item.y)
                    }
                }
            } else {
                Text("Drawing…").foregroundStyle(Color.dim).font(.caption)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .frame(width:badge ? 118 : 320,height:badge ? 34 : CGFloat(program.height),alignment:.topLeading)
        .clipped().contentShape(Rectangle())
        .onChange(of:visible ? input : nil,initial:true) { _,current in
            if let current { player.attach(mount,program:program,input:current) }
            else { player.detach(mount,panel:!badge) }
        }
        .onChange(of:program.fps) {
            if visible { player.attach(mount,program:program,input:input) }
        }
        .onDisappear { player.detach(mount,panel:!badge) }
    }
    private func pointer(_ type:String,_ position:CGPoint) {
        player.send(ScriptEvent(type:type,x:min(320,max(0,position.x)),y:min(Double(program.height),max(0,position.y))))
    }
    @ViewBuilder private func control(_ item:ScriptControl) -> some View {
        if item.kind == "slider" {
            let current = item.value ?? 0
            let change:(Double)->Void = { value in
                player.send(ScriptEvent(type:"slider",id:item.id,value:min(1,max(0,value))))
            }
            Slider(value:Binding(get:{ current },set:change),in:0...1)
                .accessibilityLabel(item.label).tint(tint.color)
                .frame(width:item.w,height:item.h)
                .panelSlider { delta in change(current + Double(delta)*0.05) }
        } else {
            Button { player.send(ScriptEvent(type:"button",id:item.id)) } label: {
                Text(verbatim:item.label).font(.system(size:12,weight:.bold,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal,5)
                    .frame(width:item.w,height:item.h)
                    .foregroundStyle(ScriptPaint.color(item.fg ?? "ink",tint.color))
                    .background(ScriptPaint.color(item.bg ?? "tint",tint.color),in:RoundedRectangle(cornerRadius:9))
                    .contentShape(Rectangle())
            }
        }
    }
}
