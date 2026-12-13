import AppKit

// A nonactivating handle has its own space below the menu bar. It can't be
// evicted by a wide menu, other status items or the built-in camera cutout.
@MainActor
final class Handle: NSView {
    static let size = NSSize(width:48,height:21)
    var details: () -> Void = {}
    private let speed = NSTextField(labelWithString:"")
    private let fan = NSImageView()
    private let counts = NSTextField(labelWithString:"")
    var tower: () -> Void = {}
    func display(_ rpm:String, index:Int, visible:Bool, activity:TowerActivity?, summary:String) -> CGFloat {
        speed.stringValue = "\(rpm) RPM"
        speed.isHidden = !visible
        fan.isHidden = !visible
        let title = visible ? "Fan \(index+1) · \(rpm) RPM" : "Widgets"
        var width:CGFloat = visible ? 131 : Self.size.width
        counts.isHidden = activity == nil
        var help = title
        if let activity {
            let value = NSMutableAttributedString()
            func append(_ text:String,_ tint:NSColor) {
                value.append(NSAttributedString(string:text,attributes:[
                    .foregroundColor:tint,.font:NSFont.monospacedDigitSystemFont(ofSize:11,weight:.bold)]))
            }
            if visible { append("│  ",.white.withAlphaComponent(0.28)) }
            append("T3  ",.white)
            append("▶︎\(activity.count(.working))  ",shades.contentTintColor!)
            append("!\(activity.count(.attention))  ",NSColor(calibratedRed:1,green:0.75,blue:0.52,alpha:1))
            append("✓\(activity.count(.done))",fan.contentTintColor!)
            counts.attributedStringValue = value
            counts.frame = NSRect(x:width-4,y:3,width:ceil(value.size().width)+5,height:15)
            width = counts.frame.maxX + 7
            help += "  ·  T3 " + summary
        }
        toolTip = help + "  ·  Drag to move  ·  Right-click for options"
        setAccessibilityLabel(visible ? "Widgets, " + help : help)
        return width
    }
    var toggle: () -> Void = {}
    var options: () -> Void = {}
    var anchor: (CGFloat) -> Void = { _ in }
    private let shades = NSImageView()
    private var origin: NSPoint?
    private var startX: CGFloat = 0
    private var moved = false

    func didOpenShelf() {
        guard window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        shades.removeAllSymbolEffects(animated:false)
        shades.addSymbolEffect(.wiggle.clockwise.wholeSymbol,options:.nonRepeating.speed(1.4))
    }

    override init(frame: NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.maskedCorners = [.layerMinXMinYCorner,.layerMaxXMinYCorner]
        layer?.backgroundColor = NSColor(calibratedRed:0.074,green:0.067,blue:0.108,alpha:1).cgColor
        layer?.borderWidth = 0.7
        layer?.borderColor = NSColor.white.withAlphaComponent(0.21).cgColor
        shades.image = NSImage(systemSymbolName:"sunglasses.fill",accessibilityDescription:"Sightbar")
        shades.contentTintColor = NSColor(calibratedRed:0.8,green:0.98,blue:0.51,alpha:1)
        shades.imageScaling = .scaleProportionallyUpOrDown
        shades.frame = NSRect(x:11,y:4,width:26,height:13)
        addSubview(shades)
        fan.image = NSImage(systemSymbolName:"fanblades.fill",accessibilityDescription:"Fan readings")
        fan.contentTintColor = NSColor(calibratedRed:0.78,green:0.68,blue:1,alpha:1)
        fan.frame = NSRect(x:44,y:4,width:13,height:13)
        addSubview(fan)
        speed.font = .monospacedDigitSystemFont(ofSize:11, weight:.semibold)
        speed.textColor = .white
        speed.frame = NSRect(x:59,y:3,width:72,height:15)
        addSubview(speed)
        addSubview(counts)
        toolTip = "Widgets  ·  Drag to move  ·  Right-click for options"
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Show widgets")
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point:NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { toggle(); return true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.pointingHand) }
    override func rightMouseDown(with event:NSEvent) { options() }
    override func mouseDown(with event:NSEvent) {
        if event.modifierFlags.contains(.control) { options(); return }
        origin = NSEvent.mouseLocation
        startX = window?.frame.midX ?? 0
        moved = false
    }
    override func mouseDragged(with event:NSEvent) {
        guard let origin else { return }
        let offset = NSEvent.mouseLocation.x - origin.x
        guard moved || abs(offset) > 4 else { return }
        moved = true
        anchor(startX + offset)
    }
    override func mouseUp(with event:NSEvent) {
        guard origin != nil else { return }
        origin = nil
        let point = convert(event.locationInWindow,from:nil)
        if !moved && bounds.contains(point) {
            if !counts.isHidden && point.x >= counts.frame.minX { tower() }
            else if point.x > 40 && !speed.isHidden { details() }
            else { toggle() }
        }
    }
}
