import SwiftUI
import Carbon.HIToolbox

enum BrowseKey {
    case next, previous, open

    init?(_ event:NSEvent, horizontal:Bool = false) {
        let flags = event.modifierFlags.intersection([.command,.option,.control,.shift])
        guard flags.isEmpty || flags == .shift else { return nil }
        if event.keyCode == kVK_Tab {
            self = flags.contains(.shift) ? .previous : .next
            return
        }
        guard flags.isEmpty else { return nil }
        switch Int(event.keyCode) {
        case kVK_Return,kVK_ANSI_KeypadEnter: self = .open
        case kVK_DownArrow where !horizontal, kVK_RightArrow where horizontal: self = .next
        case kVK_UpArrow where !horizontal, kVK_LeftArrow where horizontal: self = .previous
        default: return nil
        }
    }

    // Store identity, never an index into a list that can change during navigation.
    // If the selected item just disappeared, Return must not open its replacement.
    func target<ID:Equatable>(in ids:[ID],from current:ID?) -> ID? {
        guard let current else { return self == .previous ? ids.last : ids.first }
        guard let i = ids.firstIndex(of:current) else {
            return self == .open ? nil : target(in:ids,from:nil)
        }
        switch self {
        case .next: return ids[(i+1) % ids.count]
        case .previous: return ids[(i+ids.count-1) % ids.count]
        case .open: return current
        }
    }
}

final class LauncherWindow: NSWindow {
    fileprivate weak var panelKeys: PanelKeyView?
    override var canBecomeKey: Bool { true }
    var capture: ((NSEvent) -> Bool)?
    var key: (NSEvent) -> Bool = { _ in false }
    // LSUIElement apps have no Edit menu to dispatch the standard shortcuts.
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        if event.type == .keyDown, capture?(event) == true { return true }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let key = event.charactersIgnoringModifiers,
           let action = ["a":"selectAll:","x":"cut:","c":"copy:","v":"paste:","z":"undo:"][key],
           firstResponder is NSTextView {
            return NSApp.sendAction(Selector(action),to:firstResponder,from:self)
        }
        return super.performKeyEquivalent(with:event)
    }
    override func sendEvent(_ event:NSEvent) {
        if event.type == .leftMouseDown { panelKeys?.reset() }
        if event.type == .keyDown {
            if capture?(event) == true { return }
            // Let the input method finish composing before handling Return or arrows.
            if (firstResponder as? NSTextView)?.hasMarkedText() != true {
                if panelKeys?.handle(event) == true { return }
                if key(event) { return }
            }
        }
        super.sendEvent(event)
    }
}

// A panel opts in for its own window only. The search field can keep the
// insertion point while Tab moves the highlighted result.
private final class PanelKeyView:NSView {
    var handle:(NSEvent) -> Bool = { _ in false }
    var reset:() -> Void = {}
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? LauncherWindow)?.panelKeys = self
    }
    override func hitTest(_ point:NSPoint) -> NSView? { nil }
}

private struct PanelKeys:NSViewRepresentable {
    var reset:() -> Void = {}
    let handle:(NSEvent) -> Bool
    func makeNSView(context:Context) -> PanelKeyView { PanelKeyView() }
    func updateNSView(_ view:PanelKeyView,context:Context) { view.handle = handle; view.reset = reset }
    static func dismantleNSView(_ view:PanelKeyView,coordinator:()) { view.handle = { _ in false }; view.reset = {} }
}

extension View {
    func keyboardHighlight(_ active:Bool,radius:CGFloat = 10) -> some View {
        overlay {
            if active {
                RoundedRectangle(cornerRadius:radius,style:.continuous)
                    .strokeBorder(Color.lime,lineWidth:1.6)
                    .background(Color.lime.opacity(0.09),in:RoundedRectangle(cornerRadius:radius,style:.continuous))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }.accessibilityAddTraits(active ? .isSelected : [])
    }
}

// SwiftUI supplies the current controls in view order. Identity stays with
// the control across refreshes, including rows that change position.
private struct PanelStop {
    enum Kind {
        case button(() -> Void)
        case field(FocusState<Bool>.Binding,((BrowseKey,Bool) -> Bool)?)
        case slider((Int) -> Void)
    }
    let id:UUID
    let kind:Kind
    var field:FocusState<Bool>.Binding? {
        if case .field(let focus,_) = kind { return focus }
        return nil
    }
    var editing:Bool { field?.wrappedValue == true }
}

private struct PanelStops:PreferenceKey {
    static var defaultValue:[PanelStop] { [] }
    static func reduce(value:inout [PanelStop],nextValue:() -> [PanelStop]) {
        value.append(contentsOf:nextValue())
    }
}

private struct HighlightedStop:EnvironmentKey {
    static let defaultValue:UUID? = nil
}

private extension EnvironmentValues {
    var panelSelection:UUID? {
        get { self[HighlightedStop.self] }
        set { self[HighlightedStop.self] = newValue }
    }
}

private struct ControlStop:ViewModifier {
    let kind:PanelStop.Kind
    @Environment(\.isEnabled) private var enabled
    @Environment(\.panelSelection) private var selected
    @State private var id = UUID()

    private var showRing:Bool {
        // Search uses its own highlighted result while the cursor stays in the field.
        if case .field(_, .some) = kind { return false }
        return enabled && selected == id
    }
    private func inset(height:CGFloat) -> CGFloat {
        if case .field = kind { return -6 }
        return height < 23 ? -5 : 0
    }
    func body(content:Content) -> some View {
        content.overlay {
            if showRing {
                GeometryReader { frame in
                    let ring = RoundedRectangle(cornerRadius:7,style:.continuous)
                    ring.strokeBorder(Color.ink,lineWidth:4)
                        .overlay(ring.strokeBorder(Color.lime,lineWidth:2))
                        .padding(inset(height:frame.size.height))
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .id(id)
        .preference(key:PanelStops.self,value:enabled ? [PanelStop(id:id,kind:kind)] : [])
    }
}

private struct PanelButtonStyle:PrimitiveButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        Button(configuration).buttonStyle(.plain)
            .modifier(ControlStop(kind:.button(configuration.trigger)))
    }
}

private struct PanelNavigation:ViewModifier {
    let vertical:Bool
    let dismissInfo:(() -> Bool)?
    @State private var selected:UUID?

    func body(content:Content) -> some View {
        ScrollViewReader { proxy in
            content.buttonStyle(PanelButtonStyle())
                .environment(\.panelSelection,selected)
                .overlayPreferenceValue(PanelStops.self) { stops in
                    PanelKeys(reset:{ selected = nil }) { event in
                        handle(event,stops:stops)
                    }.allowsHitTesting(false)
                        .onChange(of:stops.first(where:\.editing)?.id) { _,field in
                            if let field { selected = field }
                        }
                        .onChange(of:stops.map(\.id)) {
                            guard let selected else { return }
                            if stops.contains(where:{ $0.id == selected }) { proxy.scrollTo(selected) }
                            else { self.selected = nil }
                        }
                        .onChange(of:selected) {
                            if let selected { proxy.scrollTo(selected) }
                        }
                }
        }
    }

    private func handle(_ event:NSEvent,stops:[PanelStop]) -> Bool {
        let flags = event.modifierFlags.intersection([.command,.option,.control,.shift])
        if flags.isEmpty, event.keyCode == kVK_Escape, dismissInfo?() == true { return true }
        // The first editor gets initial focus in Grok, Studio and T3. On
        // a cold open AppKit can deliver Tab before FocusState catches up.
        let editorPending = event.window?.firstResponder is NSTextView
        let current = stops.first(where:{ $0.id == selected })
            ?? stops.first(where:\.editing)
            ?? (editorPending ? stops.first(where:{ $0.field != nil }) : nil)
        if case .field(_,let browse?) = current?.kind, let key = BrowseKey(event),
           browse(key,event.keyCode == kVK_Tab) { return true }
        if let direction = BrowseKey(event), event.keyCode == kVK_Tab || (vertical && direction != .open) {
            guard let id = direction.target(in:stops.map(\.id),from:current?.id) else { return true }
            selected = id
            for stop in stops {
                if let focus = stop.field { focus.wrappedValue = stop.id == id }
            }
            return true
        }
        guard flags.isEmpty,let current else { return false }
        switch current.kind {
        case .field: return false
        case .button(let press):
            guard BrowseKey(event) == .open || event.keyCode == kVK_Space else { return false }
            if !event.isARepeat { press() }
            return true
        case .slider(let adjust):
            switch Int(event.keyCode) {
            case kVK_LeftArrow,kVK_DownArrow: adjust(-1)
            case kVK_RightArrow,kVK_UpArrow: adjust(1)
            default: return false
            }
            return true
        }
    }
}

extension View {
    func panelNavigation(vertical:Bool = false,dismissInfo:(() -> Bool)? = nil) -> some View {
        modifier(PanelNavigation(vertical:vertical,dismissInfo:dismissInfo))
    }
    func panelField(_ focus:FocusState<Bool>.Binding,browse:((BrowseKey,Bool) -> Bool)? = nil) -> some View {
        focused(focus).modifier(ControlStop(kind:.field(focus,browse)))
    }
    func panelAction(_ action:@escaping () -> Void) -> some View {
        modifier(ControlStop(kind:.button(action)))
    }
    func panelSlider(_ adjust:@escaping (Int) -> Void) -> some View {
        modifier(ControlStop(kind:.slider(adjust)))
    }
}

// SwiftUI's borderless menus are native pop-up buttons on macOS. Resolve
// only the control under this marker in our own window, and let AppKit
// track menu navigation, selection and cancellation.
private final class MenuAnchor:NSView {
    override func hitTest(_ point:NSPoint) -> NSView? { nil }

    func open() {
        guard let root = window?.contentView else { return }
        let center = convert(NSPoint(x:bounds.midX,y:bounds.midY),to:root.superview)
        var view = root.hitTest(center)
        while let candidate = view {
            if let button = candidate as? NSPopUpButton {
                if button.isEnabled { button.performClick(nil) }
                return
            }
            view = candidate.superview
        }
    }
}

private struct MenuMarker:NSViewRepresentable {
    let anchor:MenuAnchor
    func makeNSView(context:Context) -> MenuAnchor { anchor }
    func updateNSView(_ view:MenuAnchor,context:Context) {}
}

private struct MenuStop:ViewModifier {
    @State private var anchor = MenuAnchor()
    func body(content:Content) -> some View {
        content.buttonStyle(.plain).background(MenuMarker(anchor:anchor))
            .modifier(ControlStop(kind:.button(anchor.open)))
    }
}

extension View {
    func panelMenu() -> some View { modifier(MenuStop()) }
}
