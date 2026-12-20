import Foundation

// Both calendars use civil day numbers from 1900-01-01. No elapsed seconds or
// system calendar settings enter recurrence calculations. Negative months are leap months.
struct CivilMonths {
    struct Month {
        let year, number, start, length: Int
    }
    let months: [Month]
    let first: [Int]
    static let solar = CivilMonths(lunar: false)
    static let lunar = CivilMonths(lunar: true)
    static let end = solar.months.last!.start + 30
    static let lower = YMD(1901, 1, 1), upper = YMD(2099, 12, 31)

    private init(lunar: Bool) {
        var list = [Month](), starts = [Int](), day = lunar ? 30 : 0
        for y in 1900...2099 {
            starts.append(list.count)
            let code = lunarMonthCodes[y - 1900]
            let leap = code & 15
            var numbers = Array(1...12)
            if lunar && leap > 0 { numbers.insert(-leap, at: leap) }
            let feb = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28
            let days = [31, feb, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
            for (i, n) in numbers.enumerated() {
                let count = lunar ? 29 + ((code >> (i + 4)) & 1) : days[i]
                list.append(Month(year: y, number: n, start: day, length: count))
                day += count
            }
        }
        starts.append(list.count)
        months = list
        first = starts
    }

    func year(_ y: Int) -> ArraySlice<Month> {
        guard (1900...2099).contains(y) else { return [] }
        return months[first[y - 1900]..<first[y - 1899]]
    }

    func index(_ value: YMD) -> Int? {
        year(value.y).firstIndex { $0.number == value.m }
    }

    func ordinal(_ value: YMD) -> Int? {
        guard let i = index(value), (1...months[i].length).contains(value.d) else { return nil }
        return months[i].start + value.d - 1
    }

    func date(_ day: Int) -> YMD {
        var l = 0, r = months.count
        while l + 1 < r {
            let mid = (l + r) / 2
            if months[mid].start <= day { l = mid } else { r = mid }
        }
        let m = months[l]
        return YMD(m.year, m.number, day - m.start + 1)
    }

    static func monthText(_ m: Int) -> String {
        let names = ["正","二","三","四","五","六","七","八","九","十","冬","腊"]
        return (m < 0 ? "闰" : "") + names[abs(m)-1] + "月"
    }
    static let dayNames = ["初一","初二","初三","初四","初五","初六","初七","初八","初九","初十",
                           "十一","十二","十三","十四","十五","十六","十七","十八","十九","二十",
                           "廿一","廿二","廿三","廿四","廿五","廿六","廿七","廿八","廿九","三十"]
}

extension YMD {
    var displayDate: String { "\(y)年\(m)月\(d)日" }
    var lunarText: String { CivilMonths.monthText(m) + CivilMonths.dayNames[d-1] }
}

struct Anniversary: Codable, Equatable {
    enum Kind: String, Codable { case anniversary, birthday, other }
    enum Unit: String, Codable { case year, month, week, once }
    var start: YMD
    var name = ""
    var kind = Kind.anniversary
    var lunar = false
    var unit = Unit.year
    var interval = 1
    var skipMissingDay = false
    var skipMissingLeap = false
    var showCount = false

    var calendar: CivilMonths { lunar ? .lunar : .solar }
    var solar: YMD? {
        guard let day = calendar.ordinal(start), (365...CivilMonths.end).contains(day) else { return nil }
        return CivilMonths.solar.date(day)
    }
    var valid: Bool {
        (1...99).contains(interval) && solar != nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            name.count <= 60 && !name.contains(where: \.isNewline)
    }
    var needsDayPolicy: Bool {
        guard unit == .month || unit == .year else { return false }
        if lunar { return start.d == 30 }
        return unit == .month ? start.d >= 29 : start.m == 2 && start.d == 29
    }
    var frequency: String {
        let n = interval == 1 ? "" : String(interval)
        switch unit {
        case .once: return "不重复"
        case .year: return "每\(n)年"
        case .month: return interval == 1 ? "每月" : "每\(n)个月"
        case .week: return "每\(n)周"
        }
    }

    var description: String {
        let label: String
        switch unit {
        case .once, .year:
            label = lunar ? "农历" + start.lunarText : "公历\(start.m)月\(start.d)日"
        case .month:
            label = lunar ? "农历" + CivilMonths.dayNames[start.d-1] : "公历\(start.d)日"
        case .week:
            let w = (calendar.ordinal(start) ?? 0) % 7
            label = "周" + String(Array("一二三四五六日")[w])
        }
        return frequency + " · " + label
    }
    struct Hit: Identifiable, Equatable {
        let day: YMD
        let reason, count: String
        var id: YMD { day }
    }

    // Jump to the interval containing the lower bound. A missed or shortened
    // month never moves the anchor of the next occurrence.
    func hits(from: YMD, through: YMD = CivilMonths.upper, limit: Int = 3) -> [Hit] {
        let table = calendar
        guard (1...99).contains(interval), let a = table.ordinal(start), a >= 365,
              let lo = CivilMonths.solar.ordinal(max(from, CivilMonths.lower)),
              let hi = CivilMonths.solar.ordinal(min(through, CivilMonths.upper)),
              max(a, lo) <= hi, limit > 0 else { return [] }
        var out = [Hit]()
        func append(_ day: Int, _ years: Int = 0, _ reason: String = "") {
            guard day >= lo && day <= hi else { return }
            let label = showCount && years > 0 && kind != .other ? "\(years)" + (kind == .birthday ? " 岁" : " 周年") : ""
            out.append(Hit(day: CivilMonths.solar.date(day), reason: reason, count: label))
        }
        func visit(_ m: CivilMonths.Month, _ why: String = "") {
            let short = start.d > m.length
            if short && skipMissingDay { return }
            let reason = [why, short ? "按月末" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
            append(m.start + min(m.length, start.d) - 1, unit == .year ? m.year - start.y : 0, reason)
        }
        switch unit {
        case .once: append(a)
        case .week:
            let stride = 7 * interval
            var d = a + max(0, (lo - a + stride - 1) / stride) * stride
            while d <= hi && out.count < limit { append(d); d += stride }
        case .month:
            let first = table.index(start)!, low = table.index(table.date(lo))!
            var i = first + max(0, (low - first + interval - 1) / interval) * interval
            while i < table.months.count && table.months[i].start <= hi && out.count < limit {
                visit(table.months[i])
                i += interval
            }
        case .year:
            let first = table.date(lo).y, last = table.date(hi).y
            var y = start.y + max(0, (first - start.y + interval - 1) / interval) * interval
            while y <= last && out.count < limit {
                let months = table.year(y)
                if let m = months.first(where: { $0.number == start.m }) {
                    visit(m)
                } else if start.m < 0 && !skipMissingLeap, let m = months.first(where: { $0.number == -start.m }) {
                    visit(m, "按" + CivilMonths.monthText(m.number))
                }
                y += interval
            }
        }
        return out
    }
}
