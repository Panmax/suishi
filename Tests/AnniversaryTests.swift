import Foundation
import UserNotifications

@MainActor enum AnniversaryTests {
    static func dates(_ check: (Bool, String) -> Void) {
        let today = YMD(2027, 8, 25)
        var roll = 0
        for n in 365...CivilMonths.end {
            let solar = CivilMonths.solar.date(n), lunar = CivilMonths.lunar.date(n)
            if CivilMonths.solar.ordinal(solar) == n, CivilMonths.lunar.ordinal(lunar) == n { roll += 1 }
        }
        check(roll == 72684, "1901–2099 全量公农历往返")
        let birthday = Anniversary(start: YMD(1969,8,6), name: "生日", kind: .birthday, lunar: true, showCount: true)
        let next = birthday.hits(from: today)
        check(next.map(\.day) == [YMD(2027,9,6),YMD(2028,9,24),YMD(2029,9,13)] && next.map(\.count) == ["58 岁","59 岁","60 岁"], "农历生日与周岁")
        var leap = Anniversary(start: YMD(2025,-6,8), name: "闰六月", lunar: true)
        check(leap.solar == YMD(2025,8,1), "闰月起始日准确")
        check(leap.hits(from: today).first?.day == YMD(2028,7,29), "无闰月按同名普通月")
        leap.skipMissingLeap = true
        let leapDays = leap.hits(from: today)
        check(!leapDays.isEmpty && leapDays.allSatisfy { CivilMonths.lunar.date(CivilMonths.solar.ordinal($0.day)!).m == -6 }, "只在指定闰月过生日")
        leap.start.m = 6
        check(leap.hits(from: YMD(2025,1,1), through: YMD(2025,12,31)).count == 1, "普通月不在闰月重复")
        leap.unit = .month
        check(leap.hits(from: YMD(2025,1,1))[1].day == YMD(2025,8,1), "按月时闰月也计入")
        var thirty = Anniversary(start: YMD(1944,6,30), name: "三十", lunar: true)
        check(thirty.hits(from: today).first?.day == YMD(2028,8,19), "农历小月按廿九")
        thirty.skipMissingDay = true
        check(thirty.hits(from: today).first?.day == YMD(2029,8,9), "跳过小月，下一年仍为三十")
        var leapDay = Anniversary(start: YMD(2024,2,29), name: "闰日")
        check(leapDay.hits(from: today).map(\.day) == [YMD(2028,2,29),YMD(2029,2,28),YMD(2030,2,28)], "2 月 29 日按月末")
        leapDay.skipMissingDay = true
        check(leapDay.hits(from: today).map { $0.day.y } == [2028,2032,2036], "跳过平年")
        var month = Anniversary(start: YMD(2027,8,31), name: "月末", unit: .month)
        check(month.hits(from: YMD(2028,1,1)).map(\.day) == [YMD(2028,1,31),YMD(2028,2,29),YMD(2028,3,31)], "跨年后月末不漂移")
        month.interval = 2
        check(month.hits(from: today).map { $0.day.m } == [8,10,12], "每两个月从起始月算")
        month.unit = .week
        check(month.hits(from: YMD(2027,9,1)).first?.day == YMD(2027,9,14), "隔周重复")
        month.unit = .once
        check(month.hits(from: today).count == 1 && month.hits(from: YMD(2027,9,1)).isEmpty, "不重复且不补发")
        month.start = YMD(2099,12,31)
        month.unit = .year
        check(month.hits(from: today).count == 1, "支持范围尾日")
        month.start = YMD(2027,2,29)
        check(!month.valid && month.hits(from: today).isEmpty, "非法起始日无法保存")
        month.start = YMD(Int.max,Int.min,Int.max)
        check(!month.valid, "越界年份和月份拒绝导入")
    }

    static func storage(root: URL, check: (Bool, String) -> Void) throws {
        let url = root.appendingPathComponent("cal.json")
        let drive = root.appendingPathComponent("cloud/岁时/anniversaries.json")
        let prefs = UserDefaults(suiteName: root.appendingPathComponent("annPrefs").path)!
        let store = AnniversaryStore(local: url, cloud: drive, defaults: prefs)
        var r = Anniversary(start: YMD(2027,9,6),name: "测试")
        let a = try store.save(r, replacing: nil, lead: 1)
        let bytes = try Data(contentsOf: url)
        let b = try store.save(r, replacing: a, lead: 7)
        check(b.id == a.id && store.lead(b.event) == 7 && (try? Data(contentsOf: url)) == bytes, "仅改提醒不重写纪念日")
        let backup = root.appendingPathComponent("export.json")
        try store.export(to: backup)
        let archive = try Data(contentsOf: backup)
        let remote = try AnniversaryStore.exchange(AnniversaryBook.decode(bytes), drive).0
        let other = AnniversaryStore(local: root.appendingPathComponent("other.json"), cloud: drive,
                                     defaults: UserDefaults(suiteName: root.appendingPathComponent("otherPrefs").path)!)
        let count = try other.importData(archive)
        let twice = try other.importData(archive)
        check(count == 1 && twice == 0 && other.lead(b.event) == -1, "导入幂等且不导入本机提醒")
        let saved = try Data(contentsOf: other.local)
        for (file, label) in [(AppModel.encode([:])!, "普通记录备份"), (Data("{}".utf8), "无效 JSON 备份")] {
            do {
                _ = try other.importData(file)
                check(false, "拒绝" + label)
            } catch AnniversaryError.invalid {
                check((try? Data(contentsOf: other.local)) == saved && other.entries == [a], "误选" + label + "不改动纪念日")
            }
        }
        r.name = "A 端更改"
        let a2 = try store.save(r, replacing: a, lead: 7)
        r.name = "B 端更改"
        try other.save(r, replacing: a, lead: -1)
        let left = try AnniversaryBook.decode(Data(contentsOf: url))
        let right = try AnniversaryBook.decode(Data(contentsOf: other.local))
        let ab = try left.merging(right)
        let ba = try right.merging(left)
        check(ab == ba && ab.entries.count == 2 && !ab.entries.contains(a), "并发修改保留两份，旧版本不复活")
        let exchanged = try AnniversaryStore.exchange(left, drive).0
        let conflict = try AnniversaryStore.exchange(right, drive).0
        check(exchanged.entries == [a2] && conflict == ab, "模拟双机协调读写与冲突合并")
        try store.remove(a2)
        let gone = try AnniversaryBook.decode(Data(contentsOf: url))
        let merged = try gone.merging(remote)
        check(merged.entries.isEmpty && store.lead(a.event) == -1, "删除后重连不恢复旧记录或本机提醒")
        let restored = try store.importData(archive)
        check(restored == 1 && store.lead(a.event) == -1, "可主动从备份恢复删除项")
        let imported = try other.importData(archive)
        check(imported == 1 && other.entries.count == 2 && other.entries.contains(where: { $0.rule == a.rule })
              && other.entries.contains(where: { $0.rule == r }), "从备份导入旧版本也保留本机更改")
        let invalid = Data(#"{"app":"suishi.anniversaries","v":2}"#.utf8)
        try invalid.write(to: drive)
        do { _ = try AnniversaryStore.exchange(remote, drive); check(false,"拒绝覆盖新版云文件") }
        catch AnniversaryError.newer { check((try? Data(contentsOf: drive)) == invalid, "新版云文件原样保留") }
        try Data("bad".utf8).write(to: drive)
        do { _ = try AnniversaryStore.exchange(remote, drive); check(false,"拒绝覆盖损坏云文件") }
        catch AnniversaryError.invalid { check((try? Data(contentsOf: drive)) == Data("bad".utf8), "损坏云文件不覆盖") }
        try invalid.write(to: url)
        do { try store.save(r, replacing: nil, lead: -1); check(false, "拒绝覆盖外部修改") }
        catch AnniversaryError.changed { check(!store.available && (try? Data(contentsOf: url)) == invalid, "外部修改不覆盖") }
        store.reload()
        check(!store.available && store.alarms == nil, "未知本地版本暂停纪念日读写和排程")
    }
}
