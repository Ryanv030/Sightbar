import Combine
import AppKit
import SwiftUI
import Carbon.HIToolbox

@MainActor
private final class Host: NSObject, NSApplicationDelegate {
    private let model = GuestList(apps:[])
    private let meters = Instruments()
    private let library = WidgetLibrary()
    private let studio = StudioModel()
    private var resumeStudio = false
    private let releases = ReleaseChecker()
    private var refreshTimer: Timer?
    private var towerTimer: Timer?
    private var towerSubscription: AnyCancellable?
    private var detail: LauncherWindow?
    private var previousApp:pid_t?
    private var noteHandoff:Task<Void,Never>?
    private var showing: Widget? {
        get { library.showing }
        set { library.showing = newValue }
    }
    private var layoutSubscription: AnyCancellable?
    private var readoutSubscription: AnyCancellable?
    private var update: Timer?
    private var shelf: LauncherWindow!
    private var bubble: NSPanel!
    private let hintLabel = NSTextField(labelWithString:"")
    private var handle: NSPanel!
    private var status: NSStatusItem?
    private var screen: NSScreen?
    private var sourceX: CGFloat?
    private var subscription: AnyCancellable?
    private var native:Bool { library.native }
    private var strip:MenuStrip?
    private var lastReadings = [MenuReading]()
    private var lastLimit:CGFloat = 0
    private var lastMenuColor:Bool?
    private var lastReleaseTag:String?
    private var lastMenuFrame = NSRect.zero
    private var menuSubscription:AnyCancellable?

    func applicationDidFinishLaunching(_ note: Notification) {
        if let path = argument("--icon") {
            do { try exportIcon(path,smallPath:argument("--compact-icon")); exit(0) }
            catch { print(error); exit(1) }
        }
        makeHandle()
        makeShelf()
        library.refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval:15,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.library.refresh(menuOnly:!self.shelf.isVisible)
                self.releases.checkIfDue()
            }
        }
        towerSubscription = library.tower.objectWillChange.receive(on:RunLoop.main).sink { [weak self] _ in
            self?.updateReadout()
        }
        refreshTower()
        towerTimer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTower() }
        }
        readoutSubscription = meters.objectWillChange.receive(on:RunLoop.main).sink { [weak self] _ in self?.updateReadout() }
        meters.start(library:library,visible:{ [weak self] in self?.shelf.isVisible == true || self?.detail != nil },
                     menuTick:{ [weak self] in self?.updateMenu() })
        updateReadout()
        screen = NSScreen.main
        model.available = (screen?.visibleFrame.width ?? 1200)-24
        if let path = argument("--row") ?? argument("--handle") {
            if let tab = argument("--tab").flatMap(Group.init(rawValue:)) { model.browsingApps = true; model.refresh(); model.choose(tab) }
            if CommandLine.arguments.contains("--shortcuts") {
                keys.bind = { _,_ in true }
                keys.start()
            }
            placeShelf()
            if let id = argument("--panel"), let item = (library.all + [.organize,.studio,.integrations]).first(where:{ $0.id == id }) {
                showWidget(item,snapshotPath:path,section:CommandLine.arguments.contains("--shortcuts") ? .shortcuts : .menu)
            } else {
                snapshot(argument("--row") == nil ? handle : shelf,to:path)
            }
            return
        }
        releases.changed = { [weak self] in self?.updateMenu() }
        releases.checkIfDue()
        installControl()
        menuSubscription = library.objectWillChange.receive(on:RunLoop.main).sink { [weak self] in
            guard let self else { return }
            if self.native != (self.status != nil) {
                self.installControl()
                self.placeShelf()
            } else { self.updateMenu() }
        }
        registerShortcut()
        if CommandLine.arguments.contains("--diagnostics") {
            print("Sightbar",ReleaseVersion.installed(),Bundle.main.bundlePath)
            print("Hotkeys",shortcuts.keys.sorted(),keys.label(.bar),library.focus.shortcut,library.bluetooth.shortcut,library.tower.shortcut)
            print("Accessibility",AXIsProcessTrusted(),"Widgets",library.all.count)
            if CommandLine.arguments.contains("--check-menu-access") {
                Task {
                    let report = await MenuAccessReport.check()
                    print("Menu access",report.title,"Finder",report.finderMenu,"Fan",report.fan)
                    fflush(stdout)
                }
            }
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline:.now()+2) { [weak self] in
                guard let self, let button = self.status?.button else { return }
                print("Native bar",self.strip?.parts.count ?? 0,"displayed",self.strip?.overflow.count ?? 0,"overflow",button.bounds,button.window?.frame as Any,
                      "visible",button.window?.occlusionState.contains(.visible) == true,"screen",button.window?.screen != nil)
                fflush(stdout)
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            center.addObserver(self,selector:#selector(changed),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(screensChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        layoutSubscription = library.$pinned.dropFirst().receive(on:RunLoop.main).sink { [weak self] _ in
            self?.placeShelf()
        }
        subscription = model.objectWillChange.debounce(for:.milliseconds(1),scheduler:RunLoop.main).sink { [weak self] _ in
            guard let self, self.shelf.isVisible, self.model.browsingApps else { return }
            self.placeShelf()
        }
        if !CommandLine.arguments.contains("--background") || CommandLine.arguments.contains("--compose") { openShelf() }
        if CommandLine.arguments.contains("--compose") {
            DispatchQueue.main.async { [weak self] in self?.showWidget(.app(Integration.grok.rawValue)) }
        } else if shelf.isVisible && !library.reviewedIntegrations {
            showWidget(.integrations)
        }
    }

    private func argument(_ name:String) -> String? {
        guard let i = CommandLine.arguments.firstIndex(of:name),i+1 < CommandLine.arguments.count else { return nil }
        return CommandLine.arguments[i+1]
    }

    private func snapshot(_ window:NSWindow,to path:String) {
        window.setFrameOrigin(NSPoint(x:-5000,y:-5000))
        window.orderBack(nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            let image = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:image)
            try! image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
            exit(0)
        }
    }

    @objc private func changed() {
        update?.invalidate()
        update = Timer.scheduledTimer(withTimeInterval:0.25,repeats:false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.shelf.isVisible {
                    if self.model.browsingApps { self.model.refresh() }
                    self.library.refresh()
                }
                self.refreshTower()
                self.placeHandle()
            }
        }
    }

    private func refreshTower() {
        if (!native && library.tower.gate.enabled && library.tower.showInHandle) || library.menuNeedsTower || (shelf.isVisible && library.needsTower) {
            library.tower.refresh()
        }
    }

    private let keys = GlobalShortcuts()
    private var shortcuts: [UInt32:EventHotKeyRef] = [:]
    private var lastPress = 0.0
    private var lastShortcut: UInt32?

    private func registerShortcut() {
        var type = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _,event,_ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                    nil,MemoryLayout<EventHotKeyID>.size,nil,&key) == noErr,
                  key.signature == 0x53474854 else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { (NSApp.delegate as? Host)?.hotKey(key.id,at:GetEventTime(event)) }
            return noErr
        },1,&type,nil,nil)
        keys.bind = { [weak self] action,chord in
            guard let self,result == noErr else { return false }
            return self.bind(action.rawValue,chord)
        }
        keys.changed = { [weak self] in
            guard let self else { return }
            self.library.focus.shortcut = self.keys.label(.focus)
            self.library.bluetooth.shortcut = self.keys.label(.bluetooth)
            self.library.tower.shortcut = self.keys.label(.tower)
        }
        keys.start()
    }

    private func bind(_ id:UInt32,_ chord:HotChord?) -> Bool {
        guard let chord else {
            if let old = shortcuts[id] {
                guard UnregisterEventHotKey(old) == noErr else { return false }
                shortcuts.removeValue(forKey:id)
            }
            return true
        }
        var ref: EventHotKeyRef?
        let key = EventHotKeyID(signature:0x53474854,id:id)
        guard RegisterEventHotKey(UInt32(chord.code),UInt32(chord.modifiers),key,GetApplicationEventTarget(),
                                  UInt32(kEventHotKeyExclusive),&ref) == noErr,let ref else { return false }
        if let old = shortcuts[id], UnregisterEventHotKey(old) != noErr {
            UnregisterEventHotKey(ref)
            return false
        }
        shortcuts[id] = ref
        return true
    }

    private func hotKey(_ id:UInt32,at now:TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard let action = ShortcutAction(rawValue:id), !keys.captureRegistered(action) else { return }
        guard lastShortcut != id || now-lastPress > 0.06 else { return }
        lastShortcut = id
        lastPress = now
        if id == 4 {
            runFocus()
            return
        }
        if id == 3 || id == 5 || id == 6 {
            let target = Widget.app(id == 6 ? library.tower.id : id == 5 ? library.bluetooth.id : Integration.grok.rawValue)
            if showing == target { closeShelf(); return }
            if !shelf.isVisible { openShelf() }
            if model.browsingApps { backToWidgets() }
            showWidget(target)
        } else { toggleWindow() }
    }

    private func activate(_ stop:ShelfStop) {
        library.highlighted = stop
        let item = stop.widget
        if item == .fans {
            toggleFans()
        } else if stop.menu || !library.hasMenu(item) {
            showWidget(item)
        } else if item == .app(library.focus.id) {
            runFocus()
        } else if library.notes.enabled {
            closeWidget()
            library.notes.refresh(recent:true) { [weak self] in
                guard let self else { return }
                let notes = self.library.notes
                guard self.library.hasMenu(item) else { notes.clear(); return }
                notes.copy { self.closeShelf() }
                if !notes.status.isEmpty { self.showHint(notes.status) }
                notes.clear()
            }
        } else {
            showWidget(item)
        }
    }

    private func toggleFans() {
        guard !meters.controls.busy else { return }
        closeWidget()
        guard AXIsProcessTrusted() else {
            closeShelf()
            let alert = NSAlert()
            alert.messageText = "Allow Sightbar to switch fan presets"
            alert.informativeText = "Enable Sightbar in Privacy & Security → Accessibility, then try again. Sightbar uses the Macs Fan Control menu to switch between Automatic and Full blast."
            alert.addButton(withTitle:"Open Accessibility")
            alert.addButton(withTitle:"Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            return
        }
        meters.controls.select(nil) { [weak self] success in
            guard let self, self.shelf.isVisible, self.detail == nil else { return }
            self.showHint(self.meters.controls.note)
            if success {
                DispatchQueue.main.asyncAfter(deadline:.now()+1.6) { [weak self] in self?.showHint(nil) }
            }
        }
    }

    private func runFocus() {
        if library.focus.apply() {
            closeShelf()
        } else {
            if !shelf.isVisible { openShelf() }
            if model.browsingApps { backToWidgets() }
            let target = Widget.app(library.focus.id)
            if showing != target { showWidget(target) }
        }
    }

    private func floatingPanel(_ size: CGSize) -> NSPanel {
        let panel = NSPanel(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        return panel
    }

    private func makeHandle() {
        handle = floatingPanel(Handle.size)
        handle.title = "Sunglasses"
        let view = Handle(frame:NSRect(origin:.zero,size:Handle.size))
        view.tower = { [weak self] in self?.hotKey(6) }
        view.details = { [weak self] in self?.showWidget(.fans) }
        view.toggle = { [weak self] in self?.toggleWindow() }
        view.options = { [weak self] in self?.options() }
        view.anchor = { [weak self] x in
            guard let self,let area = NSScreen.screens.first?.visibleFrame else { return }
            let fraction = min(1,max(0,(x-area.minX)/area.width))
            UserDefaults.standard.set(fraction,forKey:"handleFraction")
            self.placeHandle()
            if self.shelf.isVisible { self.closeWidget(); self.placeShelf() }
        }
        handle.contentView = view
    }

    private func installControl() {
        if let status { NSStatusBar.system.removeStatusItem(status); self.status = nil }
        strip = nil
        if native {
            handle.orderOut(nil)
            let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
            item.autosaveName = "Sightbar"
            item.isVisible = true
            item.button?.image = NSImage(systemSymbolName:"sunglasses.fill",accessibilityDescription:"Sightbar")
            item.button?.toolTip = "Widgets · Right-click for options"
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
            status = item
            updateReadout()
        } else {
            updateReadout()
            placeHandle()
            handle.orderFrontRegardless()
        }
    }

    private func top(_ display:NSScreen) -> CGFloat {
        min(display.visibleFrame.maxY,display.frame.maxY-max(display.safeAreaInsets.top,NSStatusBar.system.thickness))
    }

    private func placeHandle() {
        guard !native,let display = NSScreen.screens.first else { return }
        let area = display.visibleFrame
        let fraction = UserDefaults.standard.object(forKey:"handleFraction") as? Double ?? 0.5
        let x = min(area.maxX-handle.frame.width-5,max(area.minX+5,area.minX+area.width*fraction-handle.frame.width/2))
        handle.setFrameOrigin(NSPoint(x:floor(x),y:top(display)-Handle.size.height))
    }

    @objc private func screensChanged() {
        closeShelf()
        screen = NSScreen.screens.first
        strip = nil
        updateReadout()
        placeHandle()
    }

    private func makeShelf() {
        let view = Shelf(model:model,library:library,meters:meters,launch:{ [weak self] guest, force in self?.launch(guest,forceApp:force) },
                         widget:{ [weak self] kind in self?.showWidget(kind) },
                         activate:{ [weak self] stop in self?.activate(stop) },
                         permission:{ [weak self] in self?.enableMenus() },
                         back:{ [weak self] in self?.backToWidgets() },
                         hint:{ [weak self] text in self?.showHint(text) })
        let rect = NSRect(x:0,y:0,width:Shelf.width(model,library),height:Shelf.height(model))
        shelf = LauncherWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        shelf.key = { [weak self] event in self?.key(event) ?? false }
        shelf.title = "Active widget bar"
        shelf.isReleasedWhenClosed = false
        shelf.isOpaque = false
        shelf.backgroundColor = .clear
        shelf.hasShadow = true
        shelf.level = .popUpMenu
        shelf.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        let content = NSHostingView(rootView:view)
        content.sizingOptions = []
        shelf.contentView = content
        bubble = floatingPanel(.zero)
        bubble.ignoresMouseEvents = true
        let background = NSView()
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.backgroundColor = NSColor(white:0.09,alpha:0.98).cgColor
        hintLabel.font = .systemFont(ofSize:12,weight:.medium)
        hintLabel.textColor = .white
        hintLabel.alignment = .center
        background.addSubview(hintLabel)
        bubble.contentView = background
    }

    private func showHint(_ text:String?) {
        guard let text, shelf.isVisible, detail == nil else { bubble.orderOut(nil); return }
        hintLabel.stringValue = text
        let w = min(440,ceil(hintLabel.intrinsicContentSize.width)+24)
        let bounds = screen?.visibleFrame ?? shelf.frame
        let x = max(bounds.minX+6,min(NSEvent.mouseLocation.x-w/2,bounds.maxX-w-6))
        bubble.setFrame(NSRect(x:floor(x),y:shelf.frame.minY-32,width:w,height:26),display:true)
        hintLabel.frame = NSRect(x:8,y:5,width:w-16,height:16)
        bubble.orderFrontRegardless()
    }

    private func placeShelf() {
        guard let screen else { return }
        let area = screen.visibleFrame
        let width = Shelf.width(model,library)
        let useHandle = !native && screen == NSScreen.screens.first
        let anchor = useHandle ? handle.frame.midX : sourceX ?? area.midX
        let x = max(area.minX+8,min(anchor-width/2,area.maxX-width-8))
        let y = top(screen) - (useHandle ? Handle.size.height : 0) - 5 - Shelf.height(model)
        let frame = NSRect(x:floor(x),y:y,width:width,height:Shelf.height(model))
        if shelf.frame != frame { shelf.setFrame(frame,display:true) }
        if let detail, let showing, showing != .organize, shelf.isVisible {
            detail.setFrameOrigin(panelOrigin(detail.frame.size,for:showing))
        }
    }

    private func closeShelf() {
        if shelf?.isVisible == true { resumeStudio = showing == .studio && studio.awaitingReply }
        closeWidget()
        bubble?.orderOut(nil)
        shelf?.orderOut(nil)
        library.barVisible = false
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard !studio.fileDialog else { return }
        // Shortcuts briefly takes focus to show its menu-bar UI. Closing
        // here would cancel the very request we just started.
        guard library.notes.busy, let window = detail ?? shelf,
              NoteHandoff.isHelper(NSWorkspace.shared.frontmostApplication?.bundleIdentifier) else {
            closeShelf()
            return
        }
        noteHandoff?.cancel()
        noteHandoff = Task { [weak self,weak window] in
            // Let permission prompts finish. Never revive a dismissed panel
            // or take focus from an unrelated app the user switched to.
            let deadline = ContinuousClock.now + .seconds(WhisperNotes.timeout + 1)
            while ContinuousClock.now < deadline {
                do { try await Task.sleep(for:.milliseconds(50)) } catch { return }
                guard let self,let window,(self.detail ?? self.shelf) === window,!NSApp.isActive else { return }
                let front = NSWorkspace.shared.frontmostApplication
                switch NoteHandoff.decide(frontPID:front?.processIdentifier,bundle:front?.bundleIdentifier,
                                          previous:self.previousApp,busy:self.library.notes.busy) {
                case .wait: continue
                case .restore:
                    NSApp.activate(ignoringOtherApps:true)
                    window.makeKeyAndOrderFront(nil)
                case .dismiss: self.closeShelf()
                }
                return
            }
            if let self,let window,(self.detail ?? self.shelf) === window,!NSApp.isActive { self.closeShelf() }
        }
    }

    private func openShelf(at click: NSPoint? = nil, resume:Bool = false) {
        library.barVisible = true
        let returnToReply = resume && resumeStudio && studio.awaitingReply
        resumeStudio = false
        if !shelf.isVisible {
            // Establish a fresh baseline after the slower background sampling interval.
            library.network.tick(visible:true)
            previousApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
            (handle.contentView as? Handle)?.didOpenShelf()
        }
        closeWidget()
        meters.refreshSound()
        meters.refreshFansIfNeeded()
        model.browsingApps = false
        library.highlighted = nil
        library.refresh()
        model.choose(.all)
        sourceX = click?.x
        screen = click.flatMap { point in NSScreen.screens.first { $0.frame.contains(point) } } ?? NSScreen.screens.first
        model.available = (screen?.visibleFrame.width ?? 1200)-24
        placeShelf()
        NSApp.activate(ignoringOtherApps:true)
        shelf.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
        shelf.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            shelf.animator().alphaValue = 1
        }
        if returnToReply { showWidget(.studio) }
    }

    private func updateMenu() {
        guard native, let status,let button = status.button else { return }
        let readings = library.displayed.map { MenuReading.make($0,library:library,meters:meters) }
        let screen = button.window?.screen ?? NSScreen.screens.first
        if let window = button.window, lastMenuFrame != window.frame,
           CommandLine.arguments.contains("--diagnostics") {
            lastMenuFrame = window.frame
            print("Menu placement",window.frame,"on display",window.screen != nil,"showing",strip?.parts.count ?? 0)
            fflush(stdout)
        }
        let space = screen?.auxiliaryTopRightArea?.width ?? (screen?.frame.width ?? 1200)/2
        var limit = min(360,max(130,space*0.45))
        // The status window is right-aligned. Leave room for the system's
        // margins and keep the left edge clear of the camera housing.
        let padding:CGFloat = 4
        if strip == nil || button.window?.screen == nil || button.window?.frame.height == 0 {
            // A crowded menu may park a new status item entirely off screen.
            // Request just the glasses until macOS gives us an actual position.
            limit = 22
        } else if let area = screen?.auxiliaryTopRightArea,let frame = button.window?.frame,
           frame.maxX > area.minX,frame.maxX <= area.maxX,frame.width > 0 {
            let margins = max(0,frame.width-button.bounds.width) + padding
            limit = min(limit,max(22,floor(frame.maxX-area.minX-margins)))
        }
        guard strip == nil || readings != lastReadings || lastLimit != limit || lastMenuColor != library.menuColor || lastReleaseTag != releases.available else { return }
        lastReleaseTag = releases.available
        lastReadings = readings
        lastLimit = limit
        lastMenuColor = library.menuColor
        let current = MenuStrip(readings,limit:limit)
        strip = current
        let size = current.width+padding
        if status.length != size { status.length = size }
        button.imageScaling = .scaleNone
        button.image = current.image(color:library.menuColor,update:releases.available != nil)
        let labels = (releases.available.map { ["Sightbar \($0) available"] } ?? []) + readings.map { $0.help }
        button.toolTip = (["Sightbar"] + labels + ["Right-click to customize"]).joined(separator:"\n")
        button.setAccessibilityLabel((["Sightbar"] + labels).joined(separator:", "))
    }

    private func updateReadout() {
        if native { updateMenu(); return }
        guard let badge = handle.contentView as? Handle else { return }
        let tower = library.tower
        let width = badge.display(meters.reading,index:meters.index,visible:meters.showRPM,
                                  activity:!native && tower.showInHandle ? tower.live : nil,summary:tower.summary)
        if width != handle.frame.width {
            handle.setContentSize(NSSize(width:width,height:Handle.size.height))
            placeHandle()
        }
    }

    @objc private func toggleReading() {
        meters.showRPM.toggle()
        if meters.showRPM { meters.refreshFansIfNeeded() }
    }

    @objc private func checkMenuAccess() {
        closeShelf()
        Task {
            let report = await MenuAccessReport.check()
            let alert = NSAlert()
            alert.messageText = report.title
            alert.informativeText = report.details + "\n\nRunning copy\n" + Bundle.main.bundlePath
            alert.addButton(withTitle:"Done")
            alert.addButton(withTitle:"Check again")
            if !report.trusted { alert.addButton(withTitle:"Open Accessibility") }
            NSApp.activate(ignoringOtherApps:true)
            switch alert.runModal() {
            case .alertSecondButtonReturn: checkMenuAccess()
            case .alertThirdButtonReturn:
                NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            default: break
            }
        }
    }

    @objc private func enableMenus() {
        closeShelf()
        let alert = NSAlert()
        alert.messageText = "Use apps’ menu bar controls?"
        alert.informativeText = "With Accessibility access, Sightbar can press an app’s first status icon when you click it. This can open a menu or run the icon’s action. Option-click will always open the app instead. The live widgets work without access."
        alert.addButton(withTitle:"Continue to macOS")
        alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt:true] as CFDictionary)

    }

    @objc private func browseApps() {
        if !shelf.isVisible { openShelf() }
        closeWidget()
        showHint(nil)
        model.refresh()
        model.choose(.all)
        model.browsingApps = true
        placeShelf()
    }

    private func backToWidgets() {
        closeWidget()
        showHint(nil)
        model.browsingApps = false
        model.choose(.all)
        placeShelf()
    }

    private func panelOrigin(_ size:CGSize,for kind:Widget) -> NSPoint {
        let anchor = shelf.isVisible ? shelf.frame : handle.frame
        let area = (shelf.isVisible ? screen : NSScreen.screens.first)?.visibleFrame ?? anchor
        let offset = shelf.isVisible && !model.browsingApps && kind != .organize && kind != .studio && kind != .integrations ? library.layout(available:model.available).offset(kind) : 0
        let x = anchor.midX + offset - size.width/2
        return NSPoint(x:floor(max(area.minX+8,min(area.maxX-size.width-8,x))),y:anchor.minY-size.height-6)
    }

    private func closeWidget() {
        noteHandoff?.cancel()
        noteHandoff = nil
        guard detail != nil else { library.notes.clear(); return }
        keys.begin(nil)
        detail?.orderOut(nil)
        detail = nil
        showing = nil
        if NSApp.isActive && shelf.isVisible { shelf.makeKey() }
    }

    private func showWidget(_ kind:Widget,snapshotPath:String? = nil,section:WidgetOrganizer.Section = .menu) {
        showHint(nil)
        if showing == kind { closeWidget(); return }
        let previous = showing
        closeWidget()
        showing = kind
        meters.refreshFansIfNeeded()
        meters.refreshSound()
        let root: AnyView
        let close: () -> Void = { [weak self] in
            guard self?.showing == kind else { return }
            self?.closeWidget()
        }
        // Return directly to the saved widget after its Enable button.
        var returnTo = kind
        var requested = library.requiresAccess(kind)
        if kind == .integrations, case .custom(let id) = previous, !library.notes.enabled,
           library.design(id)?.readings.contains(.whisper) == true {
            requested = .whisper
            returnTo = .custom(id)
        }
        if kind == .integrations, case .custom(let id) = previous, !library.bluetooth.gate.enabled,
           library.design(id)?.usesBluetooth == true {
            requested = .bluetooth
            returnTo = .custom(id)
        }
        if kind == .integrations || requested != nil {
            let firstRun = !library.reviewedIntegrations
            root = AnyView(IntegrationPanel(library:library,requested:requested,save:{ [weak self] choices in
                guard let self else { return }
                self.library.setIntegrations(choices)
                self.library.refresh()
                self.refreshTower()
                self.updateReadout()
                close()
                if let requested, choices.contains(requested) { self.showWidget(returnTo) }
                else if firstRun && !choices.isEmpty { self.showWidget(.organize) }
            },close:close))
        } else if case .app(let id) = kind {
            guard let entry = library.lookup(id) else { showing = nil; return }
            entry.refresh()
            root = entry.panel(close:close)
        } else if kind == .studio {
            root = AnyView(StudioView(model:studio,library:library,meters:meters,close:close,
                open:{ [weak self] item in self?.showWidget(item) }))
        } else if case .custom(let id) = kind, let record = library.record(id) {
            if snapshotPath == nil, let design = record.active {
                if design.readings.contains(.whisper) { library.notes.refresh(recent:design.isNotes && record.design.isNotes) }
                library.refreshFeed(id)
            }
            root = AnyView(CustomPanel(id:id,original:record.design,meters:meters,library:library,studio:studio,
                open:{ [weak self] item in
                    if item == self?.showing { self?.closeWidget() }
                    self?.showWidget(item)
                },close:close,heightChanged:{ [weak self] height in
                    // Expand down from the shelf so existing controls stay in place.
                    guard let self, self.showing == kind, let window = self.detail else { return }
                    var frame = window.frame
                    let next = ceil(height)
                    guard next > 0, abs(frame.height - next) >= 1 else { return }
                    frame.origin.y = frame.maxY - next
                    frame.size.height = next
                    window.setFrame(frame,display:true)
                }))
        } else if kind == .organize {
            root = AnyView(WidgetOrganizer(library:library,keys:keys,
                open:{ [weak self] item in self?.showWidget(item) },
                apps:{ [weak self] in self?.browseApps() },
                settings:{ [weak self] in self?.options() },close:close,section:section))
        } else {
            root = AnyView(WidgetPanel(meters:meters,widget:kind,close:close,
                               openApp:{ [weak self] in self?.openRelated(kind) },
                               openMenu:{ [weak self] in
                if !AXIsProcessTrusted() { self?.enableMenus() }
                else if let guest = Guest.running().first(where:{ $0.id == Instruments.fanApp }) {
                    self?.launch(guest)
                } else { self?.openRelated(.fans) }
            }))
        }
        let view = NSHostingView(rootView:root)
        if shelf.isVisible { placeShelf() }
        let size = view.fittingSize
        let rect = NSRect(origin:panelOrigin(size,for:kind),size:size)
        let window = LauncherWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.level = .popUpMenu
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        window.contentView = view
        // Attach the panel's key handler before the first Tab after a cold
        // shortcut open, even if AppKit defers the first display pass.
        view.layoutSubtreeIfNeeded()
        if kind == .organize {
            window.capture = { [weak self] event in self?.keys.capture(event) ?? false }
        }
        if kind == .studio {
            window.capture = { [weak window,weak studio] event in
                studio?.clipboardShortcut(event,editingText:window?.firstResponder is NSTextView) ?? false
            }
        }
        window.key = { [weak self] event in
            guard let self, event.keyCode == 53 else { return false }
            if kind == .studio && self.studio.awaitingReply { self.studio.cancelReply() }
            else { self.closeWidget() }
            return true
        }
        detail = window
        if let snapshotPath { snapshot(window,to:snapshotPath); return }
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }

    private func openRelated(_ kind: Widget) {
        closeShelf()
        if kind == .sound {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:Instruments.fanApp) {
            NSWorkspace.shared.openApplication(at:url,configuration:.init())
        } else {
            openShelf()
            showHint("Macs Fan Control isn’t installed.")
        }
    }

    private func launch(_ guest:Guest,forceApp:Bool = false) {
        closeShelf()
        Launcher.open(guest,forceApp:forceApp) { [weak self] message in
            self?.openShelf()
            self?.showHint(message)
        }
    }

    private func key(_ event:NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers {
            case "q": quit()
            case "w": closeShelf()
            default: return false
            }
            return true
        }
        if !model.browsingApps, event.keyCode == kVK_DownArrow,
           event.modifierFlags.intersection([.shift,.option,.control]).isEmpty,
           let target = library.highlighted?.widget, (library.hasMenu(target) || target == .app(library.bluetooth.id)), library.pinned.contains(target) {
            if !event.isARepeat { showWidget(target) }
            return true
        }
        if let action = BrowseKey(event,horizontal:!model.browsingApps) {
            showHint(nil)
            if model.browsingApps {
                if let guest = model.navigate(action) {
                    if library.lookup(guest.id) != nil { showWidget(.app(guest.id)) }
                    else if guest.id == Instruments.fanApp { showWidget(.fans) }
                    else { launch(guest) }
                }
            } else if let target = action.target(in:library.stops,from:library.highlighted) {
                if action == .open {
                    if !event.isARepeat { activate(target) }
                } else {
                    library.highlighted = target
                }
            }
            return true
        }
        switch event.keyCode {
        case 53:
            if detail != nil { closeWidget() }
            else if !model.query.isEmpty { model.choose(.all) }
            else if model.browsingApps { backToWidgets() }
            else { closeShelf() }
        case 51:
            if !model.query.isEmpty { model.query.removeLast() }
        case 123,124:
            if model.browsingApps {
                model.changePage(event.keyCode == 123 ? -1 : 1)
            }
        default:
            guard event.modifierFlags.intersection([.control,.option,.function]).isEmpty,
                  let text = event.characters, !text.isEmpty, text.allSatisfy({ $0.isLetter || $0.isNumber || " .-_".contains($0) }) else { return false }
            if !model.browsingApps {
                if let slot = Int(text), (1...9).contains(slot) {
                    if library.pinned.indices.contains(slot-1) {
                        library.highlighted = ShelfStop(widget:library.pinned[slot-1],menu:library.hasMenu(library.pinned[slot-1]))
                        showWidget(library.pinned[slot-1])
                    }
                    return true
                }
                guard text.first?.isWhitespace == false else { return false }
                browseApps()
            }
            model.query += text
        }
        return true
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true { options(); return }
        if event?.modifierFlags.contains(.option) == true { toggleCompact(); return }
        let point = NSEvent.mouseLocation
        var target:Widget?
        if let event,event.type == .leftMouseUp,let button = status?.button,let window = button.window,let strip {
            let location = event.window === window ? event.locationInWindow : window.convertPoint(fromScreen:point)
            let local = button.convert(location,from:nil)
            target = strip.target(at:local.x - (button.bounds.width-strip.width)/2)
        }
        if target == .organize {
            let menu = NSMenu()
            addOverflow(to:menu)
            menu.addItem(.separator())
            menu.addItem(withTitle:"Customize Sightbar…",action:#selector(editWidgets),keyEquivalent:"").target = self
            menu.popUp(positioning:nil,at:point,in:nil)
        } else if let target {
            if showing == target { closeShelf(); return }
            if !shelf.isVisible { openShelf(at:point) }
            if model.browsingApps { backToWidgets() }
            if library.pinned.contains(target) { library.highlighted = ShelfStop(widget:target) }
            showWidget(target)
        } else if shelf.isVisible { closeShelf() }
        else { openShelf(at:point,resume:true) }
    }

    private func addOverflow(to menu:NSMenu) {
        for item in strip?.overflow ?? [] {
            let action = menu.addItem(withTitle:library.title(item),action:#selector(openOverflow(_:)),keyEquivalent:"")
            action.representedObject = item.id
            action.target = self
        }
    }

    @objc private func openOverflow(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let item = library.displayed.first(where:{ $0.id == id }) else { return }
        if !shelf.isVisible { openShelf() }
        if model.browsingApps { backToWidgets() }
        showWidget(item)
    }

    private func toggleWindow() {
        if shelf.isVisible { closeShelf() } else { openShelf(resume:true) }
    }

    private func options() {
        showHint(nil)
        let menu = NSMenu()
        func action(_ title:String,_ selector:Selector) {
            menu.addItem(withTitle:title,action:selector,keyEquivalent:"").target = self
        }
        if native,strip?.overflow.isEmpty == false {
            addOverflow(to:menu)
            menu.addItem(.separator())
        }
        action("Customize Sightbar…",#selector(editWidgets))
        action("Custom Widget Studio…",#selector(openStudio))
        if studio.acceptsWidgetPaste { action("Paste widget into Studio…",#selector(pasteWidget)) }
        action("Integrations…",#selector(openIntegrations))
        action("Agent Control Tower" + (shortcuts[6] == nil ? "" : "  " + library.tower.shortcut),#selector(openTower))
        action("Bluetooth" + (shortcuts[5] == nil ? "" : "  " + library.bluetooth.shortcut),#selector(openBluetooth))
        action(library.focus.actionTitle + (shortcuts[4] == nil ? "" : "  " + library.focus.shortcut),#selector(applyFocus))
        action("Running apps",#selector(browseApps))
        menu.addItem(.separator())
        action("Keyboard Shortcuts…  " + keys.label(.bar),#selector(editShortcuts))
        if let grok = keys.active[.grok] { menu.addItem(withTitle:"Grok Bot  " + grok.label,action:nil,keyEquivalent:"") }
        if native {
            action(library.menuColor ? "Use monochrome" : "Use Sightbar colors",#selector(toggleMenuColor))
            action(library.compact ? "Show persistent widgets" : "Glasses only",#selector(toggleCompact))
        } else {
            action(meters.showRPM ? "Hide RPM beside glasses" : "Show RPM beside glasses",#selector(toggleReading))
        }
        if !native && library.tower.gate.enabled {
            action(library.tower.showInHandle ? "Hide T3 beside glasses" : "Show T3 beside glasses",#selector(toggleTowerReading))
        }
        if !AXIsProcessTrusted() { action("Enable app menus…",#selector(enableMenus)) }
        action("Check Menu Access…",#selector(checkMenuAccess))
        action("Reset running app order",#selector(resetOrder))
        if !native { action("Center sunglasses",#selector(centerHandle)) }
        action(native ? "Use floating sunglasses" : "Use menu bar icon instead",#selector(switchControl))
        menu.addItem(.separator())
        let updates = menu.addItem(withTitle:releases.available.map { "Updates · \($0) available" } ?? "Updates",action:nil,keyEquivalent:"")
        let submenu = NSMenu()
        releases.addItems(to:submenu)
        updates.submenu = submenu
        action("Quit Sightbar",#selector(quit))
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }

    @objc private func openIntegrations() { openShelf(); showWidget(.integrations) }
    @objc private func openStudio() { openShelf(); showWidget(.studio) }
    @objc private func pasteWidget() {
        guard studio.acceptsWidgetPaste else { return }
        studio.pasteDesign()
        openStudio()
    }
    @objc private func openTower() { openShelf(); showWidget(.app(library.tower.id)) }
    @objc private func toggleTowerReading() {
        library.tower.showInHandle.toggle()
        refreshTower()
    }
    @objc private func openBluetooth() { openShelf(); showWidget(.app(library.bluetooth.id)) }
    @objc private func applyFocus() { hotKey(4) }

    @objc private func editShortcuts() {
        openShelf()
        showWidget(.organize,section:.shortcuts)
    }
    @objc private func editWidgets() {
        if !shelf.isVisible { openShelf() }
        if model.browsingApps { backToWidgets() }
        if showing != .organize { showWidget(.organize) }
    }
    @objc private func resetOrder() { model.resetOrder() }
    @objc private func centerHandle() {
        closeWidget()
        UserDefaults.standard.removeObject(forKey:"handleFraction")
        placeHandle()
        placeShelf()
    }
    @objc private func toggleMenuColor() { library.menuColor.toggle() }
    @objc private func toggleCompact() { library.compact.toggle() }
    @objc private func switchControl() {
        library.native.toggle()
        refreshTower()
        openShelf()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        if shelf != nil { openShelf(resume:true) }
        return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        library.network.setActive(false)
        for ref in shortcuts.values { UnregisterEventHotKey(ref) }
    }
}

@main
struct Sightbar {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().first == "--version" {
            let version = ReleaseVersion.installed()
            guard !version.isEmpty else { exit(1) }
            print(version)
            return
        }
        do {
            if let output = try WidgetTools.run(Array(CommandLine.arguments.dropFirst())) {
                print(output)
                return
            }
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
        let app = NSApplication.shared
        let host = Host()
        app.setActivationPolicy(.accessory)
        app.delegate = host
        withExtendedLifetime(host) { app.run() }
    }
}
