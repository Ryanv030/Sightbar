import SwiftUI

struct WidgetOrganizer:View {
    enum Section:String,CaseIterable { case menu = "Persistent", active = "Active", library = "Library", shortcuts = "Shortcuts" }
    @ObservedObject var library:WidgetLibrary
    let keys:GlobalShortcuts
    let open:(Widget) -> Void
    let apps:() -> Void
    let settings:() -> Void
    let close:() -> Void
    @State var section:Section
    private var inMenu:Bool { section == .menu }
    private var ordered:[Widget] { inMenu ? library.persistent : library.pinned }
    private var items:[Widget] {
        section == .library ? library.all : ordered + library.all.filter { !ordered.contains($0) }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Customize Sightbar",symbol:"sunglasses.fill",close:close)
            HStack(spacing:3) {
                ForEach(Section.allCases,id:\.self) { tab in
                    let active = section == tab
                    Button { keys.begin(nil); section = tab } label: {
                        Text(tab.rawValue).fontWeight(.semibold).frame(maxWidth:.infinity).frame(height:29)
                            .foregroundStyle(active ? Color.ink : Color.cream)
                            .background(active ? Color.lime : Color.clear,in:Capsule()).contentShape(Capsule())
                    }
                }
            }.padding(3).background(.white.opacity(0.07),in:Capsule())
            if section == .shortcuts {
                ShortcutEditor(keys:keys)
            } else {
                header.frame(height:51,alignment:.leading)
                ScrollView {
                    VStack(spacing:4) {
                        ForEach(items) { item in
                            row(item)
                        }
                    }
                }.frame(height:296).id(section)
            }
            Divider()
            HStack(spacing:14) {
                Button { open(.studio) } label: {
                    Label("Create custom widget",systemImage:"plus")
                        .fontWeight(.bold).foregroundStyle(Color.ink).padding(.horizontal,12).frame(height:30)
                        .background(Color.lime,in:Capsule())
                }
                Spacer()
                Button { open(.integrations) } label: { Text("Integrations") }
                Button(action:apps) { Text("Running apps") }
                Button { keys.begin(nil); settings() } label: { Image(systemName:"gearshape").frame(width:24,height:28) }
                    .accessibilityLabel("Settings").help("Settings")
            }.foregroundStyle(Color.violet)
        }.panelNavigation(vertical:true).font(.system(size:12,weight:.medium))
            .foregroundStyle(Color.cream).padding(17).frame(width:460)
            .modifier(Rail()).preferredColorScheme(.dark)
    }

    @ViewBuilder private var header:some View {
        switch section {
        case .shortcuts: EmptyView()
        case .menu:
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Text(library.native ? "Menu bar" : "Floating sunglasses").fontWeight(.bold)
                    Spacer()
                    Button {
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!)
                    } label: { Label("Manage other icons",systemImage:"arrow.up.right.square") }
                        .foregroundStyle(Color.violet)
                }
                HStack(spacing:12) {
                    Button { library.native.toggle() } label: {
                        Label("Use menu bar",systemImage:library.native ? "checkmark.square.fill" : "square")
                    }
                    Button { library.compact.toggle() } label: {
                        Label("Glasses only",systemImage:library.compact ? "checkmark.square.fill" : "square")
                    }.disabled(!library.native).opacity(library.native ? 1 : 0.5)
                    Button { library.menuColor.toggle() } label: {
                        Label("Color",systemImage:library.menuColor ? "checkmark.square.fill" : "square")
                    }.disabled(!library.native).opacity(library.native ? 1 : 0.5)
                    Spacer()
                    Text("\(ordered.count) pinned").foregroundStyle(Color.dim)
                }
            }
        case .active:
            VStack(alignment:.leading,spacing:5) {
                Text("Active widget bar · \(ordered.count) pinned").fontWeight(.bold)
                Text("Click the glasses or use your shortcut. Drag pinned rows to reorder.").foregroundStyle(Color.dim)
            }
        case .library:
            HStack {
                Text("Open a widget or pin it to either bar.").foregroundStyle(Color.dim)
                Spacer()
                Text("Menu").frame(width:48)
                Text("Active").frame(width:48)
            }.padding(.trailing,6)
        }
    }

    private func row(_ item:Widget) -> some View {
        let pinned = section != .library && ordered.contains(item)
        let title = library.title(item)
        return HStack(spacing:5) {
            if pinned {
                Image(systemName:"line.3.horizontal").foregroundStyle(Color.dim).frame(width:20,height:34)
                    .contentShape(Rectangle()).draggable(item.id).help("Drag to reorder")
            }
            Button { open(item) } label: {
                HStack(spacing:9) {
                    if case .app(let id) = item, let url = WidgetLink.application(id) {
                        Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:21,height:21)
                    } else {
                        Image(systemName:library.icon(item)).foregroundStyle(Color.violet).frame(width:21)
                    }
                    Text(title).lineLimit(1)
                    Spacer()
                }.frame(height:38).contentShape(Rectangle())
            }.help("Open " + title)
            if section == .library {
                pin(item,menu:true)
                pin(item,menu:false)
            } else {
                if pinned {
                    move(item,-1).disabled(ordered.first == item)
                    move(item,1).disabled(ordered.last == item)
                }
                pin(item,menu:inMenu)
            }
        }.padding(.horizontal,8)
            .background((pinned ? Color.lime : Color.white).opacity(pinned ? 0.085 : 0.04),in:RoundedRectangle(cornerRadius:10))
            .dropDestination(for:String.self) { ids,_ in
                guard pinned,let id = ids.first, let from = ordered.firstIndex(where:{ $0.id == id }),
                      let to = ordered.firstIndex(of:item),from != to else { return false }
                library.move(ordered[from],by:to-from,inMenu:inMenu)
                return true
            }
    }

    private func pin(_ item:Widget,menu:Bool) -> some View {
        let pinned = (menu ? library.persistent : library.pinned).contains(item)
        let locked = library.requiresAccess(item) != nil
        let title = library.title(item)
        let label = locked ? "Enable " + title : (pinned ? "Unpin " : "Pin ") + title + (menu ? " · Menu bar" : " · Active bar")
        return Button {
            if locked { open(item) } else { library.toggle(item,inMenu:menu) }
        } label: {
            Image(systemName:locked ? "lock" : pinned ? "pin.fill" : "pin")
                .foregroundStyle(pinned ? Color.lime : Color.dim)
                .frame(width:section == .library ? 48 : 30,height:32).contentShape(Rectangle())
        }.help(label).accessibilityLabel(label)
    }

    private func move(_ item:Widget,_ step:Int) -> some View {
        Button { library.move(item,by:step,inMenu:inMenu) } label: {
            Image(systemName:step < 0 ? "chevron.up" : "chevron.down")
                .frame(width:25,height:32).contentShape(Rectangle())
        }.accessibilityLabel(step < 0 ? "Move left" : "Move right")
         .help(step < 0 ? "Move left" : "Move right")
    }
}
