import AppKit
import SwiftUI
import Carbon.HIToolbox
import Combine
import UniformTypeIdentifiers
import UserNotifications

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
    var hotKeyRef: EventHotKeyRef?
    var keepOpen = false          // true while a save/open dialog is up
    var bag = Set<AnyCancellable>()
    private var presented = false
    private var closingClick = false
    var hiding = false            // fading out; ordered out when the fade completes
    var hideGen = 0               // which fade a completion handler belongs to
    var outsideMonitor: Any?

    private var launchReminder: (day: YMD, anniversary: Bool)?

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

    func applicationDidBecomeActive(_ n: Notification) { model.reminders.checkPermission() }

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
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let b = self?.statusItem.button, let w = b.window else { return }
            NSLog("Suishi status item frame=\(NSStringFromRect(w.frame)) visible=\(self?.statusItem.isVisible ?? false)")
        }

        panel = SuishiPanel(calendarFrame: NSRect(x: 0, y: 0, width: model.panelW, height: model.panelH))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        let host = NSHostingView(rootView: RootView(model: model))
        host.sizingOptions = []    // window and content size are both controlled by the saved panel size
        host.frame = NSRect(x: 0, y: 0, width: model.panelW, height: model.panelH)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        installKeyMonitor()
        registerHotkey()
        Updates.shared.isPanelVisible = { [weak self] in
            guard let self else { return true }
            return self.panel.isVisible || self.model.needsSave || self.model.anniversaryDraft != nil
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
        model.$selected.removeDuplicates().dropFirst().sink { [weak self] _ in
            guard let self else { return }
            self.focusTickSeen = self.model.focusTick
            self.blurSoon()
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

        // A menu-bar app has no window, so on first run open the panel under the icon; otherwise people
        // launch it, see nothing happen and assume it is broken. (Delay: the status item needs a window first.)
        if model.welcome {
            DispatchQueue.main.async { [weak self] in self?.showWelcome() }
        }
    }

    private func showWelcome(retries: Int = 12) {
        guard model.welcome, !presented else { return }
        if retries > 0, statusItem.button?.window?.screen == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.showWelcome(retries: retries - 1)
            }
            return
        }
        showPanel()
    }

    /// Opening the app again from Finder, Launchpad or Spotlight while it is running shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let draft = model.anniversaryDraft, draft.dirty {
            draft.confirmation = .discard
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
        defer { keepOpen = false }
        let alert = NSAlert()
        alert.messageText = "有记录未保存"
        alert.informativeText = "退出会丢失未保存的修改。可以返回岁时重试，或先在设置中导出记录。"
        alert.addButton(withTitle: "返回岁时")
        alert.addButton(withTitle: "放弃修改并退出").hasDestructiveAction = true
        alert.window.level = .popUpMenu + 1
        if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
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
    @objc func openSettings() { if model.anniversaryDraft == nil { model.overlay = .settings }; showPanel() }

    // MARK: panel

    func togglePanel() {
        dlog("toggle visible=\(panel.isVisible)")
        model.dismissWelcome()          // they found the icon / shortcut: the first-run tip is done
        if panel.isVisible && !hiding { hidePanel() }
        else { showPanel() }
    }

    func showPanel(reminder: YMD? = nil, anniversary: Bool = false) {
        presented = true
        // Cancel an in-flight fade before showing the panel again.
        if hiding {
            hiding = false
            NSAnimationContext.runAnimationGroup { $0.duration = 0; panel.animator().alphaValue = 1 }
            panel.alphaValue = 1
            panel.ignoresMouseEvents = false
        }
        let restoringDraft = model.needsSave || model.pendingReminder != nil
        model.refreshDay()
        if let reminder {
            if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() { editor.unmarkText() }
            panel.makeFirstResponder(nil)
            model.dismissWelcome()
            model.openReminder(reminder, anniversary: anniversary)
        } else { model.retryNotes() }
        if !panel.isVisible { model.shownAt = Date() }
        if reminder == nil && !restoringDraft && !panel.isVisible && model.rangeEnd == nil && model.overlay == .none {
            // reopening jumps back to today, like the system clock calendar
            if model.selected != model.today || model.viewY != model.today.y || model.viewM != model.today.m { model.goToday() }
        }
        positionPanel()
        focusTickSeen = model.focusTick
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        blurSoon()
        dlog("show key=\(panel.isKeyWindow) active=\(NSApp.isActive)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in dlog("show+0.3 key=\(self?.panel.isKeyWindow ?? false) active=\(NSApp.isActive)") }
        if outsideMonitor == nil {
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, !self.keepOpen, !self.model.reminders.asking else { return }
                self.hidePanel()
            }
        }
    }

    /// Keep keyboard navigation alive: the note editor only gets focus on ⏎ or a click.
    func blurSoon() {
        for delay in [0.0, 0.05, 0.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.model.focusTick == self.focusTickSeen else { return }
                if self.panel.firstResponder is NSTextView, self.model.overlay == .none { self.panel.makeFirstResponder(nil) }
            }
        }
    }
    var focusTickSeen = 0

    func hidePanel() {
        guard panel.isVisible, !hiding else { return }
        dlog("hide \(Thread.callStackSymbols.prefix(4).joined(separator: " | "))")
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
            self.panel.alphaValue = 1
            self.panel.ignoresMouseEvents = false
            // a downloaded update waits for the panel to close; give a quick re-open a moment first
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Updates.shared.installIfIdle() }
        })
    }

    func positionPanel() {
        var anchor: NSRect
        if let b = statusItem.button, let w = b.window {
            anchor = w.convertToScreen(b.convert(b.bounds, to: nil))
        } else {
            let s = NSScreen.main!.visibleFrame
            anchor = NSRect(x: s.maxX - 200, y: s.maxY, width: 0, height: 0)
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.midX, y: anchor.midY)) } ?? NSScreen.main!
        let vf = screen.visibleFrame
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
    }

    func handleKey(_ e: NSEvent) -> Bool {
        // Do not log keystrokes or the text view while editing private notes.
        let editing = panel.firstResponder is NSTextView
        // composing with an input method (pinyin…): every key, Esc included, belongs to the IME
        if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) {
            // No main menu in a menu-bar app, so the standard edit shortcuts are routed by hand.
            if editing, let ch = e.charactersIgnoringModifiers?.lowercased() {
                let edit: [String: Selector] = [
                    "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
                    "a": #selector(NSText.selectAll(_:)), "z": flags.contains(.shift) ? Selector(("redo:")) : Selector(("undo:")),
                ]
                if let sel = edit[ch] { return NSApp.sendAction(sel, to: nil, from: self) }
            }
            if e.charactersIgnoringModifiers == "w" { hidePanel(); return true }
            if e.charactersIgnoringModifiers == "," { if model.anniversaryDraft == nil { model.overlay = .settings }; return true }
            if e.charactersIgnoringModifiers == "q" { NSApp.terminate(nil); return true }
            return false
        }
        if Int(e.keyCode) == kVK_Escape {
            if editing { panel.makeFirstResponder(nil); return true }
            if model.overlay != .none { model.closeOverlay(); return true }
            if model.rangeEnd != nil { model.finishRange(); return true }
            hidePanel(); return true
        }
        if editing || model.overlay != .none { return false }
        switch Int(e.keyCode) {
        case kVK_LeftArrow:
            if flags.contains(.shift) { model.go(years: -1) } else if flags.contains(.option) { model.move(days: -1) } else { model.go(months: -1) }
        case kVK_RightArrow:
            if flags.contains(.shift) { model.go(years: 1) } else if flags.contains(.option) { model.move(days: 1) } else { model.go(months: 1) }
        case kVK_UpArrow: model.move(days: -7)
        case kVK_DownArrow: model.move(days: 7)
        case kVK_Return, kVK_ANSI_KeypadEnter: model.focusTick += 1
        default:
            if e.charactersIgnoringModifiers?.lowercased() == "t" { model.goToday() } else { return false }
        }
        return true
    }

    // MARK: hotkey ⌃⌥C

    func registerHotkey() {
        if let r = hotKeyRef { UnregisterEventHotKey(r); hotKeyRef = nil }
        guard model.hotkey else { return }
        struct Once { static var installed = false }
        if !Once.installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { AppDelegate.shared?.togglePanel() }
                return noErr
            }, 1, &spec, nil, nil)
            Once.installed = true
        }
        let id = EventHotKeyID(signature: OSType(0x5355_4953), id: 1)  // 'SUIS'
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: export / import

    func anniversaryBackup(export: Bool) {
        keepOpen = true
        defer { keepOpen = false; panel.makeKeyAndOrderFront(nil) }
        let panel: NSSavePanel = export ? NSSavePanel() : NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if export { panel.nameFieldStringValue = "岁时纪念日-\(YMD.today.key).json" }
        panel.level = .popUpMenu + 1
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        do {
            if export {
                try model.protectExport(url)
                try model.anniversaries.export(to: url)
                return
            }
            let count = try model.anniversaries.importData(Data(contentsOf: url))
            alert.messageText = count > 0 ? "已导入 \(count) 个纪念日" : "没有新的纪念日"
            alert.informativeText = "提醒偏好仅保存在本机，不随文件导入。"
        } catch {
            alert.messageText = export ? "纪念日导出失败" : "纪念日导入失败"
            alert.informativeText = error.localizedDescription
        }
        alert.window.level = .popUpMenu + 1
        alert.runModal()
    }

    func exportNotes() {
        keepOpen = true; defer { keepOpen = false; panel.makeKeyAndOrderFront(nil) }
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        p.nameFieldStringValue = "岁时记录-\(YMD.today.key).json"
        p.level = .popUpMenu + 1
        NSApp.activate()
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try model.exportNotes(to: url)
        } catch {
            let a = NSAlert()
            a.messageText = "导出失败"
            a.informativeText = (error as? CocoaError)?.code == .fileWriteFileExists
                ? "请选择其他位置，避免覆盖正在使用的记录文件。" : error.localizedDescription
            a.window.level = .popUpMenu + 1
            a.runModal()
        }
    }

    func importNotes() {
        keepOpen = true; defer { keepOpen = false; panel.makeKeyAndOrderFront(nil) }
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.level = .popUpMenu + 1
        NSApp.activate()
        guard p.runModal() == .OK, let url = p.url else { return }
        let a = NSAlert()
        do {
            let n = model.importData(try Data(contentsOf: url))
            switch AppModel.ImportError(rawValue: n) {
            case .invalid: a.messageText = "文件格式不对"
            case .newer: a.messageText = "记录版本较新，请升级岁时后再导入"
            case .write: a.messageText = "导入失败，未写入本机记录。请检查文件和权限后重试。"
            case nil: a.messageText = "已导入 \(n) 条记录"
            }
        } catch {
            a.messageText = "无法读取导入文件"
            a.informativeText = error.localizedDescription
        }
        a.window.level = .popUpMenu + 1
        a.runModal()
    }
}

let app = NSApplication.shared
#if REMINDER_TESTS
MainActor.assumeIsolated { ReminderTests.run() }
#else
if CommandLine.arguments.contains("--snapshot") { Snapshot.run(CommandLine.arguments) }
if CommandLine.arguments.contains("--selftest-sync") { SyncSelfTest.run() }
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
#endif
