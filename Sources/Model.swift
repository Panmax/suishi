import Foundation
import SwiftUI
import ServiceManagement

struct Note: Codable, Equatable { var t: String; var c: Int }

enum Overlay { case none, picker, notes, settings }

enum MenuBarStyle: String, CaseIterable, Identifiable {
    case icon, iconLunar, dateLunar, full
    var id: String { rawValue }
    var title: String {
        switch self {
        case .icon: return "图标"
        case .iconLunar: return "图标 + 农历"
        case .dateLunar: return "日期 + 农历"
        case .full: return "日期 + 星期 + 农历"
        }
    }
}

final class AppModel: ObservableObject {
    let engine = LunarEngine()

    // view state
    @Published var viewY: Int
    @Published var viewM: Int
    @Published var selected: YMD
    @Published var rangeEnd: YMD? = nil
    @Published var overlay: Overlay = .none
    @Published var today: YMD = .today
    @Published var notes: [String: Note] = [:]
    @Published var focusTick = 0
    @Published var holidayStatus = ""
    @Published var holidaySyncing = false
    lazy var holidaySync = HolidaySync(model: self)

    // settings
    @Published var theme: String { didSet { save("theme", theme); applyTheme() } }
    @Published var weekNo: Bool { didSet { save("weekNo", weekNo) } }
    @Published var huangli: Bool { didSet { save("huangli", huangli) } }
    @Published var intl: Bool { didSet { save("intl", intl); syncEngine() } }
    @Published var xiaonian: String { didSet { save("xiaonian", xiaonian); syncEngine() } }
    @Published var menuStyle: MenuBarStyle { didSet { save("menuStyle", menuStyle.rawValue); onMenuChange?() } }
    @Published var hotkey: Bool { didSet { save("hotkey", hotkey); onHotkeyChange?() } }
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled

    var onMenuChange: (() -> Void)?
    var onHotkeyChange: (() -> Void)?
    var hoverGrid = false

    static var defaults: UserDefaults = .standard
    private var ud: UserDefaults { Self.defaults }
    private var saveWork: DispatchWorkItem?

    static var dataDirOverride: URL?
    static var dataDir: URL {
        let u = dataDirOverride ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Suishi", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var notesURL: URL { dataDir.appendingPathComponent("notes.json") }

    init() {
        let t = YMD.today
        viewY = t.y; viewM = t.m; selected = t
        let ud = Self.defaults
        theme = ud.string(forKey: "theme") ?? "auto"
        weekNo = ud.object(forKey: "weekNo") as? Bool ?? false
        huangli = ud.object(forKey: "huangli") as? Bool ?? true
        intl = ud.object(forKey: "intl") as? Bool ?? true
        xiaonian = ud.string(forKey: "xiaonian") ?? "north"
        menuStyle = MenuBarStyle(rawValue: ud.string(forKey: "menuStyle") ?? "") ?? .iconLunar
        hotkey = ud.object(forKey: "hotkey") as? Bool ?? true
        loadNotes()
        holidaySync.loadLocal()
        syncEngine()
        applyTheme()
    }

    private func save(_ k: String, _ v: Any) { ud.set(v, forKey: k) }
    private func syncEngine() { engine.setOptions(intl: intl, xiaonian: xiaonian); objectWillChange.send() }

    func applyTheme() {
        switch theme {
        case "light": NSApp?.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp?.appearance = NSAppearance(named: .darkAqua)
        default: NSApp?.appearance = nil
        }
    }

    // MARK: navigation
    func go(months n: Int) {
        var y = viewY, m = viewM + n
        while m < 1 { m += 12; y -= 1 }
        while m > 12 { m -= 12; y += 1 }
        viewY = y; viewM = m
    }
    func go(years n: Int) { viewY = min(2099, max(1901, viewY + n)) }
    func select(_ d: YMD, shift: Bool = false) {
        if shift { rangeEnd = (d == selected) ? nil : d }
        else { selected = d; rangeEnd = nil }
        if d.y != viewY || d.m != viewM { viewY = d.y; viewM = d.m }
    }
    func move(days n: Int) { select(selected.adding(days: n)) }
    func goToday() { today = .today; select(today) }
    var isAtToday: Bool { viewY == today.y && viewM == today.m && selected == today && rangeEnd == nil }

    func refreshDay() {
        let t = YMD.today
        if t != today { today = t; objectWillChange.send(); onMenuChange?() }
    }

    // MARK: notes
    func note(_ d: YMD) -> Note? { notes[d.key] }
    func setNote(_ d: YMD, text: String? = nil, color: Int? = nil) {
        var n = notes[d.key] ?? Note(t: "", c: 0)
        if let text { n.t = text }
        if let color { n.c = color }
        if n.t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && n.c == 0 { notes[d.key] = nil } else { notes[d.key] = n }
        scheduleSave()
    }
    private func loadNotes() {
        guard let data = try? Data(contentsOf: Self.notesURL) else { return }
        if let f = try? JSONDecoder().decode(NotesFile.self, from: data) { notes = f.notes }
    }
    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.writeNotes() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }
    func writeNotes() {
        let f = NotesFile(app: "suishi", v: 1, notes: notes)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(f) { try? data.write(to: Self.notesURL, options: .atomic) }
    }
    func exportData() -> Data? {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(NotesFile(app: "suishi", v: 1, notes: notes))
    }
    func importData(_ data: Data) -> Int {
        guard let f = try? JSONDecoder().decode(NotesFile.self, from: data) else { return -1 }
        var n = 0
        for (k, v) in f.notes where YMD(key: k) != nil { notes[k] = v; n += 1 }
        writeNotes()
        return n
    }

    func toggleLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { NSLog("Suishi login item: \(error)") }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

struct NotesFile: Codable { var app: String?; var v: Int?; var notes: [String: Note] }

/// Keeps public-holiday arrangements current without app updates.
/// Data: data/holidays.json in the GitHub repo (synced daily from 国务院 notices by a GitHub Action).
final class HolidaySync {
    static let sources = [
        "https://cdn.jsdelivr.net/gh/Panmax/suishi@main/data/holidays.json",
        "https://raw.githubusercontent.com/Panmax/suishi/main/data/holidays.json",
    ]
    static var enabled = true
    unowned let model: AppModel
    private var current: (coverage: Int, updated: String) = (0, "")
    private var lastCheckKey = "holidayLastCheck"

    init(model: AppModel) { self.model = model }
    var cacheURL: URL { AppModel.dataDir.appendingPathComponent("holidays.json") }

    private static func meta(_ data: Data) -> (coverage: Int, updated: String)? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let years = o["years"] as? [String: Any], !years.isEmpty else { return nil }
        let cov = years.keys.compactMap { Int($0) }.max() ?? 0
        return (cov, o["updated"] as? String ?? "")
    }

    /// Bundled copy vs. downloaded cache — use whichever is newer.
    func loadLocal() {
        var best: (Data, (coverage: Int, updated: String))?
        for url in [Bundle.main.url(forResource: "holidays", withExtension: "json"), cacheURL].compactMap({ $0 }) {
            guard let d = try? Data(contentsOf: url), let m = Self.meta(d) else { continue }
            if best == nil || (m.coverage, m.updated) > (best!.1.coverage, best!.1.updated) { best = (d, m) }
        }
        if let b = best { apply(b.0, b.1) } else { refreshStatus() }
    }

    private func apply(_ data: Data, _ m: (coverage: Int, updated: String)) {
        guard let s = String(data: data, encoding: .utf8), let r = model.engine.setHolidayData(s), !(r.years ?? []).isEmpty else { return }
        current = m
        refreshStatus()
        model.objectWillChange.send()
    }

    func refreshStatus() {
        let cov = model.engine.holidayCoverage()?.coverage ?? 0
        let last = AppModel.defaults.object(forKey: lastCheckKey) as? Date
        let f = DateFormatter(); f.dateFormat = "M月d日 HH:mm"
        model.holidayStatus = "已收录至 \(cov) 年" + (last.map { " · \(f.string(from: $0)) 检查" } ?? "")
    }

    func check(force: Bool) {
        guard Self.enabled, !model.holidaySyncing else { return }
        if !force, let last = AppModel.defaults.object(forKey: lastCheckKey) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return }
        model.holidaySyncing = true
        fetch(0)
    }

    private func fetch(_ i: Int) {
        guard i < Self.sources.count, let url = URL(string: Self.sources[i]) else { return finish() }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("Suishi-Calendar", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let data, (resp as? HTTPURLResponse)?.statusCode == 200, let m = Self.meta(data) else { return self.fetch(i + 1) }
                AppModel.defaults.set(Date(), forKey: self.lastCheckKey)
                if (m.coverage, m.updated) > self.current {
                    try? data.write(to: self.cacheURL, options: .atomic)
                    self.apply(data, m)
                }
                self.finish()
            }
        }.resume()
    }

    private func finish() {
        model.holidaySyncing = false
        refreshStatus()
    }
}
