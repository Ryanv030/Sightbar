import SwiftUI

struct StudioView:View {
    @ObservedObject var model:StudioModel
    @ObservedObject var library:WidgetLibrary
    let meters:Instruments
    let close:() -> Void
    let open:(Widget) -> Void
    @State private var replacing = false
    @FocusState private var focus:Bool
    @FocusState private var naming:Bool
    private var design:Recipe { model.design }
    private var pinned:Bool { model.editing.map { library.pinned.contains(.custom($0)) } ?? false }
    private var name:Binding<String> {
        Binding(get:{ design.title },set:{ model.design.title = String($0.prefix(32)); model.hasDraft = true })
    }
    private var help:String {
        if !model.connected { return "Authorize plan usage for Sightbar. No API key or paid fallback." }
        if model.provider == .local { return "Ollama runs on this Mac. Only generating or revising uses a model." }
        return "Sends the prompt and design to OpenAI. Uses your ChatGPT plan or available credits."
    }

    var body:some View {
        VStack(spacing:13) {
            HStack(spacing:10) {
                Image(systemName:"sparkles").foregroundStyle(Color.lime).font(.system(size:18,weight:.bold))
                Text("Widget Studio").font(.system(size:17,weight:.bold,design:.rounded))
                Spacer()
                Button("New") { model.start(); replacing = false; focus = true }.disabled(model.busy)
                Button { model.importDesign(); replacing = false } label: { Label("Import",systemImage:"square.and.arrow.down") }.disabled(model.busy)
                Button { model.export(design) } label: { Label("Export",systemImage:"square.and.arrow.up") }.disabled(!design.valid || model.busy)
                Button(action:close) { Image(systemName:"xmark.circle.fill").foregroundStyle(Color.dim).font(.system(size:17)) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }.foregroundStyle(Color.violet)
            Divider()
            HStack(alignment:.top,spacing:17) {
                VStack(alignment:.leading,spacing:10) {
                    providers
                    promptView
                    Divider()
                    editor.disabled(model.busy)
                }.frame(width:307)
                VStack(alignment:.leading,spacing:10) {
                    preview
                    starters.disabled(model.busy)
                }.frame(width:286)
            }
            Divider()
            if replacing && !pinned && library.pinned.count >= WidgetLibrary.limit {
                HStack {
                    Text("Replace").foregroundStyle(Color.dim)
                    ForEach(library.pinned) { item in
                        Button(library.title(item)) { save(pin:true,replace:item) }.foregroundStyle(Color.lime)
                    }
                    Spacer()
                    Button("Cancel") { replacing = false }
                }.frame(height:33).disabled(model.busy || !design.valid)
            } else {
                HStack {
                    if let previous = model.previous {
                        Button { model.revise(previous) } label: { Label("Swap versions",systemImage:"arrow.uturn.backward") }
                            .foregroundStyle(Color.violet).disabled(model.busy)
                    }
                    Spacer()
                    if !pinned {
                        Button("Save to library") { save(pin:false) }.foregroundStyle(Color.violet)
                    }
                    Button {
                        if !pinned && library.pinned.count >= WidgetLibrary.limit { replacing = true }
                        else { save(pin:true) }
                    } label: {
                        Label(pinned ? "Save changes" : "Add to bar",systemImage:pinned ? "checkmark" : "plus")
                            .fontWeight(.bold).padding(.horizontal,15).frame(height:33)
                            .foregroundStyle(Color.ink).background(Color.lime,in:Capsule())
                    }
                }.disabled(model.busy || !design.valid)
            }
        }.panelNavigation().font(.system(size:12,weight:.medium))
            .foregroundStyle(Color.cream).padding(18).frame(width:646)
            .modifier(Rail()).preferredColorScheme(.dark)
            .onAppear { focus = true }
    }

    private func save(pin:Bool,replace:Widget? = nil) {
        guard let item = library.install(design,id:model.editing,pin:pin,replace:replace) else { return }
        model.start()
        open(item)
    }
    private var providers:some View {
        VStack(spacing:8) {
            HStack(spacing:2) {
                ForEach(StudioModel.Provider.allCases,id:\.self) { choice in
                    let picked = model.provider == choice
                    Button { model.choose(choice) } label: {
                        Text(choice.rawValue).fontWeight(.bold).foregroundStyle(picked ? Color.ink : Color.dim)
                            .frame(maxWidth:.infinity).frame(height:26)
                            .background(picked ? Color.lime : Color.clear,in:Capsule()).contentShape(Capsule())
                    }
                }
            }.padding(3).background(.black.opacity(0.22),in:Capsule())
            HStack(spacing:8) {
                if !model.connected {
                    Button { model.signIn(id:model.plan.activeID) } label: {
                        Label(model.plan.activeID == nil ? "Continue with ChatGPT" : "Connect saved account",systemImage:"person.crop.circle")
                    }
                } else if model.models.isEmpty {
                    Button { model.load() } label: { Label(model.provider == .local ? "Load Ollama models" : "Load models",systemImage:"cpu") }
                } else {
                    Menu {
                        ForEach(model.models) { option in Button(option.label) { model.model = option.id } }
                        Divider()
                        Button("Reload models") { model.load() }
                    } label: {
                        Text(model.models.first(where:{ $0.id == model.model })?.label ?? "Model").lineLimit(1).truncationMode(.middle)
                    }.panelMenu().menuStyle(.borderlessButton).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                if model.provider != .local {
                    Menu {
                        if let label = model.plan.label {
                            Text(label)
                            Button("Reconnect") { model.signIn(id:model.plan.activeID,renew:true) }
                            Button("Sign out") { model.signOut() }
                        }
                        ForEach(model.plan.accounts.keys.sorted(),id:\.self) { id in
                            Button(model.plan.accounts[id] ?? "Account") { model.signIn(id:id) }
                        }
                        Button("Add account") { model.signIn(id:nil) }
                        Divider()
                        Link("Usage and limits",destination:URL(string:"https://chatgpt.com/settings/usage")!)
                    } label: { Text(model.plan.label ?? "Account").lineLimit(1).truncationMode(.middle) }
                    .panelMenu().menuStyle(.borderlessButton).frame(maxWidth:116)
                } else {
                    Image(systemName:"lock.shield.fill").help("Loopback only • Ollama cloud disabled")
                }
            }.font(.system(size:11,weight:.semibold)).foregroundStyle(Color.violet).frame(height:19)
        }.disabled(model.busy)
    }
    private var promptView:some View {
        VStack(alignment:.leading,spacing:6) {
            VStack(alignment:.leading,spacing:5) {
                TextField(model.hasDraft ? "What should change?" : "Describe a widget…",text:$model.prompt,axis:.vertical)
                    .lineLimit(3...3).font(.system(size:14)).textFieldStyle(.plain).panelField($focus).disabled(model.busy)
                HStack {
                    if model.busy { ProgressView().controlSize(.small) }
                    if model.prompt.count > 1800 { Text("1,800 characters max").foregroundStyle(.orange) }
                    Spacer()
                    if model.busy { Button("Cancel") { model.cancel() }.frame(height:26) }
                    else {
                        Button { model.generate() } label: {
                            Label(model.hasDraft ? "Revise" : "Generate",systemImage:"sparkles")
                                .padding(.horizontal,11).frame(height:26).foregroundStyle(Color.ink).background(Color.violet,in:Capsule())
                        }.disabled(!model.connected || model.prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || model.prompt.count > 1800)
                    }
                }
            }.padding(10).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Color.violet.opacity(focus ? 0.7 : 0.2)))
            Text(model.message ?? help).font(.system(size:11)).foregroundStyle(model.error ? Color.orange : Color.dim)
                .lineLimit(3).frame(height:40,alignment:.topLeading).help(model.message ?? help)
        }
    }
    private var editor:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                TextField("Widget name",text:name).panelField($naming).textFieldStyle(.plain).padding(.horizontal,8).frame(height:27)
                    .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:7))
                ForEach(Recipe.Tint.allCases,id:\.self) { tint in
                    Button { model.design.tint = tint; model.hasDraft = true } label: {
                        Circle().fill(tint.color).frame(width:17,height:17)
                            .overlay { if tint == design.tint { Image(systemName:"checkmark").font(.system(size:10,weight:.black)).foregroundStyle(Color.ink) } }
                    }.help(tint.rawValue).accessibilityLabel(tint.rawValue)
                }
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
                            model.hasDraft = true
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
                            model.hasDraft = true
                        } label: { Label(action.label,systemImage:picked ? "checkmark" : action.symbol) }
                        .disabled(!picked && (design.actions.count == 3 || (needsNote && design.readings.count == 4)))
                    }
                } label: { Text("Buttons · \(design.actions.count)/3") }.panelMenu()
            }.menuStyle(.borderlessButton).foregroundStyle(Color.violet)
            HStack {
                Text("Bar badge").foregroundStyle(Color.dim)
                Menu {
                    ForEach(design.readings,id:\.self) { metric in
                        Button(metric.label) {
                            model.design.readings.removeAll { $0 == metric }
                            model.design.readings.insert(metric,at:0)
                            model.hasDraft = true
                        }
                    }
                } label: { Text(design.readings.first?.label ?? "Choose") }.panelMenu().menuStyle(.borderlessButton).disabled(design.readings.isEmpty)
            }
            HStack {
                Text("Warn below").foregroundStyle(Color.dim)
                Slider(value:Binding(get:{ Double(design.warnBelow) },set:{ model.design.warnBelow = Int($0); model.hasDraft = true }),in:0...100,step:1).tint(design.tint.color)
                    .panelSlider { delta in
                        model.design.warnBelow = min(100,max(0,model.design.warnBelow + delta))
                        model.hasDraft = true
                    }
                Text(design.warnBelow == 0 ? "Off" : "\(design.warnBelow)%").frame(width:36).monospacedDigit()
            }.help("Turns percentage readings red below this value")
        }
    }
    private var preview:some View {
        VStack(spacing:7) {
            HStack(spacing:6) {
                Circle().fill(Color.lime).frame(width:6,height:6)
                Text(design.usesNetwork || design.readings.contains(.whisper) ? "SAMPLE PREVIEW" : "LIVE PREVIEW").font(.system(size:10,weight:.bold)).tracking(1.1).foregroundStyle(Color.dim)
                Spacer()
                Image(systemName:"sunglasses.fill").foregroundStyle(Color.lime)
            }
            if design.readings.isEmpty {
                Spacer()
                Image(systemName:"square.grid.2x2").font(.system(size:30)).foregroundStyle(Color.violet)
                Text("What should the bar show?").fontWeight(.bold)
                Text("Describe a widget, pick a starter below, or choose a reading to begin.")
                    .foregroundStyle(Color.dim).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                Spacer()
            } else {
                RecipeContent(design,badge:true,meters:meters,library:library,preview:true).frame(width:118,height:35).modifier(Rail())
                VStack(alignment:.leading,spacing:8) {
                    Text(design.title.isEmpty ? "Untitled widget" : design.title).font(.system(size:14,weight:.bold,design:.rounded)).lineLimit(1)
                    RecipeContent(design,meters:meters,library:library,preview:true)
                }.padding(9).modifier(Rail())
            }
            Spacer(minLength:0)
        }.padding(11).frame(height:315)
            .background(LinearGradient(colors:[design.tint.color.opacity(0.13),.black.opacity(0.25)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:14))
    }
    private var starters:some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6) {
            ForEach(Recipe.starters,id:\.title) { sample in
                Button { model.start(design:sample); replacing = false; focus = true } label: {
                    HStack(spacing:5) {
                        Image(systemName:sample.readings[0].symbol).foregroundStyle(sample.tint.color)
                        Text(sample.title).font(.system(size:11,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength:0)
                    }.padding(.horizontal,9).frame(height:28)
                        .background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                }
            }
        }
    }
}

struct CustomPanel:View {
    let id:UUID
    let design:Recipe
    @ObservedObject var meters:Instruments
    @ObservedObject var library:WidgetLibrary
    @ObservedObject var studio:StudioModel
    let open:(Widget)->Void
    let close:()->Void
    @State private var confirming = false
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:design.title,symbol:design.readings.first?.symbol ?? "sparkles",close:close)
            RecipeContent(design,meters:meters,library:library,open:open)
            if design.usesNetwork {
                NetworkSummary(meter:library.network,design:design)
            }
            if design.readings.contains(.codex) || design.readings.contains(.reset) {
                Text("Codex window • " + (library.tokens.totals?.limits.filter { $0.provider == "openai" }.min(by:{ $0.end < $1.end })?.label ?? "Unavailable") + " in Token Meter. A dot marks a stale reading.")
                    .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
            }
            if design.actions.contains(.focus) || design.actions.contains(.mute) {
                Text((design.actions.contains(.focus) ? library.focus.message : nil) ?? (meters.soundError ? "Output can’t be muted." : ""))
                    .font(.caption).lineLimit(1).foregroundStyle(Color.dim).frame(height:14)
            }
            Divider()
            HStack {
                if confirming {
                    Button("Remove widget") { library.remove(id); open(.organize) }.foregroundStyle(.orange)
                    Spacer()
                    Button("Cancel") { confirming = false }
                } else {
                    Button { studio.start(id,design:design); open(.studio) } label: { Label("Edit",systemImage:"slider.horizontal.3") }
                    Spacer()
                    Button { studio.export(design) } label: { Label("Export",systemImage:"square.and.arrow.up") }
                    Spacer()
                    Button { confirming = true } label: { Image(systemName:"trash") }.accessibilityLabel("Remove widget")
                }
            }.foregroundStyle(Color.violet).disabled(studio.busy)
        }.widgetCard()
    }
}
