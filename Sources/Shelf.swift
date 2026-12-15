import SwiftUI

struct Rail: ViewModifier {
    func body(content: Content) -> some View {
        let outline = RoundedRectangle(cornerRadius:18,style:.continuous)
        content
            .background(LinearGradient(colors:[Color(0x29243B),Color(0x181721)],startPoint:.topLeading,endPoint:.bottomTrailing),in:outline)
            .overlay(outline.strokeBorder(.white.opacity(0.18)))
    }
}

struct Shelf: View {
    @ObservedObject var model: GuestList
    @ObservedObject var library: WidgetLibrary
    let meters: Instruments
    let launch: (Guest, Bool) -> Void
    let widget: (Widget) -> Void
    let activate: (ShelfStop) -> Void
    let permission: () -> Void
    let back: () -> Void
    let hint: (String?) -> Void
    @GestureState private var reorder: Reorder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var widgetHover:ShelfStop?
    @State private var hover: String?
    @State private var drag: String?
    @State private var delta = CGSize.zero
    @State private var destination: Group?

    static func height(_ model:GuestList) -> CGFloat { model.browsingApps ? 98 : 44 }
    static let tabWidth: CGFloat = 58
    static let controls: CGFloat = tabWidth*6 + 56
    static func width(_ model: GuestList,_ library:WidgetLibrary) -> CGFloat { model.browsingApps ? max(controls,model.rowWidth) : library.layout(available:model.available).width }
    private var tabsLeft: CGFloat { (Self.width(model,library)-Self.controls)/2+7 }

    var body: some View {
        VStack(spacing:6) {
            if model.browsingApps {
                controlsView
                appsView
            } else {
                let layout = library.layout(available:model.available)
                HStack(spacing:0) {
                    if layout.arrow > 0 { pageButton(layout,-1) }
                    ForEach(Array(layout.visible.enumerated()),id:\.element.id) { index,item in
                        pinnedWidget(item,index:index,layout:layout)
                    }
                    if layout.arrow > 0 {
                        Spacer(minLength:0)
                        pageButton(layout,1)
                    }
                    badge(.organize)
                }
                .padding(WidgetLibrary.padding)
                .frame(width:layout.width)
                .background {
                    if let id = layout.visible.compactMap({ item -> UUID? in
                        guard case .custom(let id) = item,let record = library.record(id),
                              record.allowed.contains(Recipe.themeScript),record.active != nil else { return nil }
                        return id
                    }).first,let active = library.design(id) {
                        ScriptBackdrop(player:library.canvasSession(id).player,tint:active.tint.color)
                    }
                }
                .modifier(Rail())
            }
        }
        .buttonStyle(.plain)
        .frame(width:Self.width(model,library),height:Self.height(model))
        .coordinateSpace(name:"launcher")
        .foregroundStyle(Color.cream)
        .preferredColorScheme(.dark)
        .onChange(of:model.group) { reset() }
        .onChange(of:model.query) { reset() }
    }

    // Keep the original layout stationary until release. Only the preview
    // moves, so crossing a divider twice never writes an intermediate order.
    private struct Reorder {
        let source:Int
        let target:Int
        let translation:CGFloat
        let stride:CGFloat

        func offset(_ index:Int) -> CGFloat {
            if index == source { return translation }
            if source < index && index <= target { return -stride }
            if target <= index && index < source { return stride }
            return 0
        }
    }

    private func pinnedWidget(_ item:Widget,index:Int,layout:WidgetLibrary.Layout) -> some View {
        let moving = reorder?.source == index
        func preview(_ value:DragGesture.Value) -> Reorder? {
            guard (0...Self.height(model)).contains(value.location.y) else { return nil }
            let start = WidgetLibrary.padding + layout.arrow
            let stride = item.width + WidgetLibrary.divider
            var left = start
            var origin = start
            var target = index
            for (i,other) in layout.visible.enumerated() {
                let midpoint = left + other.width/2
                if i == index { origin = left }
                if i < index && value.location.x <= midpoint { target -= 1 }
                if i > index && value.location.x >= midpoint { target += 1 }
                left += other.width + WidgetLibrary.divider
            }
            let x = min(left-stride,max(start,origin + value.translation.width))
            return Reorder(source:index,target:target,translation:x-origin,stride:stride)
        }
        return HStack(spacing:0) {
            badge(item)
            if library.hasMenu(item) { chevron(item) }
            Rectangle().fill(.white.opacity(0.14)).frame(width:1,height:17)
                .frame(width:WidgetLibrary.divider)
        }
        .background(moving ? Color(0x413954) : .clear,in:RoundedRectangle(cornerRadius:12))
        .offset(x:reorder?.offset(index) ?? 0)
        .animation(reorder == nil || moving || reduceMotion ? nil : .easeOut(duration:0.12),value:reorder?.target)
        .zIndex(moving ? 1 : 0)
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance:5,coordinateSpace:.named("launcher"))
            .updating($reorder) { value,state,_ in state = preview(value) }
            .onEnded { value in
                guard let drop = preview(value),drop.target != index else { return }
                library.move(item,by:drop.target-index)
            })
    }

    private func pageButton(_ layout:WidgetLibrary.Layout,_ step:Int) -> some View {
        let target = layout.index + step
        return Button {
            guard layout.pages.indices.contains(target), let first = layout.pages[target].first else { return }
            if let showing = library.showing { widget(showing) }
            library.highlighted = ShelfStop(widget:first)
        } label: {
            Image(systemName:step < 0 ? "chevron.left" : "chevron.right")
                .frame(width:layout.arrow,height:34).contentShape(Rectangle())
        }.disabled(!layout.pages.indices.contains(target))
            .accessibilityLabel(step < 0 ? "Previous widgets" : "Next widgets")
    }

    private func badge(_ item:Widget) -> some View {
        let stop = ShelfStop(widget:item)
        let split = library.hasMenu(item)
        let selected = !split && library.showing == item
        let name = item == .fans ? "Toggle Automatic / Full blast" : split && item != .app(library.focus.id) ? "Copy latest note" : library.title(item)
        return Button { activate(stop) } label: {
            ZStack {
                switch item {
                case .custom(let id):
                    if let design = library.design(id) {
                        RecipeContent(design,id:id,badge:true,meters:meters,library:library)
                    } else {
                        Label("Paused",systemImage:"lock.fill").foregroundStyle(Color.dim)
                    }
                case .organize,.studio,.integrations:
                    Image(systemName:library.pinned.isEmpty ? "plus" : "slider.horizontal.3")
                        .font(.system(size:15,weight:.semibold))
                        .foregroundStyle(selected || library.pinned.isEmpty ? Color.lime : Color.cream)
                case .app(let id):
                    library.lookup(id)?.badge()
                case .fans:
                    FanToggleBadge(controls:meters.controls)
                case .sound:
                    Gauge(meters:meters)
                }
            }
            .frame(width:item.width - (split ? 24 : 0),height:34)
            .background(selected ? Color.lime.opacity(0.12) : .white.opacity(widgetHover == stop ? 0.09 : 0),
                        in:RoundedRectangle(cornerRadius:13,style:.continuous))
            .keyboardHighlight(library.showing == nil && library.highlighted == stop,radius:13)
            .contentShape(Rectangle())
        }
        .onHover { over in
            if over { widgetHover = stop }
            else if widgetHover == stop { widgetHover = nil }
        }
        .help(split ? name + "  ·  Return" : name + (library.pinned.prefix(9).firstIndex(of:item).map { "  ·  \($0+1)" } ?? ""))
        .accessibilityLabel(name)
    }

    private func chevron(_ item:Widget) -> some View {
        let stop = ShelfStop(widget:item,menu:true)
        let selected = library.showing == item
        let name = item == .app(library.focus.id) ? "Focus settings" : "Recent notes"
        return Button { activate(stop) } label: {
            Image(systemName:"chevron.down")
                .font(.system(size:10,weight:.bold))
                .foregroundStyle(selected ? Color.lime : Color.dim)
                .frame(width:24,height:34)
                .background(selected ? Color.lime.opacity(0.12) : .white.opacity(widgetHover == stop ? 0.09 : 0),in:Capsule())
                .keyboardHighlight(library.showing == nil && library.highlighted == stop,radius:9)
                .contentShape(Rectangle())
        }
        .onHover { over in
            if over { widgetHover = stop }
            else if widgetHover == stop { widgetHover = nil }
        }
        .accessibilityLabel(name)
        .help(name + "  ·  ↓")
    }

    private var appsView: some View {
        HStack(spacing:0) {
            if model.pageCount > 1 { arrow(-1) }
            ForEach(model.visible) { guest in tile(guest) }
            if model.visible.isEmpty {
                Text(model.query.isEmpty ? "No apps running in this group" : "No matching apps")
                    .font(.system(size:13)).foregroundStyle(Color.dim)
            }
            if model.pageCount > 1 { arrow(1) }
        }.frame(width:model.rowWidth,height:54).modifier(Rail())
    }

    private var controlsView: some View {
            HStack(spacing:0) {
                if model.query.isEmpty {
                    ForEach(Group.allCases) { tab($0) }
                } else {
                    HStack(spacing:9) {
                        Image(systemName:"magnifyingglass").foregroundStyle(Color.lime)
                        Text(model.query).lineLimit(1)
                        Spacer()
                        Text("\(model.filtered.count)").foregroundStyle(Color.dim)
                        Button { model.choose(.all) } label: { Image(systemName:"xmark.circle.fill") }
                    }.padding(.horizontal,12).frame(width:Self.tabWidth*6)
                }
                Rectangle().fill(.white.opacity(0.14)).frame(width:1,height:17).padding(.horizontal,5)
                Button(action:back) {
                    Image(systemName:"sunglasses.fill").foregroundStyle(Color.lime).font(.system(size:15,weight:.semibold))
                        .frame(width:31,height:30).contentShape(Rectangle())
                }.accessibilityLabel("Back to widgets")
                    .onHover { hint($0 ? "Back to widgets  ·  Esc" : nil) }
            }
            .padding(.horizontal,7).frame(width:Self.controls,height:38).modifier(Rail())

    }

    private func tab(_ group: Group) -> some View {
        let selected = model.group == group
        let target = destination == group
        return Button { model.choose(group) } label: {
            Text(group.rawValue).font(.system(size:12,weight:.semibold,design:.rounded))
                .foregroundStyle(selected || target ? Color.ink : Color(0xCDC7DE))
                .frame(width:Self.tabWidth,height:27)
                .background(target ? Color.violet : selected ? Color.lime : Color.clear,in:Capsule())
                .contentShape(Capsule())
        }
        .onHover { over in
            guard drag == nil else { return }
            let count = model.apps.filter { group == .all || model.category($0) == group }.count
            hint(over ? "\(count) running  ·  Type to search" : nil)
        }
    }

    private func arrow(_ direction: Int) -> some View {
        Button { model.changePage(direction) } label: {
            Image(systemName:direction < 0 ? "chevron.left" : "chevron.right")
                .frame(width:26,height:36).contentShape(Rectangle())
        }.disabled(direction < 0 ? model.currentPage == 0 : model.currentPage+1 == model.pageCount)
    }

    private func reset() {
        drag = nil
        destination = nil
        delta = .zero
        hover = nil
        hint(nil)
    }

    private func tab(at point: CGPoint) -> Group? {
        guard model.query.isEmpty, point.y >= 0, point.y <= 38 else { return nil }
        let index = Int(floor((point.x-tabsLeft)/Self.tabWidth))
        guard index > 0, index < Group.allCases.count else { return nil }
        return Group.allCases[index]
    }

    private func select(_ guest: Guest) {
        reset()
        model.highlighted = nil
        let forceApp = NSEvent.modifierFlags.contains(.option)
        if !forceApp && library.lookup(guest.id) != nil { widget(.app(guest.id)) }
        else if guest.id == Instruments.fanApp && !forceApp { widget(.fans) }
        else { launch(guest,forceApp) }
    }

    private func tile(_ guest: Guest) -> some View {
        let selected = hover == guest.id || drag == guest.id
        return Image(nsImage:guest.icon).resizable().interpolation(.high).frame(width:32,height:32)
            .scaleEffect(selected ? 1.12 : 1)
            .frame(width:40,height:42)
            .background(.white.opacity(selected ? 0.09 : 0),in:RoundedRectangle(cornerRadius:11))
            .keyboardHighlight(library.showing == nil && model.highlighted == guest.id)
            .animation(.easeOut(duration:0.12),value:selected)
            .contentShape(Rectangle())
            .offset(drag == guest.id ? delta : .zero)
            .opacity(drag == guest.id && destination != nil ? 0.52 : 1)
            .zIndex(drag == guest.id ? 1 : 0)
            .onHover { over in
                guard drag == nil else { return }
                if over {
                    hover = guest.id
                    let detail = library.lookup(guest.id) != nil ? "Open widget" : guest.id == Instruments.fanApp ? "Live RPM" : AXIsProcessTrusted() ? "Menu or app" : "Open app"
                    hint("\(guest.name)  ·  \(detail)")
                } else if hover == guest.id { reset() }
            }
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("launcher"))
                .onChanged { value in
                    guard hypot(value.translation.width,value.translation.height) > 5 || drag != nil else { return }
                    drag = guest.id
                    delta = value.translation
                    destination = tab(at:value.location)
                    hint(destination.map { "Move \(guest.name) to \($0.rawValue)" } ?? "Drag to sort or drop onto a tab")
                }
                .onEnded { value in
                    defer { reset() }
                    let ids = model.visible.map(\.id)
                    guard let index = ids.firstIndex(of:guest.id) else { return }
                    if drag == nil {
                        select(guest)
                    } else if let group = tab(at:value.location) {
                        model.assign(guest.id,to:group)
                    } else if value.location.y >= 44 && value.location.y <= Self.height(model) {
                        let target = min(ids.count-1,max(0,index+Int((value.translation.width/40).rounded())))
                        withAnimation(.snappy(duration:0.18)) { model.move(guest.id,to:target,within:ids) }
                    }
                })
            .accessibilityLabel(guest.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { select(guest) }
            .contextMenu {
                Button("Open \(guest.name)") { launch(guest,true) }
                if library.lookup(guest.id) != nil { Button("Open widget") { widget(.app(guest.id)) } }
                if guest.id == Instruments.fanApp { Button("Live fan speeds") { widget(.fans) } }
                if AXIsProcessTrusted() {
                    Button("Try menu bar controls") { launch(guest,false) }
                } else {
                    Button("Enable app menus…",action:permission)
                }
                Divider()
                Menu("Move to group") {
                    ForEach(Group.allCases.filter { $0 != .all }) { group in
                        Button {
                            reset()
                            model.assign(guest.id,to:group)
                        } label: {
                            if model.category(guest) == group { Label(group.rawValue,systemImage:"checkmark") }
                            else { Text(group.rawValue) }
                        }
                    }
                    Divider()
                    Button("Automatic (\(guest.suggested.rawValue))") { reset(); model.assign(guest.id,to:nil) }
                }
                Button("Move to first spot") {
                    reset()
                    model.move(guest.id,to:0,within:model.filtered.map(\.id))
                    model.page = 0
                }
            }
    }
}
