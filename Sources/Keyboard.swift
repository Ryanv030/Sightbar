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
    var key: (NSEvent) -> Bool = { _ in false }
    // LSUIElement apps have no Edit menu to dispatch the standard shortcuts.
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let key = event.charactersIgnoringModifiers,
           let action = ["a":"selectAll:","x":"cut:","c":"copy:","v":"paste:","z":"undo:"][key],
           firstResponder is NSTextView {
            return NSApp.sendAction(Selector(action),to:firstResponder,from:self)
        }
        return super.performKeyEquivalent(with:event)
    }
    override func sendEvent(_ event:NSEvent) {
        if event.type == .keyDown {
            // Let the input method finish composing before handling Return or arrows.
            if (firstResponder as? NSTextView)?.hasMarkedText() != true {
                if let panelKeys, let action = BrowseKey(event), panelKeys.handle(action) { return }
                if key(event) { return }
            }
        }
        super.sendEvent(event)
    }
}

// A panel opts in for its own window only. The search field can keep the
// insertion point while Tab moves the highlighted result.
private final class PanelKeyView:NSView {
    var handle:(BrowseKey) -> Bool = { _ in false }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? LauncherWindow)?.panelKeys = self
    }
    override func hitTest(_ point:NSPoint) -> NSView? { nil }
}

private struct PanelKeys:NSViewRepresentable {
    let handle:(BrowseKey) -> Bool
    func makeNSView(context:Context) -> PanelKeyView { PanelKeyView() }
    func updateNSView(_ view:PanelKeyView,context:Context) { view.handle = handle }
    static func dismantleNSView(_ view:PanelKeyView,coordinator:()) { view.handle = { _ in false } }
}

extension View {
    func onBrowseKey(_ handle:@escaping (BrowseKey) -> Bool) -> some View {
        background(PanelKeys(handle:handle))
    }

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
