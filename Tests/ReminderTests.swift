import AppKit
import SwiftUI
import UserNotifications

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
        let authCenter = TestCenter(), authModel = device("auth", authCenter)
        let auth = authModel.reminders
        authCenter.failAuthorization = true
        auth.enable(); wait(auth)
        check(!auth.enabled && !auth.asking && auth.issue != nil && auth.issue?.contains("重试") == false,
              "系统授权失败时保持关闭，重试按钮不会重复提示")
        authCenter.failAuthorization = false
        auth.retry(); wait(auth)
        check(auth.active && auth.issue == nil && authCenter.authCount == 2, "授权异常后用户主动重试可恢复")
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
        print(failures == 0 ? "ALL PASS" : "\(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
