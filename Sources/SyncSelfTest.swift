import Foundation

/// `Suishi --selftest-sync` — two simulated Macs share one temporary "iCloud Drive" folder.
/// Never touches the real iCloud Drive or the user's notes.
enum SyncSelfTest {
    static func run() -> Never {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("suishi-synctest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        AppModel.cloudRootOverride = tmp.appendingPathComponent("cloud")
        try? FileManager.default.createDirectory(at: AppModel.cloudRootOverride!, withIntermediateDirectories: true)
        HolidaySync.enabled = false

        func device(_ name: String) -> AppModel {
            AppModel.dataDirOverride = tmp.appendingPathComponent(name)
            AppModel.defaults = UserDefaults(suiteName: "app.suishi.synctest.\(name).\(UUID().uuidString)")!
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

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
