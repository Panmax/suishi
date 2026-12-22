import Foundation

/// `Suishi --selftest-sync` — two simulated Macs share one temporary "iCloud Drive" folder.
/// Never touches the real iCloud Drive or the user's notes.
enum SyncSelfTest {
    static func run() -> Never {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("suishi-synctest-\(UUID().uuidString)")
        var suites: [String] = []
        AppModel.cloudRootOverride = tmp.appendingPathComponent("cloud")
        try? FileManager.default.createDirectory(at: AppModel.cloudRootOverride!, withIntermediateDirectories: true)
        HolidaySync.enabled = false

        func device(_ name: String) -> AppModel {
            AppModel.dataDirOverride = tmp.appendingPathComponent(name)
            // an absolute path keeps the plist inside the temp folder instead of ~/Library/Preferences
            let suite = tmp.appendingPathComponent("defaults-\(name)").path
            suites.append(suite)
            AppModel.defaults = UserDefaults(suiteName: suite)!
            return AppModel()
        }
        var failures = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failures += 1 } }
        func tick() { Thread.sleep(forTimeInterval: 0.02) }
        let d1 = YMD(2027, 1, 1), d2 = YMD(2027, 1, 2), d3 = YMD(2027, 1, 3), d4 = YMD(2027, 1, 4)

        let a = device("mac-a")
        a.setNote(d4, text: "开启同步前的本地记录", color: 2)      // existed before iCloud was turned on
        a.writeNotes()
        a.setICloud(true); a.syncNowBlocking()
        a.setNote(d1, text: "A 写的", color: 1); a.syncNowBlocking()
        check(FileManager.default.fileExists(atPath: a.cloudFile.path), "记录文件写入 iCloud 云盘/岁时/notes.json")

        let b = device("mac-b")
        b.setNote(d3, text: "B 开启同步前的记录", color: 0); b.writeNotes()
        b.setICloud(true); b.syncNowBlocking()
        check(b.note(d1)?.t == "A 写的" && b.note(d1)?.c == 1, "新设备开启同步后拿到已有记录")
        check(b.note(d4)?.t == "开启同步前的本地记录", "A 开启同步前的本地记录也被上传")
        b.setNote(d2, text: "B 写的", color: 4); b.syncNowBlocking()
        a.syncNowBlocking()
        check(a.note(d2)?.t == "B 写的" && a.note(d3)?.t == "B 开启同步前的记录", "A 收到 B 的新记录")

        a.setNote(d3, text: "A 改的（较早）"); tick()
        b.setNote(d3, text: "B 改的（较新）")
        a.syncNowBlocking(); b.syncNowBlocking(); a.syncNowBlocking()
        check(a.note(d3)?.t == "B 改的（较新）" && b.note(d3)?.t == "B 改的（较新）", "同一天两边都改：较新的修改胜出，两边一致")

        a.setNote(d1, text: "", color: 0); a.syncNowBlocking(); b.syncNowBlocking()
        check(b.note(d1) == nil && b.visibleNotes[d1.key] == nil, "删除也会同步")

        b.setNote(d2, color: 5); tick(); a.setNote(d4, text: "A 同时改另一天")
        b.syncNowBlocking(); a.syncNowBlocking(); b.syncNowBlocking()
        check(a.note(d2)?.c == 5 && b.note(d4)?.t == "A 同时改另一天", "两边同时改不同的日子：都保留")

        let c = device("mac-c")
        c.setICloud(true); c.syncNowBlocking()
        check(c.visibleNotes.count == a.visibleNotes.count && c.visibleNotes.count == 3, "第三台设备与前两台完全一致（3 条）")

        let localData = try? Data(contentsOf: a.localURL)
        check(localData != nil && (try? JSONDecoder().decode(NotesFile.self, from: localData!))?.notes[d2.key]?.c == 5, "本机副本同时更新（断网也不丢）")

        let list = "周六早上\n- [ ] 买菜\n- [x] 预约"
        a.setNote(d2, text: list); a.syncNowBlocking(); b.syncNowBlocking()
        check(b.note(d2)?.t == list && b.note(d2)?.c == 5, "混排清单原文和标记同步到另一台 Mac")
        tick()
        let completed = list.replacingOccurrences(of: "[ ]", with: "[x]")
        b.setNote(d2, text: completed); b.syncNowBlocking(); a.syncNowBlocking()
        check(a.note(d2)?.t == completed, "另一台 Mac 勾选后同步完成状态")
        let exported = tmp.appendingPathComponent("checklist.json")
        do {
            try a.exportNotes(to: exported)
            let original = try Data(contentsOf: exported)
            let imported = device("checklist-import")
            let count = imported.importData(original)
            check(count > 0 && imported.note(d2)?.t == completed && imported.note(d2)?.c == 5,
                  "导出再导入，保留清单文字、颜色和完成状态")
        } catch { check(false, "清单导出失败 \(error)") }

        // —— 1.0.x notes carry no timestamp: the same day on two Macs must keep both texts ——
        let d5 = YMD(2027, 1, 5)
        AppModel.cloudRootOverride = tmp.appendingPathComponent("cloud2")
        try? FileManager.default.createDirectory(at: AppModel.cloudRootOverride!, withIntermediateDirectories: true)
        func legacyDevice(_ name: String, _ text: String) -> AppModel {
            let dir = tmp.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? JSONEncoder().encode(NotesFile(app: "suishi", v: 1, notes: [d5.key: Note(t: text, c: 1)])).write(to: dir.appendingPathComponent("notes.json"))
            return device(name)
        }
        let o1 = legacyDevice("old-1", "旧版 A 的记录"), o2 = legacyDevice("old-2", "旧版 B 的记录")
        o1.setICloud(true); o1.syncNowBlocking()
        o2.setICloud(true); o2.syncNowBlocking(); o1.syncNowBlocking()
        let t1 = o1.note(d5)?.t ?? "", t2 = o2.note(d5)?.t ?? ""
        check(t1 == t2 && t1.contains("旧版 A") && t1.contains("旧版 B"), "旧版（无时间戳）同一天两边都有记录：两段都保留，两边一致")

        // —— a cloud file we can't parse is never overwritten ——
        Thread.sleep(forTimeInterval: 0.3)          // let background passes started by setICloud finish
        let garbage = Data("{\"notes\": 这不是 JSON".utf8)
        try? garbage.write(to: o1.cloudFile)
        o1.setNote(d5, text: "损坏期间的修改"); o1.syncNowBlocking()
        check((try? Data(contentsOf: o1.cloudFile)) == garbage && o1.syncStatus.contains("暂停"), "云端文件损坏：不覆盖、提示暂停同步")
        check(o1.note(d5)?.t == "损坏期间的修改", "云端文件损坏：本机修改仍保留")

        // —— imports are normalised ——
        let d = device("mac-d")
        let n = d.importData(Data(#"{"notes":{"2027-2-5":{"t":"春节","c":9},"todo":{"t":"x","c":1},"2027-13-40":{"t":"y","c":1},"2027-02-30":{"t":"z","c":1}}}"#.utf8))
        check(n == 1 && d.note(YMD(2027, 2, 5))?.t == "春节" && d.note(YMD(2027, 2, 5))?.c == Note.colorCount - 1,
              "导入：规范日期写法、丢弃不存在的日期、修正颜色编号")
        check(AppModel.merge(["k": Note(t: "本机", c: 0, u: nil)], ["k": Note(t: "远端", c: 0, u: nil)])["k"]?.t.contains("本机") == true,
              "合并：两边都没有时间戳时不丢本机内容")

        // Local file failures. Exercise the same entry points used on hide, quit and sync.
        do {
            let fm = FileManager.default
            func mode(_ url: URL, _ bits: Int) throws {
                try fm.setAttributes([.posixPermissions: bits], ofItemAtPath: url.path)
            }
            func read(_ model: AppModel) throws -> Data { try Data(contentsOf: model.localURL) }
            let first = device("safety")
            first.writeNotes()
            check(!fm.fileExists(atPath: first.localURL.path), "空库只查看不创建文件")
            first.setNote(d1, text: "原件", color: 2)
            let initial = first.writeNotes()
            let original = try read(first)
            let identity = try fm.attributesOfItem(atPath: first.localURL.path)[.systemFileNumber] as? NSNumber
            first.setNote(d1, text: "原件")
            first.writeNotes()
            first.flushOnQuit()
            let current = try fm.attributesOfItem(atPath: first.localURL.path)[.systemFileNumber] as? NSNumber
            check(initial && identity != nil && current == identity, "相同输入、收起、退出都不替换原文件")

            try mode(first.localURL, 0)
            let blocked = device("safety")
            blocked.setNote(d2, text: "不可写")
            blocked.writeNotes()
            blocked.flushOnQuit()
            try mode(first.localURL, 0o600)
            blocked.flushOnQuit()
            let untouched = try read(blocked)
            check(!blocked.notesAvailable && untouched == original, "拒读时禁止编辑和覆盖，权限恢复也不空写")
            blocked.setNote(d2, text: "恢复后", color: 1)
            blocked.writeNotes()
            let loaded = device("safety")
            check(loaded.note(d1)?.t == "原件" && loaded.note(d2)?.t == "恢复后", "恢复后先重读再编辑，两条均可回读")

            let bad = device("bad").localURL
            for bytes in [Data("{".utf8), Data(#"{"v":3,"unknown":1,"notes":{}}"#.utf8)] {
                try bytes.write(to: bad)
                let m = device("bad")
                m.icloud = true
                m.syncNowBlocking()
                m.setNote(d2, text: "不应写入")
                let result = m.importData(original)
                m.flushOnQuit()
                let retained = try read(m)
                check(!m.notesAvailable && result < 0 && retained == bytes, "损坏或新版文件不被同步、导入、退出覆盖")
            }
            let file = loaded.localURL, dir = file.deletingLastPathComponent()
            let prior = try read(loaded)
            try mode(dir, 0o555)
            loaded.setNote(d3, text: "末字")
            let failed = !loaded.writeNotes()
            loaded.icloud = true
            let incoming = Note(t: "远端", c: 2, u: Date().timeIntervalSince1970 + 1)
            let accepted = loaded.applyExchange(.init(notes: [d3.key: incoming], error: nil), gen: 0)
            loaded.icloud = false
            check(!accepted && loaded.note(d3)?.t == "末字", "旧同步请求返回时不能替换本机未保存的草稿")
            let count = loaded.importData(AppModel.encode([d4.key: Note(t: "导入", c: 3)])!)
            let denied = try read(loaded)
            let canQuit = loaded.flushOnQuit()
            try mode(dir, 0o700)
            check(failed && !canQuit && count < 0 && loaded.note(d4) == nil && denied == prior &&
                  loaded.needsSave && loaded.localIssue == .write, "写入失败时导入不生效，保留已有编辑并拦住退出")
            loaded.retryNotes()
            check(loaded.localIssue == nil && !loaded.needsSave && device("safety").note(d3)?.t == "末字",
                  "恢复写权限后重试，重启可回读")
            loaded.setNote(d1, text: "", color: 0)
            loaded.writeNotes()
            check(device("safety").note(d1) == nil, "主动清空仍会保存")
            try original.write(to: file, options: .atomic)
            loaded.setNote(d4, text: "不应覆盖")
            let saved = loaded.writeNotes()
            let other = try read(loaded)
            check(!saved && loaded.localIssue == .changed && other == original, "打开后原件被替换，保留外部修改")
            do {
                try loaded.exportNotes(to: file)
                check(false, "导出不能覆盖原文件")
            } catch CocoaError.fileWriteFileExists {
                let retained = try read(loaded)
                check(retained == original, "另存时拒绝覆盖当前记录文件")
            }

            // Pulling a cloud-only change must also survive failure of the local write.
            AppModel.cloudRootOverride = tmp.appendingPathComponent("test-remote")
            try fm.createDirectory(at: AppModel.cloudDir, withIntermediateDirectories: true)
            let receiver = device("receiver")
            let dst = receiver.localURL.deletingLastPathComponent()
            try original.write(to: receiver.cloudFile)
            receiver.icloud = true
            try mode(dst, 0o555)
            receiver.syncNowBlocking()
            try mode(dst, 0o700)
            check(receiver.needsSave && receiver.localIssue == .write && receiver.syncStatus.isEmpty &&
                  receiver.note(d1)?.t == "原件", "同步合并写盘失败，保留待保存状态且不报成功")
            receiver.syncNowBlocking()
            check(!receiver.needsSave && receiver.localIssue == nil && device("receiver").note(d1)?.t == "原件",
                  "合并失败后重试，云端内容在本机可回读")
            let newer = Data(#"{"v":3,"notes":{}}"#.utf8)
            let was = try read(receiver)
            let rejected = receiver.importData(newer)
            let now = try read(receiver)
            check(rejected < 0 && was == now, "拒绝新版导入，保留原件")
        } catch {
            check(false, "本机文件故障测试未能完成 \(error)")
        }

        for (start, end) in [(YMD(2027, 1, 31), YMD(2027, 2, 14)),
                             (YMD(2027, 2, 14), YMD(2027, 1, 31)),
                             (YMD(2026, 12, 31), YMD(2027, 1, 1))] {
            let m = device("range-" + start.key)
            m.select(start)
            m.select(end, shift: true)
            m.finishRange()
            m.setNote(m.selected, text: "起点")
            m.writeNotes()
            let reopened = device("range-" + start.key)
            check(m.viewY == start.y && m.viewM == start.m && m.selected == start && m.rangeEnd == nil &&
                  reopened.note(start)?.t == "起点" && reopened.note(end) == nil, "区间完成后显示并写入起点 " + start.key)
        }

        let calendar = device("day-cache")
        let valentines = YMD(2027, 2, 14)
        func showsHoliday() -> Bool {
            calendar.engine.day(valentines)?.chips.contains { $0.t == "情人节" } == true &&
            calendar.engine.yearEvents(2027)?.fest.contains { $0.n == "情人节" } == true
        }
        let enabled = showsHoliday()
        calendar.intl = false
        check(enabled && calendar.engine.day(valentines)?.chips.contains { $0.t == "情人节" } == false &&
              calendar.engine.yearEvents(2027)?.fest.contains { $0.n == "情人节" } == false,
              "同一天切换设置时，详情和跳转列表都刷新")
        let replacement = #"{"years":{"2027":{"days":[{"date":"2027-02-14","name":"测试假期","off":true}]}}}"#
        calendar.engine.setHolidayData(replacement)
        check(calendar.engine.day(valentines)?.chips.contains { $0.t.contains("测试假期") } == true &&
              calendar.engine.yearEvents(2027)?.months[1].t == "测试假期", "更新假期后详情和跳转列表都刷新")

        // —— v1.7.0 carryover across two iCloud-synced Macs: moving the sole task on yesterday creates a tombstone and never resurrects or duplicates ——
        AppModel.cloudRootOverride = tmp.appendingPathComponent("cloud-carry")
        try? FileManager.default.createDirectory(at: AppModel.cloudRootOverride!, withIntermediateDirectories: true)
        let ca = device("carry-a"), cb = device("carry-b")
        let cToday = ca.today, cYesterday = cToday.adding(days: -1)
        ca.setICloud(true); cb.setICloud(true)
        ca.setNote(cYesterday, text: "- [ ] 续费域名")
        ca.syncNowBlocking(); cb.syncNowBlocking()
        check(cb.carryoverPrompt()?.fullLabel == "昨日 1 项未完", "双机同步：另一台 Mac 看到昨日未完成待办提示")
        tick()
        let movedN = ca.moveCarryoverToToday(ca.carryoverPrompt()?.allItems ?? [])
        ca.syncNowBlocking(); cb.syncNowBlocking()
        check(movedN == 1 &&
              ca.note(cYesterday) == nil && cb.note(cYesterday) == nil &&
              ca.note(cToday)?.t == "- [ ] 续费域名" && cb.note(cToday)?.t == "- [ ] 续费域名" &&
              cb.carryoverPrompt() == nil,
              "双机同步：顺延唯一待办后昨日墓碑与今日新待办同步收敛，不复活不重复")

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        for s in suites { UserDefaults().removePersistentDomain(forName: s) }
        try? FileManager.default.removeItem(at: tmp)           // exit() skips defers — clean up explicitly
        exit(failures == 0 ? 0 : 1)
    }
}
