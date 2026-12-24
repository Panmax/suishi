import AppKit
import Carbon.HIToolbox
import SwiftUI
import UserNotifications
import ServiceManagement

@MainActor final class TestCenter: ReminderCenter {
    var status = UNAuthorizationStatus.notDetermined
    var grant = true, failAuthorization = false
    var authCount = 0, writes = 0
    var queue = [String: UNNotificationRequest]()
    var history = [UNNotificationRequest]()
    var fail = false, refuseRemoval = false
    var duringAdd: (() -> Void)?

    func permission() async -> UNAuthorizationStatus { status }
    func authorize() async throws -> Bool {
        authCount += 1
        if failAuthorization { throw CocoaError(.fileReadNoPermission) }
        status = grant ? .authorized : .denied
        return grant
    }
    func pending() async -> [UNNotificationRequest] { Array(queue.values) }
    func delivered() async -> [UNNotificationRequest] { history }
    func add(_ request: UNNotificationRequest) async throws {
        writes += 1
        if fail { throw CocoaError(.fileWriteUnknown) }
        let action = duringAdd
        duringAdd = nil
        action?()
        await Task.yield()
        queue[request.identifier] = request
    }
    func cancel(_ ids: [String]) { if !refuseRemoval { for id in ids { queue[id] = nil } } }
    func clear(_ ids: [String]) { if !refuseRemoval { history.removeAll { ids.contains($0.identifier) } } }
}

@MainActor enum ReminderTests {
    private static func checkLoginItem(_ model: AppModel, check: (Bool, String) -> Void) {
        final class Stub: LoginItemService {
            var current = SMAppService.Status.notRegistered
            var reads = 0, writes = [Bool](), reject = false
            var status: SMAppService.Status { reads += 1; return current }
            func register() throws {
                writes.append(true)
                if reject { throw CocoaError(.fileWriteNoPermission) }
                current = .enabled
            }
            func unregister() throws { writes.append(false); current = .notRegistered }
        }

        func allowed(_ path: String, _ bundleID: String? = "app.suishi.calendar") -> Bool {
            AppDelegate.canManageLoginItem(bundleID: bundleID, bundleURL: URL(fileURLWithPath: path))
        }
        let user = FileManager.default.homeDirectoryForCurrentUser.path
        check(allowed("/Applications/岁时.app") && allowed(user + "/Applications/岁时.app") &&
              allowed("/Applications/工具/岁时.app"), "系统和个人应用程序目录支持登录项")
        check(!allowed("/Applications/岁时.app", Bundle.main.bundleIdentifier) &&
              !allowed("/Applications/岁时.app", "local.tests.suishi.tools") &&
              !allowed("/Applications/岁时.app", nil) && Bundle.main.bundleIdentifier == "local.tests.suishi.offline",
              "测试宿主和无标识副本不能访问正式登录项")
        check(!allowed("/Applications-old/岁时.app") && !allowed("/Volumes/岁时/岁时.app") &&
              !allowed(user + "/Code/suishi/build/岁时.app") && !allowed("/tmp/岁时.app"),
              "构建、临时目录、镜像和相似目录名不能接管登录项")

        model.refreshLoginItem()
        model.toggleLaunchAtLogin(true)
        check(model.loginStatus == nil && !model.canToggleLogin && !model.launchAtLogin, "截图与自测模型默认隔离，打开设置也不会接入登录项")
        let item = Stub()
        model.connectLoginItem(item)
        check(item.reads == 1 && item.writes.isEmpty && !model.launchAtLogin, "启动只读取状态，不替用户开启自启")
        model.toggleLaunchAtLogin(true)
        check(model.launchAtLogin && item.writes == [true], "用户开启后按系统状态显示")
        model.toggleLaunchAtLogin(false)
        check(!model.launchAtLogin && item.writes == [true, false], "用户关闭后保持关闭")
        item.current = .enabled
        model.refreshLoginItem()
        check(model.launchAtLogin && item.writes == [true, false], "系统设置改动后刷新，不重新注册")
        item.current = .requiresApproval
        model.refreshLoginItem()
        model.toggleLaunchAtLogin(true)
        check(!model.canToggleLogin && !model.launchAtLogin && item.writes == [true, false],
              "等待系统批准时不尝试重新注册")
        item.current = .notRegistered
        item.reject = true
        model.refreshLoginItem()
        model.toggleLaunchAtLogin(true)
        check(model.canToggleLogin && !model.launchAtLogin && model.loginFailed && item.writes == [true, false, true],
              "注册失败时以系统实际状态为准并显示错误提示，可重试")
        item.reject = false
        model.toggleLaunchAtLogin(true)
        check(model.launchAtLogin && !model.loginFailed, "重试成功后清除登录项错误提示")
    }

    // Uses the isolated model defaults set by device(). Never register a real menu item or global monitor.
    private static func checkStatusClicks(_ panel: SuishiPanel, check: (Bool, String) -> Void) {
        let delegate = AppDelegate()
        delegate.panel = panel
        panel.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        let external = NSRect(x: -644, y: 1605, width: 69, height: 33)
        let main = NSRect(x: 904, y: 949, width: 33, height: 33)
        func press(_ point: NSPoint, _ type: NSEvent.EventType = .leftMouseDown) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
                               context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        func expectHidden(_ label: String) {
            let deadline = Date().addingTimeInterval(1)
            while panel.isVisible && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            check(!panel.isVisible && !delegate.hiding, label)
        }

        panel.orderFrontRegardless()
        delegate.handleOutsideMouseDown(press(NSPoint(x: 920, y: 966)), statusFrame: main)
        check(panel.isVisible && !delegate.hiding, "仅图标模式下，全局按下不抢先收起")
        delegate.handleOutsideMouseDown(press(NSPoint(x: -609, y: 1621)), statusFrame: external)
        check(panel.isVisible && !delegate.hiding, "外接屏图标加农历的点击留给按钮处理")
        // AppKit forwards the same click to the button. It should close exactly once.
        if panel.isVisible && !delegate.hiding { delegate.togglePanel() }
        expectHidden("图标第二次点击后面板保持收起")
        panel.orderFrontRegardless()
        delegate.handleOutsideMouseDown(press(NSPoint(x: 940, y: 966)), statusFrame: main)
        expectHidden("点击相邻菜单项仍收起面板")
        panel.orderFrontRegardless()
        delegate.handleOutsideMouseDown(press(NSPoint(x: 920, y: 966), .rightMouseDown), statusFrame: main)
        expectHidden("右键点击图标仍在显示菜单前收起")

        panel.level = .popUpMenu
        panel.delegate = delegate
        panel.makeKeyAndOrderFront(nil)
        let frame = panel.frame
        delegate.model.overlay = .anniversaries
        delegate.withBackupDialog {
            check(delegate.keepOpen && !panel.isVisible && !delegate.hiding, "系统选框出现前，置顶面板已让开且未触发隐藏动画")
            delegate.togglePanel()
            check(!panel.isVisible, "快捷键重开不能把岁时置于文件选择器上方")
            delegate.openSettings()
            check(!panel.isVisible && delegate.model.overlay == .anniversaries, "选文件期间不会切走纪念日页")
            var nested = false
            delegate.withBackupDialog { nested = true }
            check(!nested, "已有文件选择器时不重复弹出")
        }
        check(!delegate.keepOpen && panel.isVisible && panel.frame == frame && delegate.model.overlay == .anniversaries,
              "取消选文件后恢复纪念日页及原窗口位置")
        panel.delegate = nil
        panel.orderOut(nil)
    }

    static func run() -> Never {
        NSApp.setActivationPolicy(.prohibited)
        HolidaySync.enabled = false
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        AppModel.cloudRootOverride = root.appendingPathComponent("cloud")
        try! FileManager.default.createDirectory(at: AppModel.cloudRootOverride!, withIntermediateDirectories: true)
        var failures = 0
        func check(_ ok: Bool, _ message: String) {
            print(ok ? "PASS" : "FAIL", message)
            if !ok { failures += 1 }
        }
        func wait(_ r: Reminders) {
            let limit = Date().addingTimeInterval(4)
            while (r.busy || r.asking) && limit > Date() { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            precondition(!r.busy && !r.asking, "notification operation timed out")
        }
        let today = YMD.today, tomorrow = today.adding(days: 1), later = today.adding(days: 2)
        let id = Reminder.prefix + tomorrow.key, other = Reminder.prefix + later.key
        var clock = Reminder.fire(today, minutes: 12 * 60)!
        func device(_ name: String, _ center: TestCenter) -> AppModel {
            AppModel.defaults = UserDefaults(suiteName: root.appendingPathComponent(name + "-prefs").path)!
            AppModel.dataDirOverride = root.appendingPathComponent(name)
            let m = AppModel()
            m.dismissWelcome()
            m.reminders.now = { clock }
            m.reminders.connect(center)
            wait(m.reminders)
            return m
        }
        check(Reminder.day(id) == tomorrow && Reminder.day("fake." + tomorrow.key) == nil &&
              Reminder.day(Reminder.prefix + "2027-02-29") == nil && Reminder.day(Reminder.prefix + "2027-2-2") == nil,
              "只响应合法且属于岁时备忘的日期")
        let emoji = String(repeating: "日", count: 25) + "👩🏽‍🚀"
        check(Reminder.preview(" \n\t " + emoji + "不要\n二") == emoji + "…", "完整表情与首行截断")
        check(Reminder.preview("\r\n  北门  \n  ") == "北门" && Reminder.preview("北门\n南门") == "北门…", "空行与多行")
        let panel = SuishiPanel(calendarFrame: NSRect(x: 0, y: 0, width: 360, height: 720))
        check(panel.animationBehavior == .none && panel.styleMask.contains(.nonactivatingPanel),
              "日历仅保留自定义淡出，重开不叠加系统窗口动画")
        let nav = device("nav", TestCenter())
        checkLoginItem(AppModel(), check: check)
        checkStatusClicks(panel, check: check)
        var updates = 0
        let observer = nav.objectWillChange.sink { updates += 1 }
        nav.goToday()
        check(nav.isAtToday && updates == 0, "已在今天时不重复刷新")
        let strideMonths = today.m == 12 ? -1 : 1
        updates = 0
        nav.go(months: strideMonths)
        nav.goToday()
        check(nav.isAtToday && updates == 2, "同年翻月往返只发布两次月份变化")
        observer.cancel()
        nav.select(tomorrow); nav.select(later, shift: true); nav.goToday()
        check(nav.rangeEnd == nil && nav.isAtToday, "回到今天仍结束跨日选择")
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
        check(!AppDelegate.isMenuAnchor(NSRect(x: 0, y: 0, width: 33, height: 24), on: screen, thickness: 24)
              && !AppDelegate.isMenuAnchor(.zero, on: screen, thickness: 24), "忽略被挤出菜单栏后的无效位置")
        check(AppDelegate.isMenuAnchor(NSRect(x: 978, y: 952, width: 33, height: 24), on: screen, thickness: 24),
              "可见图标仍作为面板锚点")
        let clockStart = ContinuousClock.now
        func reopen(_ m: AppModel, _ delay: Duration, settings: Bool = false, reminder: YMD? = nil) {
            m.panelDidHide(at: clockStart)
            m.preparePanel(at: clockStart.advanced(by: delay), settings: settings, reminder: reminder)
        }
        check(nav.menuStyle == .icon && !nav.showInDock && nav.hotkey, "首次安装仅图标，开启快捷键，程序坞默认关闭")
        check(AppModel().menuStyle == .icon, "新装第二次打开仍为仅图标")
        AppModel.defaults.removeObject(forKey: "menuStyle")
        check(AppModel().menuStyle == .iconLunar, "升级保留未显式写入的图标加农历")
        AppModel.defaults.set("full", forKey: "menuStyle")
        AppModel.defaults.set(true, forKey: "showInDock")
        let customized = AppModel()
        check(customized.menuStyle == .full && customized.showInDock, "已设菜单栏样式和程序坞偏好重启不变")
        let event = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: kAEOpenApplication,
                                          targetDescriptor: nil, returnID: -1, transactionID: 0)
        check(AppDelegate.isManualLaunch(event), "Finder 冷启动显示日历")
        event.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        check(!AppDelegate.isManualLaunch(event), "登录启动保持安静")
        for page: Overlay in [.settings, .notes, .anniversaries, .picker, .anniversaryEditor] {
            nav.select(tomorrow)
            if page == .anniversaryEditor { nav.editAnniversary() } else { nav.overlay = page }
            reopen(nav, .milliseconds(29999))
            check(nav.overlay == page && nav.selected == tomorrow, "\(page) 短暂收起 29.999 秒保留现场")
            reopen(nav, .seconds(30))
            check(nav.isAtToday && nav.overlay == .none && nav.anniversaryDraft == nil, "\(page) 满 30 秒回首页")
        }
        nav.select(tomorrow); nav.select(later, shift: true)
        reopen(nav, .seconds(2))
        check(nav.rangeEnd == later && nav.selected == tomorrow, "短暂收起保留区间")
        reopen(nav, .seconds(31))
        check(nav.isAtToday, "长时间收起结束区间")
        nav.go(months: strideMonths)
        reopen(nav, .seconds(2))
        check(!nav.isAtToday, "短暂离开保留正在查看的月份")
        reopen(nav, .seconds(31))
        check(nav.isAtToday, "翻月后长期离开回今天")
        nav.overlay = .notes
        reopen(nav, .seconds(31), settings: true)
        check(nav.overlay == .settings, "主动打开设置不被超时覆盖")
        nav.preparePanel(at: clockStart.advanced(by: .seconds(90)))
        check(nav.overlay == .settings, "面板未收起就不计时")
        reopen(nav, .seconds(31), reminder: later)
        check(nav.selected == later && nav.openedReminder == later && nav.overlay == .none, "通知优先于超时")
        nav.editAnniversary()
        let draft = nav.anniversaryDraft!
        draft.adjustment = .date
        reopen(nav, .seconds(31))
        check(nav.anniversaryDraft === draft && draft.adjustment == .date, "保留尚未确认的日期输入")
        nav.closeOverlay()
        check(nav.anniversaryDraft === draft && draft.adjustment == nil, "取消日期调整返回编辑页")
        draft.error = "无法写入"
        reopen(nav, .seconds(31))
        check(nav.anniversaryDraft === draft && draft.error != nil, "保留纪念日保存错误")
        draft.error = nil
        draft.rule.name = "未保存的生日"
        reopen(nav, .seconds(3600))
        check(nav.anniversaryDraft === draft && draft.rule.name == "未保存的生日", "一小时后不丢草稿")
        reopen(nav, .seconds(31), reminder: tomorrow)
        check(nav.pendingReminder == tomorrow && nav.anniversaryDraft === draft, "编辑中暂存通知跳转")
        nav.finishEditing()
        check(nav.selected == tomorrow && nav.pendingReminder == nil, "结束编辑后再打开通知")
        nav.editAnniversary()
        reopen(nav, .seconds(3), reminder: later)
        check(nav.selected == later && nav.anniversaryDraft == nil, "未改动的编辑页不挡通知")
        let y = Anniversary(start: YMD(2024,2,29), name: "闰日")
        check(y.frequency == "每年" && y.conversion == "农历 正月二十", "日期行公历转农历")
        let lunar = Anniversary(start: YMD(2025,-6,8), lunar: true, unit: .month, interval: 2)
        check(lunar.frequency == "每2个月" && lunar.conversion == "公历 2025年8月1日", "日期行农历闰月转公历")

        ChecklistTests.run(check: check)
        ChecklistTests.compactPanel(device("compact-panel", TestCenter()), check: check)
        AppModel.dataDirOverride = root.appendingPathComponent("keyboard")
        KeyboardTests.run(check: check)
        KeyboardTests.contrast(check: check)
        let taskCenter = TestCenter(), taskDevice = device("checklist", taskCenter)
        let taskAlerts = taskDevice.reminders
        taskAlerts.enable(); wait(taskAlerts)
        func taskText(_ text: String) {
            taskDevice.setNote(tomorrow, text: text)
            taskDevice.writeNotes()
            wait(taskAlerts)
        }
        taskText("- [x] 已处理\n- [ ] 还书")
        check(taskCenter.queue[id]?.content.body == Reminder.privateBody, "待办默认隐藏正文")
        taskAlerts.changePreview(true); wait(taskAlerts)
        check(taskCenter.queue[id]?.content.body == "还书", "首行预览跳过已完成事项和勾选符号")
        taskText("- [x] 已处理\n- [x] 还书\n- [ ] ")
        check(taskCenter.queue[id] == nil && !taskAlerts.mayPresent(id, body: "还书"), "仅剩已完成或空待办时撤销并拦截过期通知")
        taskText("- [X] 还书\n  西门碰面  ")
        check(taskCenter.queue[id]?.content.body == "西门碰面", "完成全部待办仍保留普通文字提醒")
        taskAlerts.changePreview(false); wait(taskAlerts)
        taskText("- [x] 还书")
        check(taskCenter.queue[id] == nil, "隐私模式也撤销最后一条待办的提醒")
        taskText("- [ ] 还书")
        check(taskCenter.queue[id]?.content.body == Reminder.privateBody, "恢复未来待办重新安排提醒")
        let authCenter = TestCenter(), authModel = device("auth", authCenter)
        let auth = authModel.reminders
        authCenter.failAuthorization = true
        auth.enable(); wait(auth)
        check(!auth.enabled && !auth.asking && auth.issue != nil && auth.issue?.contains("重试") == false,
              "系统授权失败时保持关闭，重试按钮不会重复提示")
        authCenter.failAuthorization = false
        auth.retry(); wait(auth)
        check(auth.active && auth.issue == nil && authCenter.authCount == 2, "授权异常后用户主动重试可恢复")
        let prompt = TestCenter(), calendarAuth = device("calendarAuth", prompt).reminders
        prompt.failAuthorization = true
        calendarAuth.anniversariesChanged([(Anniversary(start: tomorrow, name: "纪念日"), 0)], requestPermission: true)
        wait(calendarAuth)
        check(prompt.queue.isEmpty && calendarAuth.issue != nil && !calendarAuth.enabled, "申请纪念日通知异常可见")
        prompt.failAuthorization = false
        calendarAuth.retry(); wait(calendarAuth)
        check(prompt.authCount == 2 && prompt.queue.count == 3 && calendarAuth.issue == nil &&
              !calendarAuth.enabled, "首次申请纪念日通知异常只需重试一次")
        let center = TestCenter(), m = device("A", center), r = m.reminders
        m.setNote(today, text: "今天随手记")
        m.setNote(today.adding(days: -1), text: "历史")
        m.setNote(later, text: "  \n", color: 2)
        check(m.writeNotes() && r.hint == nil, "当天、过去、纯标记不引导")
        let text = "09:40 北门，别去南门。\n带上雨伞"
        m.setNote(tomorrow, text: text)
        check(r.hint == nil && !r.enabled && center.authCount == 0, "未保存不安排，首次不申请权限")
        check(m.writeNotes() && r.hint == tomorrow.key && center.authCount == 0, "仅主动保存未来文字后引导")
        r.sawHint(); r.dismissHint()
        var original = try! Data(contentsOf: m.localURL)
        r.enable(); wait(r)
        check(r.active && r.time == "09:00" && center.authCount == 1, "主动开启，默认上午九点")
        check(center.queue.count == 1 && r.next == tomorrow.key, "纳入已有未来文字，排除今天与纯标记")
        let first = center.queue[id]!
        let archived = try! NSKeyedArchiver.archivedData(withRootObject: first, requiringSecureCoding: true)
        let decoded = try! NSKeyedUnarchiver.unarchivedObject(ofClass: UNNotificationRequest.self, from: archived)!
        check(Reminder.matches(decoded, first), "系统通知请求归档及回读后仍可核对")
        let trigger = first.trigger as! UNCalendarNotificationTrigger
        check(trigger.dateComponents.hour == 9 && !trigger.repeats && trigger.nextTriggerDate() != nil,
              "真实系统日历触发器，按公历日期单次触发")
        check(first.content.title.contains("\(tomorrow.d) 日") && first.content.body == Reminder.privateBody &&
              first.content.userInfo.isEmpty && first.content.sound == nil, "默认隐藏正文且无附加数据、无声")
        r.refresh(); wait(r)
        check(center.writes == 1, "重开或重新核对不重复提交")
        r.changePreview(true); wait(r)
        check(center.queue[id]?.content.body == "09:40 北门，别去南门。…", "主动预览保留时间和否定词")
        let oldPreview = center.queue[id]!
        check(r.mayPresent(id, body: oldPreview.content.body), "允许当前首行在前台展示")
        // An already delivered preview (today) and a pending preview (tomorrow).
        center.history = [Reminder.request(day: today, date: Reminder.fire(today, minutes: 540)!,
                                            previewText: "今天随手记")]
        r.changePreview(false)
        check(!r.mayPresent(id, body: oldPreview.content.body), "撤下首行后拒绝迟到的前台预览")
        wait(r)
        check(center.history.isEmpty && center.queue[id]?.content.body == Reminder.privateBody, "关预览移除已展示正文并替换待发内容")
        check(try! Data(contentsOf: m.localURL) == original, "预览与授权不会重写记录")
        m.setNote(tomorrow, text: "另一段")
        check(m.writeNotes() && !r.busy && center.queue[id]?.content.body == Reminder.privateBody,
              "隐藏正文时仅改文字无需再访问通知中心")
        m.setNote(tomorrow, text: text)
        m.writeNotes()
        original = try! Data(contentsOf: m.localURL)
        r.changeTime(8 * 60 + 15); wait(r)
        check((center.queue[id]?.trigger as? UNCalendarNotificationTrigger)?.dateComponents.minute == 15, "修改时间即时替换")
        r.toggleMute(tomorrow.key); wait(r)
        check(center.queue.isEmpty && r.muted.contains(tomorrow.key), "单日关闭")
        check(!r.mayPresent(id, body: first.content.body), "静音后不再显示迟到的横幅")
        check(try! Data(contentsOf: m.localURL) == original, "开关时间预览静音均不重写记录")
        m.setNote(tomorrow, text: ""); m.writeNotes(); wait(r)
        m.setNote(tomorrow, text: "再写"); m.writeNotes(); wait(r)
        check(center.queue.isEmpty, "同日删除再写保持静音")
        r.disable(); wait(r); r.enable(); wait(r)
        check(center.queue.isEmpty && r.time == "08:15", "重开全局保留单日静音与时间")
        let restarted = device("A", center)
        check(restarted.reminders.muted.contains(tomorrow.key) && restarted.reminders.time == "08:15", "持久化的本机偏好")
        let bCenter = TestCenter(), b = device("B", bCenter)
        check(!b.reminders.enabled && b.reminders.time == "09:00", "另一台设备独立设置")
        bCenter.grant = false
        b.reminders.enable(); wait(b.reminders)
        check(!b.reminders.active && b.reminders.blocked && bCenter.queue.isEmpty, "拒绝通知不误报已开")
        b.reminders.refresh(); wait(b.reminders)
        check(bCenter.authCount == 1, "拒绝后不反复弹授权")
        bCenter.status = .authorized
        b.reminders.refresh(); wait(b.reminders)
        check(b.reminders.active && b.reminders.next == nil, "从系统设置恢复")
        check(b.importData(original) > 0, "导入成功")
        wait(b.reminders)
        check(bCenter.queue[id] != nil && center.queue[id] == nil && b.reminders.hint == nil, "导入后独立安排，不导入静音")
        bCenter.status = .denied
        b.reminders.refresh(); wait(b.reminders)
        check(!b.reminders.active && bCenter.queue.isEmpty, "权限撤销后取消队列")

        r.toggleMute(tomorrow.key); wait(r)
        r.changePreview(true); wait(r)
        let writes = center.writes
        m.setNote(tomorrow, color: 2)
        check(!m.hasPendingText(tomorrow.key) && m.writeNotes() && !r.busy &&
              center.writes == writes && r.confirmed.contains(tomorrow.key), "仅换色不更改已有提醒或卡在保存中")
        m.setNote(tomorrow, text: "修改")
        check(center.queue[id]?.content.body == "再写", "未保存的草稿不进入通知")
        m.writeNotes(); wait(r)
        check(center.queue.count == 1 && center.queue[id]?.content.body == "修改", "同日更新保持一个请求")
        m.setNote(tomorrow, text: "", color: 1); m.writeNotes(); wait(r)
        check(center.queue.isEmpty, "清空保留颜色仍取消提醒")
        center.fail = true
        m.setNote(tomorrow, text: "可以重试"); m.writeNotes(); wait(r)
        check(r.failed.contains(tomorrow.key) && r.issue?.contains("\(tomorrow.d)日") == true &&
              !m.needsSave && r.next == nil, "安排失败明确指向保存成功的那一天")
        center.fail = false
        r.retry(); wait(r)
        check(r.next == tomorrow.key && r.issue == nil, "独立重试提醒")
        center.refuseRemoval = true
        r.toggleMute(tomorrow.key); wait(r)
        check(r.issue?.contains("旧提醒") == true, "取消未生效不可谎报")
        center.refuseRemoval = false
        r.retry(); wait(r)
        check(center.queue.isEmpty && r.issue == nil, "重试取消")
        center.duringAdd = { r.toggleMute(tomorrow.key) }
        r.toggleMute(tomorrow.key); wait(r)
        check(center.queue[id] == nil && r.confirmed.isEmpty, "延迟添加完成不得复活已静音提醒")
        center.duringAdd = { r.changePreview(false) }
        r.toggleMute(tomorrow.key); wait(r)
        check(center.queue[id]?.content.body == Reminder.privateBody, "切回隐私时旧预览不会覆盖最新请求")
        let unrelated = UNNotificationRequest(identifier: "other", content: UNMutableNotificationContent(), trigger: nil)
        center.queue["other"] = unrelated
        r.disable(); wait(r)
        check(center.queue.count == 1 && center.queue["other"] != nil, "全局关闭不误删无关通知")
        r.enable(); wait(r)
        clock = Reminder.fire(tomorrow, minutes: 7 * 60)!
        r.refresh(); wait(r)
        check(center.queue[id] != nil, "跨午夜保留已排的今日提醒")
        r.changePreview(true); wait(r)
        m.setNote(tomorrow, text: "今早改西门"); m.writeNotes(); wait(r)
        check(center.queue[id]?.content.body == "今早改西门", "到点前改写更新首行")
        m.setNote(tomorrow, text: ""); m.writeNotes()
        m.setNote(tomorrow, text: "当天重新写"); m.writeNotes(); wait(r)
        check(center.queue[id] == nil, "今天删除并保存再写不重排")
        m.setNote(later, text: "另一天"); m.writeNotes(); wait(r)
        clock = Reminder.fire(later, minutes: 9 * 60)!
        center.queue[other] = nil
        r.changeTime(600); wait(r)
        check(center.queue[other] == nil, "到点后改晚不补发")
        clock = Reminder.fire(later, minutes: 6 * 60)!
        r.refresh(); wait(r)
        check(center.queue[other] == nil, "时钟回拨不重复提醒")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        let staleCenter = TestCenter(), stale = device("stale", staleCenter)
        let sr = stale.reminders
        sr.enable(); wait(sr); sr.changePreview(true); wait(sr)
        stale.setNote(tomorrow, text: "旧地址"); stale.writeNotes(); wait(sr)
        staleCenter.fail = true
        stale.setNote(tomorrow, text: "新地址"); stale.writeNotes(); wait(sr)
        check(staleCenter.queue[id] == nil && sr.failed.contains(tomorrow.key) && !stale.needsSave,
              "系统拒绝替换时不再投递过时的预览")
        staleCenter.fail = false
        sr.retry(); wait(sr)
        check(staleCenter.queue[id]?.content.body == "新地址" && sr.issue == nil, "重试只安排最新已保存的内容")
        let prior = staleCenter.queue[id]!
        staleCenter.history = [prior]
        staleCenter.queue = [:]
        clock = Reminder.fire(tomorrow, minutes: 10 * 60)!
        sr.refresh(); wait(sr)
        check(staleCenter.history.count == 1, "唤醒后保留未变的历史预览")
        stale.setNote(tomorrow, text: "新地址\n附注"); stale.writeNotes(); wait(sr)
        check(staleCenter.history.isEmpty && staleCenter.queue.isEmpty, "修改首行后清理已送达的旧预览且不补发")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        let cCenter = TestCenter(), c = device("C", cCenter)
        c.reminders.enable(); wait(c.reminders)
        for i in 1...85 { c.setNote(today.adding(days: i), text: "测试 \(i)") }
        c.writeNotes(); wait(c.reminders)
        check(cCenter.queue.count == 60 && c.reminders.waiting == 25 && c.reminders.next == tomorrow.key, "长队列最近日期优先")
        c.reminders.toggleMute(tomorrow.key); wait(c.reminders)
        check(c.reminders.waiting == 24 && cCenter.queue[Reminder.prefix + today.adding(days: 61).key] != nil, "空出名额后补入下一天")

        clock = Reminder.fire(today.adding(days: 3), minutes: 10 * 60)!
        c.reminders.refresh(); wait(c.reminders)
        check(cCenter.queue.count == 60 && cCenter.queue[other] == nil &&
              cCenter.queue[Reminder.prefix + today.adding(days: 63).key] != nil && c.reminders.waiting == 22,
              "跨多天唤醒仅补入未来日期，不重排过期请求")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        let badCenter = TestCenter(), d = device("D", badCenter)
        d.reminders.enable(); wait(d.reminders)
        d.select(today)
        d.setNote(today, text: "草稿")
        try! original.write(to: d.localURL)
        d.openReminder(tomorrow)
        check(d.needsSave && d.pendingReminder == tomorrow && d.selected == today && d.note(today)?.t == "草稿",
              "通知不能覆盖未保存草稿")
        check(badCenter.queue.isEmpty, "保存失败不安排提醒")
        d.select(later)
        check(d.pendingReminder == nil && d.needsSave, "手动切日不遗留过时的通知跳转")
        let clean = device("E", TestCenter())
        clean.select(later); clean.select(today, shift: true); clean.overlay = .settings
        clean.openReminder(tomorrow)
        check(clean.selected == tomorrow && clean.rangeEnd == nil && clean.overlay == .none &&
              clean.readTick == 1 && clean.focusTick == 0, "点击通知退出覆盖层和间隔模式，不抢编辑焦点")
        // Force an actual read failure with a corrupt library. An existing scheduled
        // request must survive until a successful recovery, or an explicit opt-out.
        let broken = root.appendingPathComponent("broken")
        try! FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        let brokenFile = broken.appendingPathComponent("notes.json")
        try! Data("{".utf8).write(to: brokenFile)
        let brokenStore = UserDefaults(suiteName: root.appendingPathComponent("broken-prefs").path)!
        brokenStore.set(true, forKey: "reminder.enabled")
        let brokenCenter = TestCenter()
        brokenCenter.status = .authorized
        brokenCenter.queue[id] = first
        let brokenModel = device("broken", brokenCenter)
        check(!brokenModel.notesAvailable && brokenCenter.queue[id] != nil, "读取失败不清空已经排好的提醒")
        brokenModel.openReminder(tomorrow)
        check(brokenModel.pendingReminder == tomorrow, "记录读失败暂缓跳转")
        try! original.write(to: brokenFile, options: .atomic)
        brokenModel.retryNotes(); wait(brokenModel.reminders)
        check(brokenModel.openedReminder == tomorrow && brokenModel.note(tomorrow)?.t == text,
              "读取恢复后定位原文")
        let invalid = root.appendingPathComponent("invalid")
        try! FileManager.default.createDirectory(at: invalid, withIntermediateDirectories: true)
        try! Data("{".utf8).write(to: invalid.appendingPathComponent("notes.json"))
        let invalidModel = device("invalid", brokenCenter)
        invalidModel.reminders.disable(); wait(invalidModel.reminders)
        check(brokenCenter.queue.isEmpty, "无法读取时仍允许关闭本机提醒")

        let syncCenter = TestCenter(), sync = device("sync", syncCenter)
        sync.reminders.enable(); wait(sync.reminders)
        sync.reminders.changePreview(true)
        sync.setICloud(true)
        let remote = Note(t: "来自另一台", c: 1, u: Date().timeIntervalSince1970 + 60)
        let incoming = AppModel.Exchange(notes: [tomorrow.key: remote], error: nil)
        check(sync.applyExchange(incoming, gen: 0), "同步合并写入本机")
        wait(sync.reminders)
        check(syncCenter.queue[id]?.content.body == remote.t && sync.reminders.hint == nil, "同步成功才更新通知且不引导")
        let deleted = Note(t: "", c: 0, u: Date().timeIntervalSince1970 + 120)
        _ = sync.applyExchange(AppModel.Exchange(notes: [tomorrow.key: deleted], error: nil), gen: 0)
        wait(sync.reminders)
        check(syncCenter.queue[id] == nil, "同步删除清理旧提醒")
        sync.setICloud(false)

        let recoverCenter = TestCenter(), recover = device("recover", recoverCenter)
        recover.reminders.enable(); wait(recover.reminders)
        recover.reminders.changePreview(true)
        recover.setNote(tomorrow, text: "已存内容"); recover.writeNotes(); wait(recover.reminders)
        let good = try! Data(contentsOf: recover.localURL)
        try! original.write(to: recover.localURL, options: .atomic)
        recover.select(tomorrow)
        recover.setNote(tomorrow, text: "新草稿")
        recover.openReminder(later)
        wait(recover.reminders)
        check(recoverCenter.queue[id]?.content.body == "已存内容" && recover.needsSave, "写入失败不替换已排的原文")
        reopen(recover, .seconds(31))
        check(recover.needsSave && recover.selected == tomorrow && recover.pendingReminder == later,
              "长期收起保留未写入备忘和通知目标")
        try! good.write(to: recover.localURL, options: .atomic)
        recover.retryNotes(); wait(recover.reminders)
        check(recoverCenter.queue[id]?.content.body == "新草稿" && recover.openedReminder == later &&
              !recover.needsSave, "重试成功后更新通知并继续跳转")
        let saved = try! Data(contentsOf: recover.localURL)
        try! original.write(to: recover.localURL, options: .atomic)
        check(recover.importData(original) == AppModel.ImportError.write.rawValue &&
              recoverCenter.queue[id]?.content.body == "新草稿", "导入写入失败保留已安排内容")
        try! saved.write(to: recover.localURL, options: .atomic)
        recover.setNote(tomorrow, text: "退出前输入")
        check(recover.flushOnQuit(), "退出写入最后的修改")
        wait(recover.reminders)
        check(recoverCenter.queue[id]?.content.body == "退出前输入", "退出前排入最后的修改")
        clock = Reminder.fire(tomorrow, minutes: 8 * 60)!
        let reopened = device("recover", recoverCenter)
        check(reopened.reminders.next == tomorrow.key, "到点前冷启动保留当天资格")
        clock = Reminder.fire(tomorrow, minutes: 9 * 60)!
        recoverCenter.history = [recoverCenter.queue.removeValue(forKey: id)!]
        reopened.reminders.checkTime(); wait(reopened.reminders)
        check(reopened.reminders.next == nil && !reopened.reminders.includes(tomorrow.key) &&
              recoverCenter.history.count == 1, "到点后更新下一次提醒，保留通知中心的历史记录")
        reopened.setNote(tomorrow, text: "", color: 1)
        reopened.writeNotes();wait(reopened.reminders)
        check(recoverCenter.history.isEmpty, "删除原文后也撤下已送达的预览")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        let travelCenter = TestCenter(), travel = device("travel", travelCenter)
        travel.reminders.enable(); wait(travel.reminders)
        travel.setNote(tomorrow, text: "已提醒")
        travel.writeNotes(); wait(travel.reminders)
        travelCenter.history = [travelCenter.queue.removeValue(forKey: id)!]
        // The earlier time zone has already delivered this date. On relaunch the
        // destination's local clock is still before nine, and no timer ran in between.
        clock = Reminder.fire(tomorrow, minutes: 7 * 60)!
        let arrival = device("travel", travelCenter)
        check(travelCenter.queue[id] == nil && !arrival.reminders.includes(tomorrow.key),
              "跨时区冷启动不重复安排已送达日期")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        let goneCenter = TestCenter()
        let gone = device("gone", goneCenter)
        gone.reminders.enable(); wait(gone.reminders)
        gone.setNote(tomorrow, text: "已送达后清除横幅"); gone.writeNotes(); wait(gone.reminders)
        let key = "reminder.scheduled"
        var times = AppModel.defaults.dictionary(forKey: key) as! [String: Date]
        times[tomorrow.key] = Reminder.fire(tomorrow, minutes: 6 * 60)
        AppModel.defaults.set(times, forKey: key)
        goneCenter.queue = [:]
        clock = Reminder.fire(tomorrow, minutes: 7 * 60)!
        let dismissed = device("gone", goneCenter)
        check(goneCenter.queue.isEmpty && dismissed.reminders.next == nil, "无横幅时也不重排旧时区已到点的提醒")
        clock = Reminder.fire(today, minutes: 12 * 60)!
        do {
            let eventCenter = TestCenter(), calendar = device("events", eventCenter)
            let store = calendar.anniversaries
            let daily = calendar.reminders
            let target = today.adding(days: 9)
            let event = Anniversary(start: target, name: "绝不展示的名字", kind: .birthday)
            let key = Reminder.anniversaryID(target, lead: 7)
            check(!daily.enabled && eventCenter.authCount == 0, "首次启动不申请纪念日权限")
            let silent = try store.save(event, replacing: nil, lead: -1)
            wait(daily)
            check(eventCenter.authCount == 0 && eventCenter.queue.isEmpty, "新建默认不提醒")
            let item = try store.save(event, replacing: silent, lead: 7)
            wait(daily)
            let trigger = eventCenter.queue[key]?.trigger as? UNCalendarNotificationTrigger
            check(eventCenter.authCount == 1 && !daily.enabled && daily.hasAlarms, "独立开启纪念日，不捆绑备忘")
            check(eventCenter.queue.count == 3, "每年只预排三次，避免占满系统队列")
            check(trigger?.dateComponents.date == Reminder.fire(target.adding(days: -7), minutes: 540) &&
                  Reminder.day(key) == target && Reminder.day("suishi.anniversary.9." + target.key) == nil,
                  "提前一周按本地时间触发，点击定位目标日，拒绝非法间隔")
            check(eventCenter.queue[key]?.content.body == Reminder.privateBody &&
                  eventCenter.queue[key]?.content.title.contains(event.name) == false &&
                  daily.mayPresent(key, body: Reminder.privateBody), "纪念日名称不进入通知")
            daily.changeTime(8 * 60); wait(daily)
            check(daily.nextAnniversary == Reminder.fire(target.adding(days: -7), minutes: 480),
                  "更改本机时间更新纪念日")
            calendar.setNote(target, text: "不要忘记取蛋糕")
            calendar.writeNotes()
            let bytes = try Data(contentsOf: calendar.localURL)
            daily.enable(); wait(daily)
            let noteID = Reminder.prefix + target.key
            check(eventCenter.queue[noteID] != nil && eventCenter.queue[key] != nil, "提前通知和目标日备忘分别保留")
            let same = try store.save(event, replacing: item, lead: 0)
            wait(daily)
            let merged = eventCenter.queue[noteID]
            check(eventCenter.queue[key] == nil && merged?.content.title.contains("纪念日与备忘") == true &&
                  eventCenter.queue[Reminder.anniversaryID(target, lead: 0)] == nil && daily.confirmed.contains(target.key),
                  "目标日期和提醒时刻相同只排一次")
            daily.toggleMute(target.key); wait(daily)
            let sameKey = Reminder.anniversaryID(target, lead: 0)
            check(eventCenter.queue[sameKey] != nil && eventCenter.queue[noteID] == nil, "单日静音备忘不关闭纪念日")
            daily.disable(); wait(daily)
            check(eventCenter.queue[sameKey] != nil, "关闭备忘提醒仍保留纪念日")
            var otherEvent = event
            otherEvent.name = "另一件事"
            let extra = try store.save(otherEvent, replacing: nil, lead: 0)
            wait(daily)
            check(eventCenter.queue.count == 3 && store.on(target).count == 2, "同一天两个纪念日都能查看且合并通知")
            calendar.editAnniversary(same)
            calendar.anniversaryDraft?.rule.name = "尚未保存"
            calendar.openReminder(target)
            check(calendar.pendingReminder == target && calendar.anniversaryDraft?.rule.name == "尚未保存" &&
                  calendar.overlay == .anniversaryEditor, "通知不覆盖正在编辑的纪念日")
            calendar.finishEditing()
            check(calendar.selected == target && calendar.pendingReminder == nil, "结束编辑后继续定位")
            let stored = try Data(contentsOf: store.local)
            do { try calendar.exportNotes(to: store.local); check(false, "备忘导出不得覆盖纪念日") }
            catch { check((try? Data(contentsOf: store.local)) == stored, "备忘导出不会覆盖纪念日库") }
            check(calendar.importData(stored) == AppModel.ImportError.invalid.rawValue, "纪念日不会误导入备忘")
            try store.remove(extra); wait(daily)
            check(eventCenter.queue[sameKey] != nil, "仅删一项仍保留同日另一项的通知")
            try store.remove(same); wait(daily)
            check(eventCenter.queue.isEmpty && !daily.hasAlarms && !daily.mayPresent(sameKey, body: Reminder.privateBody) &&
                  (try? Data(contentsOf: calendar.localURL)) == bytes, "删最后一项撤销通知，备忘原文件不变")
            let failure = TestCenter(), broken = device("noAlarm", failure)
            failure.grant = false
            let reminder = broken.reminders
            let entry = try broken.anniversaries.save(event, replacing: nil, lead: 1)
            wait(reminder)
            check(failure.queue.isEmpty && reminder.issue != nil && broken.anniversaries.entries == [entry] &&
                  !reminder.enabled, "通知权限被拒不丢纪念日，不启用备忘")
            failure.status = .authorized; failure.fail = true
            reminder.refresh(); wait(reminder)
            check(reminder.issue != nil && reminder.nextAnniversary == nil, "系统拒绝接收纪念日时不误报已安排")
            failure.fail = false; reminder.retry(); wait(reminder)
            check(reminder.issue == nil && failure.queue.count == 3 && failure.authCount == 1, "单独重试纪念日成功")
            let past = Anniversary(start: today, name: "已过时间", unit: .once)
            try broken.anniversaries.save(past, replacing: entry, lead: 0)
            wait(reminder)
            check(failure.queue.isEmpty, "一次性纪念日已过提醒时间不补发")
            let week = Anniversary(start: tomorrow, name: "每周", unit: .week)
            try broken.anniversaries.save(week, replacing: nil, lead: 0)
            wait(reminder)
            check(failure.queue.count == 12, "按周预排十二次")
            clock = Reminder.fire(today.adding(days: 16), minutes: 720)!
            reminder.refresh(); wait(reminder)
            check(failure.queue.count == 12 && failure.queue[Reminder.anniversaryID(tomorrow, lead: 0)] == nil &&
                  reminder.nextAnniversary == Reminder.fire(today.adding(days: 22), minutes: 540),
                  "跨周唤醒补充最近日期，不重排已过纪念日")
            clock = Reminder.fire(today, minutes: 720)!
        } catch { check(false, "纪念日与提醒集成测试异常 \(error)") }
        AnniversaryTests.dates(check)
        do { try AnniversaryTests.storage(root: root, check: check) }
        catch { check(false, "纪念日存储异常 \(error)") }
        do {
            let cloud = root.appendingPathComponent("other-cloud")
            try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
            AppModel.cloudRootOverride = cloud
            let a = device("syncAnnA", TestCenter()), b = device("syncAnnB", TestCenter())
            func settle(_ test: () -> Bool) -> Bool {
                let limit = Date().addingTimeInterval(5)
                while !test() && Date() < limit {
                    a.cloudSync(force: true)
                    b.cloudSync(force: true)
                    RunLoop.main.run(until: Date().addingTimeInterval(0.035))
                }
                return test()
            }
            let name = Anniversary(start: tomorrow, name: "只同步规则")
            let original = try a.anniversaries.save(name, replacing: nil, lead: 7)
            a.setICloud(true)
            b.setICloud(true)
            check(settle { b.anniversaries.entries == [original] } && b.anniversaries.lead(original.event) == -1,
                  "模拟双 Mac 开启同步，纪念日跨机而提醒独立")
            let syncedData = try Data(contentsOf: a.anniversaries.cloud)
            let oldClient = AppModel.exchange(local: [tomorrow.key: Note(t: "旧版写入", c: 1)], url: a.cloudFile)
            check(oldClient.error == nil && (try? Data(contentsOf: a.anniversaries.cloud)) == syncedData,
                  "旧版只读写 notes.json，纪念日文件未改变")
            b.setICloud(false)
            try a.anniversaries.remove(original)
            let offline = try b.anniversaries.save(Anniversary(start: later, name: "离线新增"), replacing: nil, lead: -1)
            b.setICloud(true)
            check(settle { a.anniversaries.entries == [offline] && b.anniversaries.entries == [offline] },
                  "离线新增与另一端删除后，重连收敛且不复活旧项")
            a.setICloud(false)
            b.setICloud(false)
            let daily = device("notesDamaged", TestCenter())
            try Data("损坏".utf8).write(to: daily.localURL)
            let reopened = device("notesDamaged", TestCenter())
            try reopened.anniversaries.save(name, replacing: nil, lead: -1)
            reopened.openReminder(tomorrow, anniversary: true)
            check(!reopened.notesAvailable && reopened.selected == tomorrow && reopened.openedAnniversary,
                  "备忘损坏时仍可单独查看纪念日")
            let c = TestCenter()
            let many = device("manyEvents", c)
            many.reminders.enable(); wait(many.reminders)
            for i in 1...77 { many.setNote(today.adding(days: i), text: "备忘 \(i)") }
            many.writeNotes(); wait(many.reminders)
            let early = Anniversary(start: today.adding(days: 10), name: "优先排近期", unit: .once)
            let saved = try many.anniversaries.save(early, replacing: nil, lead: 7)
            wait(many.reminders)
            let earlyID = Reminder.anniversaryID(early.start, lead: 7)
            check(c.queue.count == 60 && c.queue[earlyID] != nil && many.reminders.waiting == 18 &&
                  c.queue[Reminder.prefix + today.adding(days: 60).key] == nil, "合并队列仍按投递日期优先，备忘显示准确待排数量")
            if let notification = c.queue[earlyID] {
                c.history = [notification]
                c.queue[earlyID] = nil
                many.reminders.refresh(); wait(many.reminders)
                check(c.queue[earlyID] == nil && many.reminders.confirmed.contains(early.start.key),
                      "提前提醒已投递不重复安排，也不取消未来的同日备忘")
            } else { check(false, "提前一周的通知应已安排") }
            try many.anniversaries.remove(saved); wait(many.reminders)
            check(c.history.isEmpty && c.queue.count == 60, "纪念日删除后清理通知中心并保留其他备忘")

            // H1.1: flushOnQuit waits for pending AnniversaryStore iCloud sync
            let quitCloud = root.appendingPathComponent("quit-cloud")
            try FileManager.default.createDirectory(at: quitCloud, withIntermediateDirectories: true)
            AppModel.cloudRootOverride = quitCloud
            let qModel = device("quitAnn", TestCenter())
            qModel.setICloud(true)
            let qAnn = try qModel.anniversaries.save(Anniversary(start: tomorrow, name: "退出前新建纪念日"), replacing: nil, lead: -1)
            check(qModel.flushOnQuit(), "退出刷写返回成功")
            let flushedBook = try AnniversaryBook.decode(Data(contentsOf: qModel.anniversaries.cloud))
            check(flushedBook.entries == [qAnn], "改完纪念日立即退出时等待云端同步落盘")
            try qModel.anniversaries.remove(qAnn)
            check(qModel.flushOnQuit(), "删除纪念日后退出刷写返回成功")
            let flushedAfterDel = try AnniversaryBook.decode(Data(contentsOf: qModel.anniversaries.cloud))
            check(flushedAfterDel.entries.isEmpty && flushedAfterDel.removed.contains(qAnn.id), "删完纪念日立即退出也同步到云端")

            // H1.2 (Decision 1A): Import conflict inspection & keepNewer vs overwrite
            let impModel = device("impConflict", TestCenter())
            let dA = today, dB = tomorrow, dC = later, dD = today.adding(days: 3)
            let baseLocal: [String: Note] = [
                dA.key: Note(t: "本机较新内容", c: 1, u: 2_000_000_000),
                dB.key: Note(t: "本机较旧内容", c: 2, u: 1_500_000_000),
                dC.key: Note(t: "两边完全一致", c: 3, u: 1_600_000_000),
            ]
            try AppModel.encode(baseLocal)!.write(to: impModel.localURL, options: .atomic)
            AppModel.dataDirOverride = root.appendingPathComponent("impConflict")
            let impLoaded = AppModel()
            let backupPayload = AppModel.encode([
                dA.key: Note(t: "备份里的旧版", c: 4, u: 1_700_000_000),
                dB.key: Note(t: "备份里的新版", c: 5, u: 1_900_000_000),
                dC.key: Note(t: "两边完全一致", c: 3, u: 1_400_000_000),
                dD.key: Note(t: "备份独有日期", c: 1, u: 1_700_000_000),
            ])!
            if case .success(let info) = impLoaded.inspectImport(backupPayload) {
                check(info.total == 4 && info.conflicts == 2, "导入前准确识别同日内容不同的冲突天数（排除相同与新增日）")
            } else { check(false, "导入预检不应失败") }
            let keptCount = impLoaded.importData(backupPayload, mode: .keepNewer)
            check(keptCount == 2 &&
                  impLoaded.note(dA)?.t == "本机较新内容" && impLoaded.note(dA)?.c == 1 &&
                  impLoaded.note(dB)?.t == "备份里的新版" && impLoaded.note(dB)?.c == 5 &&
                  impLoaded.note(dC)?.t == "两边完全一致" &&
                  impLoaded.note(dD)?.t == "备份独有日期",
                  "按修改时间保留较新记录：保护本机新改内容，合入备份更新项与独有日期")
            let beforeBytes = try Data(contentsOf: impLoaded.localURL)
            let secondKeep = impLoaded.importData(backupPayload, mode: .keepNewer)
            check(secondKeep == 0 && (try? Data(contentsOf: impLoaded.localURL)) == beforeBytes,
                  "重复按较新模式导入无变更时不重写磁盘")
            let overCount = impLoaded.importData(backupPayload, mode: .overwrite)
            check(overCount == 1 && impLoaded.note(dA)?.t == "备份里的旧版" && (impLoaded.note(dA)?.u ?? 0) > 2_000_000_000,
                  "显式选择用备份覆盖同日记录时，覆盖本机同日内容并推进时间戳")

            // H1.4: Cross-midnight alignment (login-launch overnight, <30s rollover on Today, and active editing protection)
            let stale = YMD(2025, 12, 31)
            let nightLogin = device("nightLogin", TestCenter())
            nightLogin.today = stale
            nightLogin.select(stale)
            nightLogin.preparePanel()
            check(nightLogin.today == YMD.today && nightLogin.isAtToday, "开机自启未曾打开面板，跨夜后首次点开直接对齐今天")

            let nightShort = device("nightShort", TestCenter())
            nightShort.today = stale
            nightShort.select(stale)
            let hideAt = ContinuousClock.now
            nightShort.panelDidHide(at: hideAt)
            nightShort.preparePanel(at: hideAt.advanced(by: .seconds(8)))
            check(nightShort.today == YMD.today && nightShort.isAtToday, "原本停在今天，跨午夜 30 秒内重开也跟进到新的一天")

            let nightEditing = device("nightEditing", TestCenter())
            nightEditing.today = stale
            nightEditing.select(stale)
            nightEditing.isUserEditingNote = { true }
            nightEditing.refreshDay()
            check(nightEditing.today == YMD.today && nightEditing.selected == stale, "零点正在输入备忘时只更新菜单栏今天，不强行切走当前编辑日")

            // v1.7.0: Unfinished todo carryover (7-day lookback, single/multi-day labels, atomic move, in-place toggle, no bogus reminder, write-failure rollback)
            let carryCenter = TestCenter()
            carryCenter.status = .authorized
            let carry = device("carryover", carryCenter)
            carry.reminders.enable()
            wait(carry.reminders)
            let cToday = carry.today
            let y1 = cToday.adding(days: -1)
            let y3 = cToday.adding(days: -3)
            let y8 = cToday.adding(days: -8)

            check(carry.carryoverPrompt() == nil, "无历史未完成待办时不显示轻提示")
            carry.setNote(y8, text: "- [ ] 八天前旧事")
            carry.setNote(y1, text: "昨日记录\n- [x] 已做完\n- [ ]   ")
            check(carry.carryoverPrompt() == nil, "超过 7 天、已完成及空白待办不触发轻提示")

            carry.setNote(y3, text: "- [ ] 周五周报", color: 2)
            let pFriday = carry.carryoverPrompt()
            check(pFriday?.totalOpen == 1 && pFriday?.fullLabel == "\(y3.m)/\(y3.d) 1 项未完",
                  "跨周末回看 7 天内单日未完待办，标出对应月/日")

            carry.setNote(y1, text: "昨日纪要\n- [ ] 寄发票\n- [x] 订机票\n- [ ] 回电话", color: 1)
            let pMulti = carry.carryoverPrompt()
            check(pMulti?.totalOpen == 3 && pMulti?.fullLabel == "近7日 3 项未完" && pMulti?.groups.count == 2,
                  "多日存在未完待办时汇总为近7日提示并按最近日期优先分组")

            // Complete Friday item in place, leaving only yesterday's 2 items -> label switches to "昨日 2 项未完"
            check(carry.toggleCarryoverTask(day: y3, taskIndex: 0, expectedBody: "周五周报"), "原日期直接勾选完成")
            check(carry.note(y3)?.t == "- [x] 周五周报" && carry.note(y3)?.c == 2 &&
                  carry.carryoverPrompt()?.fullLabel == "昨日 2 项未完",
                  "原日期勾选保留颜色标记，提示自动收敛为昨日 2 项未完")

            // Move 1 item from yesterday to today atomically
            carry.setNote(cToday, text: "今日早会")
            check(carry.writeNotes(), "保存今日初始文字")
            let firstMove = carry.carryoverPrompt()!.groups[0].items[0]
            check(carry.moveCarryoverToToday([firstMove]) == 1, "单条待办顺延到今天")
            check(carry.note(y1)?.t == "昨日纪要\n- [x] 订机票\n- [ ] 回电话" && carry.note(y1)?.c == 1 &&
                  carry.note(cToday)?.t == "今日早会\n- [ ] 寄发票",
                  "顺延后原日期仅移除该条未完待办并保留正文与已完成项，今天末尾追加该待办")
            wait(carry.reminders)
            check(!carry.reminders.includes(cToday.key), "顺延到今天的待办不误触发当天新建提醒")

            // Simulate disk write failure (read-only directory blocks .atomic rename) -> atomic rollback, neither day half-mutated!
            let carryDir = carry.localURL.deletingLastPathComponent()
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: carryDir.path)
            let remainingItem = carry.carryoverPrompt()!.allItems
            let failedCount = carry.moveCarryoverToToday(remainingItem)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: carryDir.path)
            check(failedCount == 0 && carry.localIssue == .write &&
                  carry.note(y1)?.t == "昨日纪要\n- [x] 订机票\n- [ ] 回电话" &&
                  carry.note(cToday)?.t == "今日早会\n- [ ] 寄发票",
                  "写盘失败时顺延操作整批回滚，绝不出现原日已删而今日未写入的半状态")

            // Retry after permission restored -> succeeds and clears prompt
            check(carry.moveCarryoverToToday(carry.carryoverPrompt()!.allItems) == 1 &&
                  carry.localIssue == nil &&
                  carry.carryoverPrompt() == nil &&
                  carry.note(y1)?.t == "昨日纪要\n- [x] 订机票" &&
                  carry.note(cToday)?.t == "今日早会\n- [ ] 寄发票\n- [ ] 回电话",
                  "恢复权限后顺延成功落盘，未完提示自动消失")
        } catch { check(false, "跨机与队列检查异常 \(error)") }
        print(failures == 0 ? "ALL PASS" : "\(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
