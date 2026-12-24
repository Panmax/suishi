import AppKit
import SwiftUI
import Carbon.HIToolbox
import Combine
import UniformTypeIdentifiers
import UserNotifications
import ServiceManagement

/// Opt-in debug log: `defaults write app.suishi.calendar debug -bool true` → ~/Library/Logs/Suishi/debug.log
func dlog(_ s: @autoclosure () -> String) {
    guard UserDefaults.standard.bool(forKey: "debug") else { return }
    let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/Suishi", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("debug.log")
    let line = Data("\(Date().timeIntervalSince1970) \(s())\n".utf8)
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
    else { try? line.write(to: url) }
}

final class SuishiPanel: NSPanel {
    convenience init(calendarFrame: NSRect) {
        self.init(contentRect: calendarFrame, styleMask: [.borderless, .nonactivatingPanel],
                  backing: .buffered, defer: false)
        // hidePanel already fades the window. Avoid a second AppKit ordering animation.
        animationBehavior = .none
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    static weak var shared: AppDelegate?
    let model = AppModel()
    var statusItem: NSStatusItem!
    var panel: SuishiPanel!
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private(set) var keepOpen = false  // a modal dialog owns this panel session
    var bag = Set<AnyCancellable>()
    private var presented = false
    private var closingClick = false
    var hiding = false            // fading out; ordered out when the fade completes
    var hideGen = 0               // which fade a completion handler belongs to
    var outsideMonitor: Any?

    private var launchReminder: (day: YMD, anniversary: Bool)?

    // Never let a build directory, mounted installer or translocated copy claim the login item.
    static func canManageLoginItem(bundleID: String?, bundleURL: URL) -> Bool {
        guard bundleID == "app.suishi.calendar", bundleURL.pathExtension == "app" else { return false }
        let path = bundleURL.resolvingSymlinksInPath().pathComponents
        let roots = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        return roots.contains { path.starts(with: $0.resolvingSymlinksInPath().pathComponents) }
    }

    func applicationWillFinishLaunching(_ n: Notification) {
        AppDelegate.shared = self
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        let id = notification.request.identifier, body = notification.request.content.body
        DispatchQueue.main.async {
            let show = AppDelegate.shared?.model.reminders.mayPresent(id, body: body) == true
            done(show ? [.banner, .list] : [])
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let day = Reminder.day(response.notification.request.identifier) else { done(); return }
        let anniversary = Reminder.event(response.notification.request.identifier) != nil
        DispatchQueue.main.async {
            if let app = AppDelegate.shared {
                if app.panel == nil { app.launchReminder = (day, anniversary) }
                else { app.showPanel(reminder: day, anniversary: anniversary) }
            }
            done()
        }
    }

    func applicationDidBecomeActive(_ n: Notification) {
        // The panel may still be on Settings after the user returns from System Settings.
        if model.overlay == .settings { model.refreshLoginItem() }
        model.reminders.checkPermission()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        model.applyTheme()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            // The panel can resign key between a status click's down and up. Only consume that same click.
            NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self, weak b] event in
                guard let self, let b, let window = b.window, event.window === window else { return event }
                self.closingClick = self.panel.isVisible && !self.hiding
                return event
            }
        }
        model.onMenuChange = { [weak self] in self?.updateStatusItem() }
        model.onHotkeyChange = { [weak self] in self?.registerHotkey() }
        updateStatusItem()

        panel = SuishiPanel(calendarFrame: NSRect(x: 0, y: 0, width: model.panelW, height: model.panelH))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // Opening the panel doesn't activate the app, and AppKit hides tooltips of inactive apps by default.
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.delegate = self
        let host = NSHostingView(rootView: RootView(model: model))
        host.sizingOptions = []    // window and content size are both controlled by the saved panel size
        host.frame = NSRect(x: 0, y: 0, width: model.panelW, height: model.panelH)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        installKeyMonitor()
        registerHotkey()
        model.isUserEditingNote = { [weak self] in
            guard let self, let panel = self.panel else { return false }
            return panel.isVisible && (panel.firstResponder is NSTextView)
        }
        Updates.shared.isPanelVisible = { [weak self] in
            guard let self else { return true }
            return self.keepOpen || self.panel.isVisible || self.model.needsSave ||
                self.model.anniversaryDraft != nil || self.model.hasActiveCloudSync
        }
        Updates.shared.start()
        // live resize: keep the top-left corner where it is while dragging
        // @Published emits before the property changes. Layout only the latest complete size.
        model.$panelW.combineLatest(model.$panelH).dropFirst().removeDuplicates { $0 == $1 }
            .receive(on: DispatchQueue.main).sink { [weak self] w, h in
                guard let self, self.panel.isVisible, self.model.panelW == w, self.model.panelH == h else { return }
                let h = self.model.shownH, f = self.panel.frame
                self.panel.setFrame(NSRect(x: f.minX, y: f.maxY - h, width: self.model.shownW, height: h), display: true)
                self.panel.invalidateShadow()
            }.store(in: &bag)
        // Back on the calendar, arrows and Return belong to it again.
        model.$overlay.removeDuplicates().dropFirst().filter { $0 == .none }.receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self, self.model.overlay == .none, !(self.panel.firstResponder is ChecklistTextView) else { return }
            KeyFocus.shared.show(false)
            self.panel.makeFirstResponder(nil)
        }.store(in: &bag)
        model.$selected.removeDuplicates().dropFirst().sink { [weak self] _ in
            guard let self, let panel = self.panel else { return }
            if let editor = panel.firstResponder as? ChecklistTextView {
                if editor.hasMarkedText() { editor.unmarkText() }
                panel.makeFirstResponder(nil)
            }
        }.store(in: &bag)

        // holiday data: check shortly after launch, then hourly (actual download at most once per ~20h)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.model.holidaySync.check(force: false) }
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.model.holidaySync.check(force: false) }

        // day rollover / wake from sleep
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.model.refreshDay()
            self?.model.reminders.checkTime()
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in self?.model.refreshDay() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.model.refreshDay()
            self?.model.reminders.refresh()
        }

        model.reminders.connect(MacReminderCenter(center: .current()))
        for name in [Notification.Name.NSSystemTimeZoneDidChange, Notification.Name.NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.model.refreshDay()
                self?.model.reminders.refresh()
            }
        }
        if let target = launchReminder {
            launchReminder = nil
            showPanel(reminder: target.day, anniversary: target.anniversary)
        }

        // Keep login launches and background restarts quiet. A direct open from
        // Spotlight or Finder must work even if the menu bar has no free space.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if model.welcome || Self.isManualLaunch(event) {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.presented else { return }
                self.showPanel()
            }
        }
    }

    static func isManualLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        let source = event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        return ![keyAELaunchedAsLogInItem, keyAELaunchedAsServiceItem].contains {
            source == $0 || event.paramDescriptor(forKeyword: $0) != nil
        }
    }

    /// Opening the app again from Finder, Launchpad or Spotlight while it is running shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !keepOpen else { return .terminateCancel }
        if let draft = model.anniversaryDraft, draft.dirty || draft.adjustment != nil {
            if draft.adjustment == nil { draft.confirmation = .discard }
            showPanel()
            return .terminateCancel
        }
        if model.flushOnQuit() {
            // A last keystroke may have just been persisted. Let its add/cancel finish,
            // without ever hanging quit on an unresponsive notification service.
            guard model.reminders.busy else { return .terminateNow }
            Task { @MainActor in
                let deadline = ProcessInfo.processInfo.systemUptime + 1.5
                while self.model.reminders.busy && ProcessInfo.processInfo.systemUptime < deadline {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        keepOpen = true
        let alert = NSAlert()
        alert.messageText = "有记录未保存"
        alert.informativeText = "退出会丢失未保存的修改。可以返回岁时重试，或先在设置中导出记录。"
        alert.addButton(withTitle: "返回岁时")
        alert.addButton(withTitle: "放弃修改并退出").hasDestructiveAction = true
        alert.window.level = .popUpMenu + 1
        let choice = alert.runModal()
        keepOpen = false
        if choice == .alertSecondButtonReturn { return .terminateNow }
        showPanel()
        return .terminateCancel
    }

    // MARK: status item

    func updateStatusItem() {
        guard let b = statusItem?.button else { return }
        let t = YMD.today
        let lab = model.engine.label(t)
        let icon = Self.calendarIcon(day: t.d)
        b.font = NSFont.menuBarFont(ofSize: 0)
        switch model.menuStyle {
        case .icon:
            b.image = icon; b.title = ""; b.imagePosition = .imageOnly
        case .iconLunar:
            b.image = icon; b.title = " " + (lab?.day ?? ""); b.imagePosition = .imageLeading
        case .dateLunar:
            b.image = nil; b.title = "\(t.m)月\(t.d)日 \(lab?.day ?? "")"; b.imagePosition = .noImage
        case .full:
            b.image = nil; b.title = "\(t.m)月\(t.d)日 \(lab?.week ?? "") \(lab?.full ?? "")"; b.imagePosition = .noImage
        }
        b.toolTip = "\(t.y)年\(t.m)月\(t.d)日 \(lab?.week ?? "") · \(lab?.full ?? "")"
    }

    static func calendarIcon(day: Int) -> NSImage {
        let img = NSImage(size: NSSize(width: 17, height: 16), flipped: false) { _ in
            let body = NSRect(x: 1, y: 0.75, width: 15, height: 14)
            let path = NSBezierPath(roundedRect: body, xRadius: 3.2, yRadius: 3.2)
            NSColor.black.setStroke(); NSColor.black.setFill()
            path.lineWidth = 1.2; path.stroke()
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSRect(x: 0, y: 11.2, width: 17, height: 5).fill()
            NSGraphicsContext.restoreGraphicsState()
            // Center the digits' ink, not their text box: the line box carries descender space and
            // side bearings ("1" is narrow inside a tabular advance), which pushed numbers low and sideways.
            let font = NSFont.monospacedDigitSystemFont(ofSize: 8.8, weight: .semibold)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(day)", attributes: [.font: font, .foregroundColor: NSColor.black]))
            let ink = CTLineGetImageBounds(line, nil)
            let inner = NSRect(x: body.minX + 0.6, y: body.minY + 0.6, width: body.width - 1.2, height: 11.2 - body.minY - 0.6)
            guard let ctx = NSGraphicsContext.current?.cgContext else { return true }
            ctx.textPosition = CGPoint(x: inner.midX - ink.midX, y: inner.midY - ink.midY)
            CTLineDraw(line, ctx)
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc func statusClicked(_ sender: NSStatusBarButton) {
        defer { closingClick = false }
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu(); return }
        if closingClick && (hiding || !panel.isVisible) { return }
        togglePanel()
    }

    func showMenu() {
        let m = NSMenu()
        m.addItem(withTitle: "打开岁时", action: #selector(openFromMenu), keyEquivalent: "").target = self
        m.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "退出岁时", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = m
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }
    @objc func openFromMenu() { showPanel() }
    @objc func openSettings() { showPanel(settings: true) }

    // MARK: panel

    func togglePanel() {
        dlog("toggle visible=\(panel.isVisible)")
        model.dismissWelcome()          // they found the icon / shortcut: the first-run tip is done
        if panel.isVisible && !hiding && !keepOpen { hidePanel() }
        else { showPanel() }
    }

    func showPanel(reminder: YMD? = nil, anniversary: Bool = false, settings: Bool = false) {
        // A hotkey or Finder reopen must not put the calendar over a modal dialog.
        if keepOpen {
            if let reminder { model.preparePanel(reminder: reminder, anniversary: anniversary) }
            NSApp.activate()
            NSApp.modalWindow?.makeKeyAndOrderFront(nil)
            return
        }
        presented = true
        // Cancel an in-flight fade before showing the panel again.
        if hiding {
            hiding = false
            NSAnimationContext.runAnimationGroup { $0.duration = 0; panel.animator().alphaValue = 1 }
            panel.alphaValue = 1
            panel.ignoresMouseEvents = false
        }
        let wasHidden = !panel.isVisible
        if wasHidden { model.shownAt = Date() }
        if reminder != nil {
            if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() { editor.unmarkText() }
            panel.makeFirstResponder(nil)
        }
        var transaction = Transaction()
        transaction.disablesAnimations = wasHidden
        let oldPage = model.overlay
        withTransaction(transaction) {
            model.preparePanel(settings: settings, reminder: reminder, anniversary: anniversary)
        }
        positionPanel()
        if wasHidden && oldPage != model.overlay { panel.contentView?.layoutSubtreeIfNeeded() }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        if panel.firstResponder is ChecklistTextView, model.overlay == .none { panel.makeFirstResponder(nil) }
        dlog("show key=\(panel.isKeyWindow) active=\(NSApp.isActive)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in dlog("show+0.3 key=\(self?.panel.isKeyWindow ?? false) active=\(NSApp.isActive)") }
        if outsideMonitor == nil {
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, !self.keepOpen, !self.model.reminders.asking else { return }
                self.handleOutsideMouseDown(event, statusFrame: self.statusItem.button?.window?.frame)
            }
        }
    }

    func handleOutsideMouseDown(_ event: NSEvent, statusFrame: NSRect?) {
        // WindowServer can deliver the same press globally before the status button
        // gets mouseDown. Starting the fade here would make mouseUp reopen the panel.
        // Global events use screen coordinates. Right-click still closes before the menu.
        if event.type == .leftMouseDown, let statusFrame, statusFrame.contains(event.locationInWindow) { return }
        hidePanel()
    }

    func hidePanel() {
        guard panel.isVisible, !hiding else { return }
        dlog("hide \(Thread.callStackSymbols.prefix(4).joined(separator: " | "))")
        // Half-typed pinyin counts as written: closing the panel must not drop it.
        if let editor = panel.firstResponder as? ChecklistTextView { editor.commitComposition() }
        let wasOK = model.localIssue == nil
        if !model.writeNotes() && wasOK { return }   // leave the first save error visible
        hiding = true
        hideGen += 1
        let gen = hideGen
        if let m = outsideMonitor { NSEvent.removeMonitor(m); outsideMonitor = nil }
        // short fade like the system's menu-bar popovers; clicks fall through to what is underneath
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.hiding, self.hideGen == gen else { return }    // reopened (or hidden again) meanwhile
            self.hiding = false
            self.panel.orderOut(nil)
            KeyFocus.shared.show(false)
            self.model.panelDidHide()
            self.panel.alphaValue = 1
            self.panel.ignoresMouseEvents = false
            // a downloaded update waits for the panel to close; give a quick re-open a moment first
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Updates.shared.installIfIdle() }
        })
    }

    // A hidden status item can have a window at (0, 0), even when isVisible is true.
    static func isMenuAnchor(_ rect: NSRect, on screen: NSRect, thickness: CGFloat) -> Bool {
        !rect.isEmpty && screen.contains(NSPoint(x: rect.midX, y: rect.midY)) &&
            screen.maxY - rect.midY <= thickness + 8
    }

    func positionPanel() {
        let screens = NSScreen.screens
        var anchor = NSRect.zero
        if let b = statusItem.button, let w = b.window {
            anchor = w.convertToScreen(b.convert(b.bounds, to: nil))
        }
        let owner = screens.first { Self.isMenuAnchor(anchor, on: $0.frame, thickness: NSStatusBar.system.thickness) }
        guard let screen = owner ?? screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let vf = screen.visibleFrame
        if owner == nil {
            anchor = NSRect(x: vf.maxX, y: vf.maxY, width: 0, height: 0)
        }
        let limit = CGSize(width: vf.width - 16, height: vf.height - 12)
        if model.screenLimit != limit { model.screenLimit = limit }      // content is laid out at the same size
        let W = model.shownW, H = model.shownH
        var x = anchor.midX - W / 2
        x = min(max(x, vf.minX + 8), vf.maxX - W - 8)
        let y = max(vf.minY + 6, min(anchor.minY, vf.maxY) - H - 6)
        let frame = NSRect(x: x, y: y, width: W, height: H)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    func windowDidResignKey(_ n: Notification) {
        dlog("resignKey keepOpen=\(keepOpen)")
        if !keepOpen && !model.reminders.asking { hidePanel() }
    }

    // MARK: keyboard

    func installKeyMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] e in
            guard let self, self.panel.isVisible, e.window === self.panel || e.window == nil else { return e }
            return self.handleKey(e) ? nil : e
        }
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { e in
            KeyFocus.shared.show(false)
            return e
        }
    }

    func handleKey(_ e: NSEvent) -> Bool {
        // Do not log keystrokes or the text view while editing private notes.
        let editing = panel.firstResponder is NSTextView
        // composing with an input method (pinyin…): every key, Esc included, belongs to the IME
        if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) {
            if flags.intersection([.shift, .option, .control]) == .shift, Int(e.keyCode) == kVK_ANSI_L,
               model.overlay == .none, model.rangeEnd == nil, model.notesAvailable {
                model.toggleChecklist.send()
                return true
            }
            // Same pair as Notes: ⇧⌘L makes a checklist, ⇧⌘U checks the line.
            if flags.intersection([.shift, .option, .control]) == .shift, Int(e.keyCode) == kVK_ANSI_U,
               model.overlay == .none, model.rangeEnd == nil, model.notesAvailable {
                model.checkLine.send()
                return true
            }
            if Int(e.keyCode) == kVK_ANSI_Z, flags.intersection([.option, .control]).isEmpty {
                if let editor = panel.firstResponder as? ChecklistTextView {
                    editor.performUndo(redo: flags.contains(.shift))
                    return true
                }
                if !editing, model.overlay == .none, model.rangeEnd == nil, model.notesAvailable {
                    model.undoChecklist.send(flags.contains(.shift))
                    return true
                }
            }
            // No main menu in a menu-bar app, so the standard edit shortcuts are routed by hand.
            if editing, let ch = e.charactersIgnoringModifiers?.lowercased() {
                let edit: [String: Selector] = [
                    "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
                    "a": #selector(NSText.selectAll(_:)), "z": flags.contains(.shift) ? Selector(("redo:")) : Selector(("undo:")),
                ]
                if let sel = edit[ch] { return NSApp.sendAction(sel, to: nil, from: self) }
            }
            // Lowercased because Caps Lock, the usual 中 / 英 switch, may be on.
            let ch = e.charactersIgnoringModifiers?.lowercased() ?? ""
            switch (ch, flags.intersection([.shift, .option, .control])) {
            case ("w", []): hidePanel()
            case ("q", []): NSApp.terminate(nil)
            case (",", []): open(.settings)
            case ("f", []): if model.notesAvailable { open(.notes); model.focusSearch.send() }
            case ("t", .shift): open(.picker)
            // As in Calendar: ←→ day, ↑↓ week, ⌘←→ month. In text ⌘←→ still moves the caret.
            case (_, []) where [kVK_LeftArrow, kVK_RightArrow].contains(Int(e.keyCode)):
                guard !editing, model.overlay == .none, !model.popoverOpen else { return false }
                model.go(months: Int(e.keyCode) == kVK_LeftArrow ? -1 : 1)
                KeyFocus.shared.show(false)
            case ("n", []): if model.anniversaries.available, model.anniversaryDraft == nil { model.editAnniversary() }
            default: return false
            }
            return true
        }
        if model.popoverOpen {
            if Int(e.keyCode) == kVK_Tab { KeyFocus.shared.show(true) }
            return false
        }
        if Int(e.keyCode) == kVK_Tab, !(panel.firstResponder is ChecklistTextView) {
            // Focus SwiftUI gave the first control is hidden until now: show it before moving past it.
            let hidden = !KeyFocus.shared.visible && !KeyFocus.native && !editing && panel.firstResponder !== panel
            KeyFocus.shared.show(true)
            return hidden
        }
        if Int(e.keyCode) == kVK_Escape {
            if model.overlay == .none {
                if editing { panel.makeFirstResponder(nil); return true }
            } else {
                // One Esc leaves a page. Only a search with text in it is cleared first, as in any search field.
                if model.overlay == .notes, let field = panel.firstResponder as? NSTextView, !field.string.isEmpty {
                    field.selectAll(nil)
                    field.deleteBackward(nil)
                    return true
                }
                model.closeOverlay()
                if model.anniversaryDraft?.confirmation != nil { KeyFocus.shared.show(true) }
                return true
            }
            if model.rangeEnd != nil { model.finishRange(); return true }
            hidePanel(); return true
        }
        if editing || model.overlay != .none { return false }
        let onControl = KeyFocus.shared.visible && panel.firstResponder !== panel
        if onControl, [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(e.keyCode)) { return false }
        switch Int(e.keyCode) {
        case kVK_LeftArrow:
            if flags.contains(.shift) { model.go(years: -1) } else { model.move(days: -1) }
        case kVK_RightArrow:
            if flags.contains(.shift) { model.go(years: 1) } else { model.move(days: 1) }
        case kVK_UpArrow: model.move(days: -7)
        case kVK_DownArrow: model.move(days: 7)
        case kVK_Return, kVK_ANSI_KeypadEnter: model.focusTick += 1
        default:
            if e.charactersIgnoringModifiers?.lowercased() == "t" { model.goToday() } else { return false }
        }
        KeyFocus.shared.show(false)     // back to the calendar: Return writes the note again
        return true
    }

    /// An unsaved anniversary keeps its page.
    private func open(_ page: Overlay) { if model.anniversaryDraft == nil { model.overlay = page } }

    // MARK: hotkey ⌃⌥C

    func registerHotkey() {
        if let r = hotKeyRef {
            guard UnregisterEventHotKey(r) == noErr else {
                model.hotkeyFailed = true
                return
            }
            hotKeyRef = nil
        }
        guard model.hotkey else { model.hotkeyFailed = false; return }
        if hotKeyHandler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async {
                    guard let app = AppDelegate.shared, app.model.hotkey else { return }
                    app.togglePanel()
                }
                return noErr
            }, 1, &spec, nil, &hotKeyHandler)
            guard status == noErr else { model.hotkeyFailed = true; return }
        }
        let id = EventHotKeyID(signature: OSType(0x5355_4953), id: 1)  // 'SUIS'
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), id,
                                        GetApplicationEventTarget(), 0, &hotKeyRef)
        model.hotkeyFailed = status != noErr || hotKeyRef == nil
    }

    // MARK: export / import

    // Open/save panels may be hosted by a system service at the modal level,
    // below our pop-up. Order out directly so this isn't treated as leaving the app.
    func withBackupDialog(_ action: () -> Void) {
        guard !keepOpen, panel.isVisible, !hiding else { return }
        keepOpen = true
        panel.orderOut(nil)
        defer {
            panel.makeKeyAndOrderFront(nil)
            keepOpen = false
        }
        NSApp.activate()
        action()
    }

    enum Backup: String {
        case anniversaries = "纪念日", notes = "记录"

        var instructions: String {
            switch self {
            case .anniversaries:
                return "请选择岁时「纪念日」→「导出」生成的 .json 备份。\n本机纪念日会保留，相同版本会跳过。提醒设置不会导入。"
            case .notes:
                return "请选择岁时「设置」→「导出记录」生成的 .json 备份。\n若同一天本机已有不同记录，导入前可选择保留较新修改或用备份覆盖。"
            }
        }
    }

    func backup(_ kind: Backup, export: Bool) {
        withBackupDialog {
            let picker: NSSavePanel = export ? NSSavePanel() : NSOpenPanel()
            picker.allowedContentTypes = [.json]
            picker.prompt = export ? "导出" : "导入"
            picker.title = (export ? "导出" : "导入") + kind.rawValue
            if export {
                picker.nameFieldStringValue = "岁时\(kind.rawValue)-\(YMD.today.key).json"
            } else {
                picker.message = kind.instructions
            }
            guard picker.runModal() == .OK, let url = picker.url else { return }
            let alert = NSAlert()
            do {
                if export {
                    switch kind {
                    case .anniversaries:
                        try model.protectExport(url)
                        try model.anniversaries.export(to: url)
                    case .notes:
                        try model.exportNotes(to: url)
                    }
                    return
                }
                let data = try Data(contentsOf: url)
                switch kind {
                case .anniversaries:
                    let count = try model.anniversaries.importData(data)
                    alert.messageText = count > 0 ? "已导入 \(count) 个纪念日" : "没有新的纪念日"
                    alert.informativeText = count > 0 ? "提醒设置仅保存在本机，不随备份导入。" : "相同版本会自动跳过。本机纪念日未改动。"
                case .notes:
                    var mode: AppModel.ImportMode = .overwrite
                    switch model.inspectImport(data) {
                    case .failure(.invalid):
                        alert.messageText = "无法识别这份记录备份"
                        alert.informativeText = "请在岁时的「设置」中点「导出记录」，再选择生成的 .json 文件。\n纪念日备份请在「纪念日」中导入。"
                        alert.runModal()
                        return
                    case .failure(.newer):
                        alert.messageText = "记录版本较新，请升级岁时后再导入"
                        alert.runModal()
                        return
                    case .failure(.write):
                        alert.messageText = "导入失败，未写入本机记录。请检查文件和权限后重试。"
                        alert.runModal()
                        return
                    case .success(let info) where info.conflicts > 0:
                        let prompt = NSAlert()
                        prompt.messageText = "有 \(info.conflicts) 天本机已有不同记录"
                        prompt.informativeText = "备份共含 \(info.total) 条记录。相同日期可按修改时间保留较新的一份，或用备份直接覆盖（其余日期不受影响）。"
                        prompt.addButton(withTitle: "按修改时间保留较新记录")
                        prompt.addButton(withTitle: "用备份覆盖同日记录")
                        prompt.addButton(withTitle: "取消")
                        let choice = prompt.runModal()
                        if choice == .alertFirstButtonReturn { mode = .keepNewer }
                        else if choice == .alertSecondButtonReturn { mode = .overwrite }
                        else { return }
                    case .success:
                        mode = .overwrite
                    }
                    let count = model.importData(data, mode: mode)
                    switch AppModel.ImportError(rawValue: count) {
                    case .invalid:
                        alert.messageText = "无法识别这份记录备份"
                        alert.informativeText = "请在岁时的「设置」中点「导出记录」，再选择生成的 .json 文件。\n纪念日备份请在「纪念日」中导入。"
                    case .newer: alert.messageText = "记录版本较新，请升级岁时后再导入"
                    case .write: alert.messageText = "导入失败，未写入本机记录。请检查文件和权限后重试。"
                    case nil:
                        if count > 0 {
                            alert.messageText = "已导入 \(count) 条记录"
                        } else {
                            alert.messageText = "没有需要更新的记录"
                            alert.informativeText = "本机已有相同或更新的记录，未做改动。"
                        }
                    }
                }
            } catch AnniversaryError.invalid {
                alert.messageText = "无法识别这份纪念日备份"
                alert.informativeText = "请在岁时的「纪念日」中点「导出」，再选择生成的 .json 文件。\n普通记录备份请在「设置」中导入。"
            } catch {
                alert.messageText = kind.rawValue + (export ? "导出失败" : "导入失败")
                alert.informativeText = export && (error as? CocoaError)?.code == .fileWriteFileExists
                    ? "请选择其他位置，避免覆盖正在使用的数据文件。" : error.localizedDescription
            }
            alert.runModal()
        }
    }
}

let app = NSApplication.shared
#if REMINDER_TESTS
MainActor.assumeIsolated { ReminderTests.run() }
#else
if CommandLine.arguments.contains("--snapshot") { Snapshot.run(CommandLine.arguments) }
if CommandLine.arguments.contains("--selftest-sync") { SyncSelfTest.run() }
let delegate = AppDelegate()
if AppDelegate.canManageLoginItem(bundleID: Bundle.main.bundleIdentifier, bundleURL: Bundle.main.bundleURL) {
    delegate.model.connectLoginItem(SMAppService.mainApp)
}
app.delegate = delegate
if delegate.model.showInDock {
    delegate.model.setDockVisible(true)
} else {
    app.setActivationPolicy(.accessory)
}
app.run()
#endif
