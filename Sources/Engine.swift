import Foundation
import JavaScriptCore

struct YMD: Hashable, Codable, Comparable {
    var y: Int, m: Int, d: Int
    var key: String { String(format: "%04d-%02d-%02d", y, m, d) }
    init(_ y: Int, _ m: Int, _ d: Int) { self.y = y; self.m = m; self.d = d }
    /// Parses "2027-02-05" (also "2027-2-5"); nil unless it is a real date inside the supported 1901–2099 range.
    init?(key: String) {
        let utf8 = key.utf8
        if utf8.count == 10 {
            var it = utf8.makeIterator()
            @inline(__always) func d() -> Int? {
                guard let b = it.next(), b >= 48, b <= 57 else { return nil }
                return Int(b - 48)
            }
            if let y0 = d(), let y1 = d(), let y2 = d(), let y3 = d(), it.next() == 45,
               let m0 = d(), let m1 = d(), it.next() == 45,
               let d0 = d(), let d1 = d() {
                self.init(y0 * 1000 + y1 * 100 + y2 * 10 + y3, m0 * 10 + m1, d0 * 10 + d1)
                guard isValid else { return nil }
                return
            }
        }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        let p = parts.compactMap { Int($0) }
        guard parts.count == 3, p.count == 3 else { return nil }
        self.init(p[0], p[1], p[2])
        guard isValid else { return nil }
    }
    static let range = 1901...2099
    var isValid: Bool { Self.range.contains(y) && (1...12).contains(m) && d >= 1 && d <= Self.daysIn(y, m) }
    static func isLeapYear(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
    static func daysIn(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2: return isLeapYear(y) ? 29 : 28
        default: return 0
        }
    }
    static var today: YMD {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return YMD(c.year!, c.month!, c.day!)
    }
    var date: Date { Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))! }
    func adding(days n: Int) -> YMD {
        if n == 0 { return self }
        if let ord = CivilMonths.solar.ordinal(self) {
            let target = ord + n
            if target >= 0 && target <= CivilMonths.end { return CivilMonths.solar.date(target) }
        }
        let dt = Calendar(identifier: .gregorian).date(byAdding: .day, value: n, to: date)!
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: dt)
        return YMD(c.year!, c.month!, c.day!)
    }
    var weekdayName: String {
        let table = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
        let yy = m < 3 ? y - 1 : y
        let w = (yy + yy / 4 - yy / 100 + yy / 400 + table[m - 1] + d) % 7
        return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][w]
    }
    static func < (a: YMD, b: YMD) -> Bool { (a.y, a.m, a.d) < (b.y, b.m, b.d) }
}

struct Cell: Decodable, Identifiable {
    let k: String, y: Int, m: Int, d: Int
    let inMonth: Bool, sub: String, kind: String, hol: String, weekend: Bool, week: Int, tip: String
    var id: String { k }
    var ymd: YMD { YMD(y, m, d) }
}
struct MonthData: Decodable {
    let title: String, year: Int, gz: String, cells: [Cell]
    // Keep the leading/trailing days of a partial week. Only trim whole following weeks.
    var displayedCells: ArraySlice<Cell> {
        guard let end = cells.lastIndex(where: \.inMonth) else { return cells[...] }
        return cells.prefix((end / 7 + 1) * 7)
    }
}
struct Chip: Decodable, Hashable { let t: String, k: String }
struct DayData: Decodable {
    let header: String, rel: String, lunar: String, size: String, gz: String
    let chips: [Chip], jq: [[String]], jqTip: String, hol: [[String]], holTip: String, yi: [String], ji: [String], extra: String
}
struct RangeData: Decodable { let a: String, b: String, years: String, span: Int, total: Int, work: Int }
struct LabelData: Decodable { let day: String, full: String, week: String, hol: String }
struct NoteMeta: Decodable { let rel: String, lunar: String }
struct YearEvent: Decodable, Hashable { let n: String, m: Int, d: Int, w: String; let main: Bool?; let off: Bool? }
struct MonthTag: Decodable, Hashable { let t: String, off: Bool }
struct YearEvents: Decodable { let gz: String, fest: [YearEvent], terms: [YearEvent], months: [MonthTag] }
struct Sign: Decodable { let n: String, span: String }
struct Horoscope: Decodable {
    struct Score: Decodable { let n: String, v: Int }
    let title: String, text: String, scores: [Score], basis: String
}
struct HolidayInfo: Decodable { let years: [Int]?; let coverage: Int; let updated: String? }

/// Runs lunar-javascript (MIT) + shim.js inside JavaScriptCore.
final class LunarEngine {
    private let ctx: JSContext
    private let api: JSValue
    private var monthCache: [String: MonthData] = [:]
    private var lastDay: (day: YMD, today: YMD, data: DayData)?
    private var yearCache: [Int: YearEvents] = [:]
    private var lastHoroscope: (sign: String, day: YMD, data: Horoscope)?
    private(set) lazy var signs: [Sign] = call("signs", []) ?? []
    private var noteMetaCache: (today: YMD, items: [YMD: NoteMeta]) = (YMD(0, 0, 0), [:])

    init() {
        ctx = JSContext()!
        ctx.exceptionHandler = { _, e in NSLog("Suishi JS error: \(e?.toString() ?? "?")") }
        for name in ["lunar.min", "shim"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "js"),
                  let src = try? String(contentsOf: url, encoding: .utf8) else { fatalError("missing \(name).js") }
            ctx.evaluateScript(src, withSourceURL: url)
        }
        api = ctx.objectForKeyedSubscript("SUISHI")
    }

    private func call<T: Decodable>(_ fn: String, _ args: [Any]) -> T? {
        guard let s = api.invokeMethod(fn, withArguments: args)?.toString(), let data = s.data(using: .utf8) else { return nil }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { NSLog("Suishi decode \(fn): \(error)"); return nil }
    }

    private func resetCaches() {
        monthCache.removeAll()
        yearCache.removeAll()
        lastDay = nil
        noteMetaCache = (YMD(0, 0, 0), [:])
    }

    func setOptions(intl: Bool, xiaonian: String) {
        let json = "{\"intl\":\(intl),\"xiaonian\":\"\(xiaonian)\"}"
        _ = api.invokeMethod("setOptions", withArguments: [json])
        resetCaches()
    }
    @discardableResult
    func setHolidayData(_ json: String) -> HolidayInfo? {
        resetCaches()
        return call("setHolidayData", [json])
    }
    func holidayCoverage() -> HolidayInfo? { call("coverage", []) }

    func month(_ y: Int, _ m: Int) -> MonthData? {
        let k = "\(y)-\(m)"
        if let c = monthCache[k] { return c }
        let r: MonthData? = call("month", [y, m])
        if let r { monthCache[k] = r }
        return r
    }
    func yearEvents(_ y: Int) -> YearEvents? {
        if let c = yearCache[y] { return c }
        let r: YearEvents? = call("yearEvents", [y])
        if let r { yearCache[y] = r }
        return r
    }
    func day(_ d: YMD) -> DayData? {
        // Browsing months or typing doesn't change the detail. Relative dates expire at midnight.
        let today = YMD.today
        if let lastDay, lastDay.day == d, lastDay.today == today { return lastDay.data }
        let data: DayData? = call("day", [d.y, d.m, d.d])
        if let data { lastDay = (d, today, data) }
        return data
    }
    func horoscope(_ sign: String, _ d: YMD) -> Horoscope? {
        if let c = lastHoroscope, c.sign == sign, c.day == d { return c.data }
        let data: Horoscope? = call("horoscope", [sign, d.y, d.m, d.d])
        if let data { lastHoroscope = (sign, d, data) }
        return data
    }
    func range(_ a: YMD, _ b: YMD) -> RangeData? { call("range", [a.y, a.m, a.d, b.y, b.m, b.d]) }
    func label(_ d: YMD) -> LabelData? { call("label", [d.y, d.m, d.d]) }
    func noteMeta(_ d: YMD) -> NoteMeta? {
        let today = YMD.today
        if noteMetaCache.today != today { noteMetaCache = (today, [:]) }
        if let c = noteMetaCache.items[d] { return c }
        let r: NoteMeta? = call("noteMeta", [d.y, d.m, d.d])
        if let r { noteMetaCache.items[d] = r }
        return r
    }
    func ganzhiYear(_ y: Int) -> String {
        api.context.evaluateScript("(function(){var l=Solar.fromYmd(\(y),7,1).getLunar();return l.getYearInGanZhi()+l.getYearShengXiao()+'年'})()")?.toString() ?? ""
    }
}
