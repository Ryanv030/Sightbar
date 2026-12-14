import SwiftUI

struct StudioView:View {
    @ObservedObject var model:StudioModel
    @ObservedObject var library:WidgetLibrary
    let meters:Instruments
    let close:() -> Void
    let open:(Widget) -> Void
    @StateObject private var samples = CanvasSession()
    @State private var approvedPreview:WidgetCanvas?
    @State private var previewHeight:CGFloat = 302
    @FocusState private var naming:Bool
    @FocusState private var enteringReply:Bool
    private var design:Recipe { model.design }
    private var pinned:Bool { model.editing.map { library.pinned.contains(.custom($0)) } ?? false }

    private var heading:String {
        if model.editingScript { return "Edit JavaScript" }
        if model.awaitingReply { return model.editingCode ? "Edit widget code" : "Paste widget code" }
        if model.template != nil { return model.editing == nil ? "Set up widget" : "Widget settings" }
        return model.designing ? "Customize widget" : "Build a custom widget"
    }

    var body:some View {
        VStack(spacing:13) {
            HStack(spacing:12) {
                Image(systemName:model.awaitingReply ? "doc.on.clipboard" : model.template?.icon ?? "sparkles")
                    .foregroundStyle(Color.lime).font(.system(size:19,weight:.bold))
                Text(heading)
                    .font(.system(size:18,weight:.bold,design:.rounded)).foregroundStyle(Color.cream)
                Spacer()
                if model.editingScript {
                    Text("DRAWING SCRIPT").font(.caption.bold()).tracking(1).foregroundStyle(Color.dim)
                } else if model.awaitingReply {
                    Button { model.copyForAgent(); enteringReply = true } label: {
                        Label(model.editingCode ? "Copy prompt" : "Copy again",systemImage:"doc.on.doc")
                    }.help("Copy the prompt again without changing the text below")
                } else if model.template != nil {
                    if model.editing == nil {
                        Button { model.start() } label: { Label("All templates",systemImage:"chevron.left") }
                    } else {
                        Button { model.export(design) } label: { Label("Export",systemImage:"square.and.arrow.up") }.disabled(!design.valid)
                    }
                } else {
                    if model.designing { Button("New") { model.start() } }
                    Button { naming = false; model.pasteDesign() } label: {
                        Label("Paste widget",systemImage:"doc.on.clipboard")
                    }.help("Preview a widget already on the clipboard (⌘V)")
                    Button { model.importDesign() } label: { Label("Import",systemImage:"square.and.arrow.down") }
                    if model.designing {
                        Button { model.export(design) } label: { Label("Export",systemImage:"square.and.arrow.up") }.disabled(!design.valid)
                    }
                }
                Button(action:close) { Image(systemName:"xmark.circle.fill").foregroundStyle(Color.dim).font(.system(size:17)) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }.foregroundStyle(Color.violet).frame(height:24)
            Divider()
            // The host measures the popover once. All steps use the same bounds.
            VStack(spacing:0) {
                if model.awaitingReply { reply } else if model.designing { review } else { welcome }
            }.frame(height:362)
        }.panelNavigation().font(.system(size:12,weight:.medium))
            .foregroundStyle(Color.cream).padding(18).frame(width:612)
            .modifier(Rail()).preferredColorScheme(.dark)
            .onChange(of:design.canvas?.programIdentity) { approvedPreview = nil; samples.reset() }
    }

    private var welcome:some View {
        VStack(alignment:.leading,spacing:9) {
            Text("Build your own mini app with live data, custom graphics and interactive controls.")
                .font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading,spacing:9) {
                Label("Design it with your assistant",systemImage:"bubble.left.and.bubble.right.fill")
                    .font(.system(size:15,weight:.bold,design:.rounded))
                Text("Copy a prompt for your favorite chat. Tell your assistant what you do on your Mac and it’ll suggest custom widgets for your routine.")
                    .font(.system(size:13)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                copyPrompt
                status(defaultText:"Works in a browser. Your assistant doesn’t need access to your Mac.")
                    .frame(height:16,alignment:.topLeading)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(13)
                .background(LinearGradient(colors:[Color.violet.opacity(0.15),Color.violet.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
            Button { model.start(design:.blank); naming = true } label: {
                HStack(spacing:9) {
                    Image(systemName:"plus.circle.fill").font(.system(size:17))
                    Text("Start from scratch").font(.system(size:14,weight:.bold,design:.rounded))
                    Spacer()
                    Image(systemName:"chevron.right").fontWeight(.semibold)
                }.padding(.horizontal,14).frame(height:42).foregroundStyle(Color.lime)
                    .background(Color.lime.opacity(0.09),in:RoundedRectangle(cornerRadius:12)).contentShape(Rectangle())
            }
            HStack {
                Text("Mac widgets").font(.system(size:14,weight:.bold,design:.rounded))
                Text("Sample values").font(.caption).foregroundStyle(Color.dim)
                Spacer()
                if !StudioModel.canvases.isEmpty {
                    Menu {
                        ForEach(StudioModel.canvases.filter { $0.canvas?.scripted != true },id:\.title) { sample in
                            Button { model.start(design:sample) } label: { Label(sample.title,systemImage:sample.icon) }
                        }
                        Divider()
                        Section("JavaScript") {
                            ForEach(StudioModel.canvases.filter { $0.canvas?.scripted == true },id:\.title) { sample in
                                Button { model.start(design:sample) } label: { Label(sample.title,systemImage:sample.icon) }
                            }
                            Button { model.start(design:.scriptStarter); model.editScript() } label: {
                                Label("New script",systemImage:"plus")
                            }
                        }
                    } label: { Label("Mini apps",systemImage:"square.on.square") }
                        .panelMenu().menuStyle(.borderlessButton).fixedSize().foregroundStyle(Color.lime)
                        .help("Try interactive designs and customize them with your assistant")
                }
                Menu {
                    ForEach(Recipe.moreTemplates,id:\.title) { sample in
                        Button { model.start(design:sample) } label: { Label(sample.title,systemImage:sample.icon) }
                    }
                } label: { Text("More templates") }
                    .panelMenu().menuStyle(.borderlessButton).fixedSize().foregroundStyle(Color.violet)
                    .help("More widgets using built-in Mac features")
            }
            starters
        }
    }

    private var copyPrompt:some View {
        Button { naming = false; model.copyForAgent() } label: {
            HStack(spacing:6) {
                Label(model.designing && design.valid ? "Copy prompt to refine" : "Copy prompt",systemImage:"doc.on.doc")
                if !model.designing { Text("⌘C").opacity(0.7).fontWeight(.medium).padding(.leading,5) }
            }.font(.system(size:13,weight:.bold,design:.rounded))
                .frame(maxWidth:.infinity).frame(height:35)
                .foregroundStyle(Color.ink).background(Color.lime,in:Capsule()).contentShape(Capsule())
        }.help("Copy the instructions and current design. No live values or local settings are included.")
    }

    private var reply:some View {
        VStack(alignment:.leading,spacing:13) {
            Label(model.editingScript ? "JavaScript · One frame" : model.editingCode ? "Portable JSON" : "Prompt copied",systemImage:model.editingCode ? "chevron.left.forwardslash.chevron.right" : "checkmark.circle.fill")
                .foregroundStyle(Color.lime).font(.system(size:14,weight:.bold,design:.rounded))
            Text(model.editingScript ? "Edit the drawing function body here. Preview updates the draft. Choose Run sample to execute it with sample data." : model.editingCode ? "Edit the design or replace it with an assistant’s reply. Preview to check it before saving. Back discards these edits." : "Send the prompt to your assistant. Once you’ve picked a widget, copy the code from its reply and paste it below.")
                .font(.system(size:13)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
            TextEditor(text:Binding(get:{ model.replyText },set:model.updateReply))
                .font(.system(size:12,design:.monospaced)).scrollContentBackground(.hidden)
                .autocorrectionDisabled().accessibilityLabel(model.editingScript ? "JavaScript source" : "Widget code from your assistant")
                .overlay(alignment:.topLeading) {
                    if model.replyText.isEmpty {
                        Text("Paste widget code here (⌘V)").padding(.leading,5)
                            .font(.system(size:13)).foregroundStyle(Color.dim).allowsHitTesting(false)
                    }
                }
                .padding(6).panelField($enteringReply).padding(6)
                .background(.black.opacity(0.17),in:RoundedRectangle(cornerRadius:8))
                .overlay {
                    if model.error || !enteringReply {
                        RoundedRectangle(cornerRadius:8)
                            .strokeBorder(model.error ? Color.orange : Color.violet.opacity(0.5),lineWidth:1.5)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment:.bottomTrailing) {
                    if model.replyText.isEmpty {
                        Button { model.pasteDesign(); enteringReply = true } label: {
                            Label("Paste from clipboard",systemImage:"clipboard")
                                .padding(.horizontal,10).frame(height:26)
                                .background(Color.violet.opacity(0.12),in:Capsule())
                        }.foregroundStyle(Color.violet).padding(12)
                    }
                }
                .onAppear { enteringReply = true }
            HStack(spacing:14) {
                Button { model.cancelReply() } label: { Label("Back",systemImage:"chevron.left") }
                    .foregroundStyle(Color.violet)
                if !model.editingCode && model.designing && design.valid && (design.canvas?.scripted != true || (approvedPreview == design.canvas?.programIdentity && samples.player.frame != nil)) {
                    Button { model.copySample(samples.player.frame) } label: {
                        Label("Copy sample",systemImage:"photo.on.rectangle")
                    }.foregroundStyle(Color.violet).help("After pasting the prompt in chat, copy a sample image to share with it.")
                }
                if !model.replyText.isEmpty {
                    Button("Clear") { model.updateReply(""); enteringReply = true }.foregroundStyle(Color.violet)
                }
                Spacer(minLength:0)
                status(defaultText:"")
                Button { model.previewReply() } label: {
                    HStack(spacing:8) {
                        Text("Preview widget").fontWeight(.bold)
                        Text("⌘↩").opacity(0.7)
                    }.padding(.horizontal,15).frame(height:34)
                        .foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
                }.disabled(!model.canPreviewReply).fixedSize()
            }.frame(height:39)
        }
    }

    private func status(defaultText:String) -> some View {
        Text(model.message ?? defaultText)
            .foregroundStyle(model.error ? Color.orange : Color.dim)
            .font(.system(size:11,weight:.medium)).lineLimit(3).fixedSize(horizontal:false,vertical:true)
            .help(model.message ?? defaultText)
    }

    private var review:some View {
        VStack(spacing:11) {
            HStack(alignment:.top,spacing:16) {
                VStack(alignment:.leading,spacing:11) {
                    if design.canvas != nil {
                        canvasSettings
                    } else if let template = model.template {
                        templateSettings(template)
                    } else {
                        Text("DESIGN").font(.system(size:10,weight:.bold)).tracking(1.1).foregroundStyle(Color.dim)
                        editor
                        if design.readings.isEmpty || design.title.isEmpty {
                            Text(design.readings.isEmpty ? "Pick a reading to start your badge." : "Name your widget to save it.")
                                .font(.caption).foregroundStyle(Color.dim)
                        }
                        Spacer(minLength:0)
                        Divider()
                        copyPrompt
                        status(defaultText:setupHint).frame(height:42,alignment:.topLeading)
                    }
                }.frame(width:284,height:306,alignment:.topLeading)
                preview.frame(width:276)
            }
            Divider()
            HStack {
                if let previous = model.previous {
                    Button { model.revise(previous) } label: { Label("Swap versions",systemImage:"arrow.uturn.backward") }
                        .foregroundStyle(Color.violet)
                }
                Spacer()
                if !pinned {
                    Button("Save to library") { save(pin:false) }.foregroundStyle(Color.violet).disabled(!design.valid)
                }
                Button { save(pin:true) } label: {
                    Label(pinned ? "Save changes" : "Add to bar",systemImage:pinned ? "checkmark" : "plus")
                        .fontWeight(.bold).padding(.horizontal,15).frame(height:33)
                        .foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
                }.disabled(!design.valid)
            }
        }
    }

    @ViewBuilder private var canvasSettings:some View {
        Label(design.canvas?.scripted == true ? "JavaScript widget" : "Interactive widget",systemImage:design.canvas?.scripted == true ? "chevron.left.forwardslash.chevron.right" : "square.on.square")
            .font(.system(size:14,weight:.bold,design:.rounded)).foregroundStyle(Color.lime)
        HStack { appearanceIcon; nameField }
        HStack { Text("Accent").foregroundStyle(Color.dim); tintButtons }
        Text(design.requests.filter { $0.key != Recipe.runScript }.map(\.label).joined(separator:" · "))
            .font(.system(size:12)).foregroundStyle(Color.dim).lineLimit(4)
        HStack(spacing:16) {
            if design.canvas?.scripted == true {
                Button { naming = false; model.editScript() } label: { Label("Edit script",systemImage:"chevron.left.forwardslash.chevron.right") }
                    .disabled(!design.valid).help(design.valid ? "Edit the drawing function" : "Name the widget before editing its script")
            }
            Button { naming = false; model.editCode() } label: {
                Label(design.canvas?.scripted == true ? "Edit JSON" : "Edit widget code",systemImage:"curlybraces")
            }
        }.foregroundStyle(Color.violet)
        if let program = design.canvas,program.scripted {
            HStack {
                Menu {
                    ForEach([0,1,5,10,15,20,24,30],id:\.self) { fps in
                        Button(fps == 0 ? "On change" : "\(fps) fps") { model.design.canvas?.fps = fps }
                    }
                } label: {
                    Text((program.fps ?? 0) == 0 ? "On change" : "\(program.fps ?? 0) fps")
                }.panelMenu().menuStyle(.borderlessButton).fixedSize()
                Spacer()
                if approvedPreview == program.programIdentity {
                    Button("Stop sample") { approvedPreview = nil; samples.reset() }
                }
            }.foregroundStyle(Color.violet)
        }
        Spacer(minLength:0)
        copyPrompt
        status(defaultText:design.valid ? (design.canvas?.scripted == true ? "To run it on the bar, check Run JavaScript when saving. Only run designs you trust." : "Try the preview or ask your assistant to remix the design. Live readings start after approval.") : "Name the widget to save it.")
            .frame(height:39,alignment:.topLeading)
    }

    private var setupHint:String {
        if design.usesBluetooth && !library.bluetooth.gate.enabled { return "Turn on Bluetooth in Sightbar’s Integrations to see your devices." }
        if design.pairedLoad { return "CPU and GPU show recent usage. Some Macs don’t report GPU activity." }
        if design.readings.contains(.wifiSignal) { return "The bar rates your Wi-Fi signal from Excellent to Weak. Open the widget for exact readings." }
        if design.readings.contains(.feed) { return "Local value needs another app to provide data. Save and use Copy path to connect it." }
        if design.actions.contains(.openApp) { return "After saving, use Choose app to link the button on this Mac." }
        if design == .blank { return "Prefer some ideas? Paste the prompt into your favorite assistant." }
        return "Want changes? Copy the prompt into your chat. It includes this design and no live readings."
    }

    private func save(pin:Bool) {
        guard let grants = model.accessForSave(design,current:model.editing.flatMap(library.record)),
              let item = library.install(design,id:model.editing,pin:pin,grants:grants) else { return }
        model.start()
        open(item)
    }
    private func badgeLabel(_ metric:Recipe.Reading) -> String {
        var choice = design
        choice.readings = [metric] + design.readings.filter { $0 != metric }
        if choice.pairedLoad { return "CPU + GPU" }
        return choice.pairedRates ? "Download + upload" : metric.label
    }

    @ViewBuilder private var appearanceIcon:some View {
        if !design.pairedLoad && !design.pairedRates {
            Menu {
                Button("Automatic") { model.design.symbol = nil }
                Divider()
                ForEach(Recipe.symbols,id:\.self) { icon in
                    Button { model.design.symbol = icon } label: {
                        Label(icon.split(separator:".").first.map { $0.capitalized } ?? icon,systemImage:icon)
                    }
                }
            } label: { Image(systemName:design.icon).foregroundStyle(design.tint.color) }
                .panelMenu().menuStyle(.borderlessButton).frame(width:37)
                .accessibilityLabel("Badge icon").help("Choose a badge icon")
        }
    }

    private var nameField:some View {
        TextField("Widget name",text:Binding(get:{ design.title },set:{ model.design.title = String($0.prefix(32)) })).panelField($naming).textFieldStyle(.plain).padding(.horizontal,8).frame(height:27)
            .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:7))
    }

    private var tintButtons:some View {
        ForEach(Recipe.Tint.allCases,id:\.self) { tint in
            Button { model.design.tint = tint } label: {
                Circle().fill(tint.color).frame(width:17,height:17)
                    .overlay { if tint == design.tint { Image(systemName:"checkmark").font(.system(size:10,weight:.black)).foregroundStyle(Color.ink) } }
            }.help(tint.rawValue).accessibilityLabel(tint.rawValue)
        }
    }

    private func summary(_ template:Recipe) -> String {
        if template.pairedLoad { return "See both processors in the bar and the last 30 samples in the panel. GPU readings depend on your Mac." }
        if template.pairedRates { return "Watch download and upload speeds in the bar. Open the panel for daily and session totals." }
        if template == .wifi { return "See signal strength in the bar. Open the panel for noise levels and link speed to your router." }
        if template == .bluetooth {
            return library.bluetooth.gate.enabled ? "See how many devices are connected and manage paired devices." : "Enable Bluetooth in Integrations to see your devices."
        }
        if template == .dateAndTime { return "See the time in the bar and open the panel for the date." }
        if template.usesNetwork { return "Track how much data your Mac transfers today and since your last reset." }
        if template.readings.first == .volume { return "Check the output level, adjust volume or mute supported devices." }
        return "See available disk space and how long your Mac has been running."
    }

    @ViewBuilder private func templateSettings(_ template:Recipe) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(template.title).font(.system(size:17,weight:.bold,design:.rounded))
            Text(summary(template)).font(.system(size:12)).foregroundStyle(Color.dim)
                .lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }
        Divider()
        VStack(alignment:.leading,spacing:6) {
            Text("Widget name").fontWeight(.semibold)
            HStack(spacing:8) { appearanceIcon; nameField }
        }
        HStack(spacing:9) {
            if design.pairedLoad || design.pairedRates {
                Text("Colors").fontWeight(.semibold)
                Spacer()
                ForEach(Recipe.Tint.allCases,id:\.self) { tint in
                    let pair = design.colors(for:tint)
                    Button { model.design.tint = tint } label: {
                        HStack(spacing:-3) {
                            Circle().fill(pair.first).frame(width:12,height:12)
                            Circle().fill(pair.second).frame(width:12,height:12)
                        }.padding(5).overlay(Capsule().stroke(design.tint == tint ? Color.cream : .clear,lineWidth:1.5))
                    }.help(pair.label).accessibilityLabel(pair.label)
                        .accessibilityAddTraits(design.tint == tint ? .isSelected : [])
                }
            } else {
                Text("Accent color").fontWeight(.semibold)
                Spacer()
                tintButtons
            }
        }.frame(height:28)
        if !design.valid {
            Text("Enter a widget name to save.").foregroundStyle(Color.orange)
        } else if let message = model.message {
            Text(message).font(.caption).foregroundStyle(Color.dim).lineLimit(2)
        }
        Spacer(minLength:0)
        Button { naming = false; model.showEditor() } label: {
            HStack(spacing:9) {
                Image(systemName:"slider.horizontal.3")
                Text("Customize readings & buttons").fontWeight(.semibold)
                Spacer()
                Image(systemName:"chevron.right").font(.caption.bold())
            }.foregroundStyle(Color.violet).padding(.horizontal,12).frame(height:38)
                .background(Color.violet.opacity(0.10),in:RoundedRectangle(cornerRadius:11)).contentShape(Rectangle())
        }.help("Open the full editor with your current changes")
    }

    private var editor:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                appearanceIcon
                nameField
                tintButtons
            }
            HStack {
                Menu {
                    ForEach(Recipe.Reading.allCases,id:\.self) { reading in
                        let picked = design.readings.contains(reading)
                        Button {
                            if picked {
                                model.design.readings.removeAll { $0 == reading }
                                if reading == .whisper { model.design.actions.removeAll { $0 == .copyNote } }
                            } else { model.design.readings.append(reading) }
                        } label: { Label(reading.label,systemImage:picked ? "checkmark" : reading.symbol) }
                        .disabled(picked ? design.readings.count == 1 : design.readings.count == 4)
                    }
                } label: { Text("Readings · \(design.readings.count)/4") }.panelMenu()
                Menu {
                    ForEach(Recipe.Action.allCases,id:\.self) { action in
                        let picked = design.actions.contains(action)
                        let needsNote = action == .copyNote && !design.readings.contains(.whisper)
                        Button {
                            if picked { model.design.actions.removeAll { $0 == action } }
                            else {
                                if needsNote { model.design.readings.append(.whisper) }
                                model.design.actions.append(action)
                            }
                        } label: { Label(action.label,systemImage:picked ? "checkmark" : action.symbol) }
                        .disabled(!picked && (design.actions.count == 3 || (needsNote && design.readings.count == 4)))
                    }
                } label: { Text("Buttons · \(design.actions.count)/3") }.panelMenu()
            }.menuStyle(.borderlessButton).foregroundStyle(Color.violet)
            HStack {
                Text("Bar badge").foregroundStyle(Color.dim)
                Menu {
                    ForEach(design.readings,id:\.self) { metric in
                        Button(badgeLabel(metric)) {
                            model.design.readings.removeAll { $0 == metric }
                            model.design.readings.insert(metric,at:0)
                        }
                    }
                } label: { Text(design.readings.first.map(badgeLabel) ?? "Choose") }.panelMenu().menuStyle(.borderlessButton).disabled(design.readings.isEmpty)
            }
            if design.supportsWarnings || design.warnBelow != 0 {
                HStack {
                    Text("Warn below").foregroundStyle(Color.dim)
                    Slider(value:Binding(get:{ Double(design.warnBelow) },set:{ model.design.warnBelow = Int($0) }),in:0...100,step:1).tint(design.tint.color)
                        .panelSlider { delta in
                            model.design.warnBelow = min(100,max(0,model.design.warnBelow + delta))
                        }
                    Text(design.warnBelow == 0 ? "Off" : "\(design.warnBelow)%").frame(width:36).monospacedDigit()
                }.help("Turns percentage readings red below this value")
            }
        }
    }
    private var preview:some View {
        VStack(spacing:7) {
            HStack(spacing:6) {
                Circle().fill(Color.lime).frame(width:6,height:6)
                Text("SAMPLE PREVIEW").font(.system(size:10,weight:.bold)).tracking(1.1).foregroundStyle(Color.dim)
                Spacer()
                Image(systemName:"sunglasses.fill").foregroundStyle(Color.lime)
            }
            if let canvas = design.canvas,canvas.scripted,approvedPreview != canvas.programIdentity {
                Spacer()
                Image(systemName:"shield.lefthalf.filled").font(.system(size:27)).foregroundStyle(Color.violet)
                Text("This design uses JavaScript").font(.system(size:14,weight:.bold,design:.rounded))
                Text("Run it in the drawing sandbox with sample data. Live access and saving data need separate approval.")
                    .font(.system(size:12)).foregroundStyle(Color.dim).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
                Button { approvedPreview = canvas.programIdentity } label: {
                    Label("Run sample",systemImage:"play.fill")
                        .fontWeight(.bold).padding(.horizontal,19).frame(height:32)
                        .foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
                }.padding(.top,5)
                Spacer()
            } else if design.readings.isEmpty && design.canvas?.scripted != true {
                Spacer()
                Image(systemName:"square.grid.2x2").font(.system(size:30)).foregroundStyle(Color.violet)
                Text("What should the bar show?").fontWeight(.bold)
                Text("Pick a reading to preview your custom badge and panel.")
                    .foregroundStyle(Color.dim).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                Spacer()
            } else if design.canvas != nil {
                RecipeContent(design,badge:true,meters:meters,library:library,preview:true,sampleSession:samples)
                    .frame(width:118,height:35)
                    .background {
                        if design.canvas?.backdrop == true {
                            ScriptBackdrop(player:samples.player,tint:design.tint.color).frame(width:244,height:35).modifier(Rail())
                        } else { Color.clear.modifier(Rail()) }
                    }
                let height = CGFloat(design.canvas?.height ?? 0) + (design.actions.isEmpty ? 48 : 90)
                let zoom = min(0.735,210/height)
                ScrollView {
                    VStack(alignment:.leading,spacing:8) {
                        Text(design.title.isEmpty ? "Untitled widget" : design.title)
                            .font(.system(size:14,weight:.bold,design:.rounded)).lineLimit(1)
                        RecipeContent(design,meters:meters,library:library,preview:true,sampleSession:samples)
                    }.frame(width:320,alignment:.leading).padding(10).modifier(Rail())
                        .onGeometryChange(for:CGFloat.self,of:{ $0.size.height }) { previewHeight = $0 }
                        .scaleEffect(zoom,anchor:.top)
                        .frame(width:250,height:ceil(previewHeight*zoom),alignment:.top)
                }.scrollBounceBehavior(.basedOnSize)
            } else {
                RecipeContent(design,badge:true,meters:meters,library:library,preview:true).frame(width:118,height:35).modifier(Rail())
                VStack(alignment:.leading,spacing:8) {
                    Text(design.title.isEmpty ? "Untitled widget" : design.title).font(.system(size:14,weight:.bold,design:.rounded)).lineLimit(1)
                    RecipeContent(design,meters:meters,library:library,preview:true)
                }.padding(9).modifier(Rail())
            }
            Spacer(minLength:0)
        }.padding(11).frame(height:306)
            .background(LinearGradient(colors:[design.tint.color.opacity(0.13),.black.opacity(0.25)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:14))
    }
    private var starters:some View {
        HStack(spacing:8) {
            ForEach(Recipe.macTemplates,id:\.title) { sample in
                Button { model.start(design:sample) } label: {
                    VStack(spacing:7) {
                        Text(sample.title).fontWeight(.bold).foregroundStyle(sample.tint.color)
                        RecipeContent(sample,badge:true,meters:meters,library:library,preview:true)
                            .frame(height:32)
                    }.frame(maxWidth:.infinity).frame(height:78)
                        .background(sample.tint.color.opacity(0.085),in:RoundedRectangle(cornerRadius:12))
                        .contentShape(Rectangle())
                }.help("Customize " + sample.title + " · Sample values")
            }
        }
    }
}

struct CustomPanel:View {
    let id:UUID
    let original:Recipe
    @ObservedObject var meters:Instruments
    @ObservedObject var library:WidgetLibrary
    @ObservedObject var studio:StudioModel
    let open:(Widget)->Void
    let close:()->Void
    var heightChanged:(CGFloat) -> Void = { _ in }
    @State private var explained:Recipe.Reading?
    @State private var confirming = false
    @State private var feedMessage:String?
    private func copyPath() {
        let file = WidgetFeed.file(id)
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            NSPasteboard.general.clearContents()
            feedMessage = NSPasteboard.general.setString(file.path,forType:.string) ? "Path copied" : "Copy failed"
        } catch { feedMessage = "Check folder permissions" }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:original.title,symbol:original.icon,close:close)
            if let design = library.design(id) {
                content(design)
            } else {
                Label(original.canvas?.scripted == true ? "Paused. Choose Access and enable Run." : "Paused. Choose Access to enable readings.",systemImage:"lock.fill").foregroundStyle(Color.dim)
            }
            Divider()
            footer
        }.widgetCard(dismissInfo:{
            guard explained != nil else { return false }
            explained = nil
            return true
        })
            .fixedSize(horizontal:false,vertical:true)
            .onGeometryChange(for:CGFloat.self,of:{ $0.size.height },action:heightChanged)
            .task(id:feedMessage) {
                guard feedMessage != nil else { return }
                do { try await Task.sleep(for:.seconds(3)); feedMessage = nil } catch {}
            }
    }
    @ViewBuilder private func content(_ design:Recipe) -> some View {
        if design.isNotes && original.isNotes && library.notes.enabled {
            RecentNotes(notes:library.notes,tint:design.tint.color,close:close,chooseFolder:{
                studio.fileDialog = true
                defer { studio.fileDialog = false }
                library.notes.chooseFolder()
            })
        } else {
            RecipeContent(design,id:id,meters:meters,library:library,explanation:$explained,open:open,close:close)
        }
        if design.pairedLoad {
            Text("Recent usage · The latest sample is on the right. A dash means the reading is unavailable.")
                .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
        }
        if design.usesBluetooth && !library.bluetooth.gate.enabled {
            Button("Enable Bluetooth in Integrations") { open(.integrations) }.foregroundStyle(Color.violet)
        }
        if design.usesNetwork && design.canvas == nil {
            NetworkSummary(meter:library.network,design:design)
        }
        if design.canvas == nil && (design.readings.contains(.codex) || design.readings.contains(.reset)) {
            Text("Codex window • " + (library.tokens.totals?.limits.filter { $0.provider == "openai" }.min(by:{ $0.end < $1.end })?.label ?? "Unavailable") + " in Token Meter. A dot marks a stale reading.")
                .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
        }
        if design.actions.contains(.focus) || design.actions.contains(.mute) {
            Text((design.actions.contains(.focus) ? library.focus.message : nil) ?? (design.actions.contains(.mute) && meters.soundError ? "Output can’t be muted." : ""))
                .font(.caption).lineLimit(1).foregroundStyle(Color.dim).frame(height:14)
        }
        if design.readings.contains(.feed) {
            HStack {
                if let feedMessage { Text(feedMessage) }
                else if let feed = library.feeds[id] {
                    Text("Updated \(feed.modified,style:.relative) ago")
                } else { Text("Your source writes value.json here") }
                Spacer()
                Button("Copy path") { copyPath() }.foregroundStyle(Color.violet)
            }.font(.caption).foregroundStyle(Color.dim).lineLimit(1)
        }
        if design.actions.contains(.openApp) {
            HStack {
                Text(library.binding(id).flatMap(WidgetLink.application)?.deletingPathExtension().lastPathComponent ?? "No app linked")
                    .lineLimit(1).foregroundStyle(Color.dim)
                Spacer()
                Button("Choose app…") {
                    if let app = studio.pickApplication() { library.bind(app,to:id) }
                }.foregroundStyle(Color.violet)
            }
        }
    }
    private var footer:some View {
        HStack {
            if confirming {
                Button("Remove widget") { library.remove(id); open(.organize) }.foregroundStyle(.orange)
                Spacer()
                Button("Cancel") { confirming = false }
            } else {
                Button { studio.start(id,design:original); open(.studio) } label: { Label("Edit",systemImage:"slider.horizontal.3") }
                Spacer()
                Button {
                    if let grants = studio.review(original,current:library.record(id)) {
                        library.install(original,id:id,pin:false,grants:grants)
                        open(.custom(id))
                    }
                } label: { Label("Access",systemImage:"hand.raised") }
                Spacer()
                Button { studio.export(original) } label: { Label("Export",systemImage:"square.and.arrow.up") }
                Spacer()
                Button { confirming = true } label: { Image(systemName:"trash") }.accessibilityLabel("Remove widget")
            }
        }.foregroundStyle(Color.violet)
    }
}
