import Foundation
import SwiftUI
import Combine
import ServiceManagement

protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

struct Note: Codable, Equatable {
    var t: String
    var c: Int
    var u: Double? = nil          // last modified (unix time) — used to merge across Macs
    static let colorCount = 6     // 0 = none + 朱砂 藤黄 竹青 黛蓝 紫檀 (see T.marks)
    var isEmpty: Bool { t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && c == 0 }
}

enum Overlay { case none, picker, notes, settings, anniversaries, anniversaryEditor }

enum MenuBarStyle: String, CaseIterable, Identifiable {
    case icon, iconLunar, dateLunar, full
    var id: String { rawValue }
    var title: String {
        switch self {
        case .icon: return "仅图标"
        case .iconLunar: return "图标 + 农历"
        case .dateLunar: return "日期 + 农历"
        case .full: return "日期 + 星期 + 农历"
        }
    }
}

final class EditorHeaderState: ObservableObject {
    @Published private(set) var tick = 0
    private var cached: (day: YMD, text: String, summary: Checklist.Summary)?
    private var lastEmpty: Bool?
    private var lastPending: Bool?

    func summary(for day: YMD, raw: String) -> Checklist.Summary {
        if let c = cached, c.day == day, c.text == raw { return c.summary }
        let s = Checklist(raw).summary
        cached = (day, raw, s)
        return s
    }

    func recordEdit(day: YMD, raw: String, summary: Checklist.Summary, pending: Bool) {
        let prevSummary = cached?.day == day ? cached?.summary : nil
        cached = (day, raw, summary)
        let empty = raw.isEmpty
        let changed = prevSummary != summary || lastEmpty != empty || lastPending != pending
        lastEmpty = empty
        lastPending = pending
        if changed { tick &+= 1 }
    }

    func reset(day: YMD, raw: String, pending: Bool) {
        let s = (cached?.day == day && cached?.text == raw) ? cached!.summary : Checklist(raw).summary
        cached = (day, raw, s)
        lastEmpty = raw.isEmpty
        lastPending = pending
        tick &+= 1
    }
}

final class AppModel: ObservableObject {
    let engine = LunarEngine()
    let reminders: Reminders
    let anniversaries: AnniversaryStore
    @Published var anniversaryDraft: AnniversaryDraft?
    func editAnniversary(_ entry: AnniversaryEntry? = nil) {
        guard anniversaryDraft == nil else { overlay = .anniversaryEditor; return }
        anniversaryDraft = AnniversaryDraft(entry, day: selected, store: anniversaries, returnTo: overlay)
        overlay = .anniversaryEditor
    }
    func closeOverlay() {
        if let draft = anniversaryDraft {
            if draft.adjustment != nil { draft.adjustment = nil; return }
            if draft.confirmation != nil { draft.confirmation = nil; return }     // Esc answers「继续编辑」
            if draft.dirty { draft.confirmation = .discard; return }
            finishEditing()
        } else { overlay = .none }
    }
    func finishEditing(jumpTo day: YMD? = nil) {
        let back = anniversaryDraft?.returnTo ?? .none
        anniversaryDraft = nil
        overlay = day == nil ? back : .none
        if pendingReminder != nil { retryNotes() }
        else if let day { jump(to: day) }
    }
    func protectExport(_ url: URL) throws {
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        for store in [localURL, cloudFile, anniversaries.local, anniversaries.cloud] {
            let path = store.standardizedFileURL.resolvingSymlinksInPath()
            if target.path.caseInsensitiveCompare(path.path) == .orderedSame { throw CocoaError(.fileWriteFileExists) }
        }
    }
    private var editedText = Set<String>()
    private var mergedChanges = false
    func hasPendingText(_ key: String) -> Bool { editedText.contains(key) }
    @Published var reminderSettings = false
    @Published private(set) var pendingReminder: YMD?
    private var pendingAnniversary = false
    private(set) var openedAnniversary = false
    @Published private(set) var openedReminder: YMD?
    @Published private(set) var readTick = 0
    let localURL = AppModel.notesURL          // captured at init (self-tests run two models side by side)
    let cloudFile = AppModel.cloudURL

    // view state
    @Published var viewY: Int
    @Published var viewM: Int
    @Published var selected: YMD
    @Published var rangeEnd: YMD? = nil
    @Published var overlay: Overlay = .none {
        didSet { if overlay != .settings && reminderSettings { reminderSettings = false } }
    }
    @Published var today: YMD = .today
    private(set) var notes: [String: Note] = [:]
    @Published private(set) var notesRevision = 0
    let editorHeader = EditorHeaderState()
    var isUserEditingNote: () -> Bool = { false }

    struct IndexedNote: Identifiable {
        let key: String
        let day: YMD
        let note: Note
        var id: String { key }
    }
    private var cachedNoteList: (rev: Int, items: [IndexedNote]) = (-1, [])
    private var cachedNotePreviews: (rev: Int, items: [String: String]) = (-1, [:])
    var sortedVisibleNotes: [IndexedNote] {
        if cachedNoteList.rev == notesRevision { return cachedNoteList.items }
        let list: [IndexedNote] = notes.compactMap { k, v in
            guard !v.isEmpty, let d = YMD(key: k) else { return nil }
            return IndexedNote(key: k, day: d, note: v)
        }.sorted { $0.key < $1.key }
        cachedNoteList = (notesRevision, list)
        return list
    }
    func notePreview(for item: IndexedNote) -> String {
        if item.note.t.isEmpty { return "" }
        if cachedNotePreviews.rev != notesRevision { cachedNotePreviews = (notesRevision, [:]) }
        if let p = cachedNotePreviews.items[item.key] { return p }
        let p = Checklist(item.note.t).display(forReminder: false)
        cachedNotePreviews.items[item.key] = p
        return p
    }
    var visibleNoteCount: Int { notes.values.reduce(0) { $0 + ($1.isEmpty ? 0 : 1) } }

    // MARK: unfinished todo carryover
    static let carryoverLookbackDays = 7

    struct CarryoverItem: Identifiable, Equatable {
        let day: YMD
        let daysAgo: Int
        let taskIndex: Int
        let bodyText: String
        var id: String { "\(day.key)#\(taskIndex)" }
    }

    struct CarryoverGroup: Identifiable, Equatable {
        let day: YMD
        let daysAgo: Int
        let items: [CarryoverItem]
        var id: String { day.key }
        var title: String {
            switch daysAgo {
            case 1: return "昨天 · \(day.m)月\(day.d)日"
            case 2: return "前天 · \(day.m)月\(day.d)日"
            default: return "\(day.m)月\(day.d)日 \(day.weekdayName)"
            }
        }
    }

    struct CarryoverPrompt: Equatable {
        let totalOpen: Int
        let fullLabel: String
        let compactLabel: String
        let groups: [CarryoverGroup]
        var allItems: [CarryoverItem] { groups.flatMap(\.items) }
    }

    private var cachedCarryover: (today: YMD, rev: Int, prompt: CarryoverPrompt?) = (YMD(0, 0, 0), -1, nil)

    func carryoverPrompt() -> CarryoverPrompt? {
        guard notesAvailable else { return nil }
        if cachedCarryover.today == today && cachedCarryover.rev == notesRevision {
            return cachedCarryover.prompt
        }
        var groups: [CarryoverGroup] = []
        var total = 0
        for daysAgo in 1...Self.carryoverLookbackDays {
            let d = today.adding(days: -daysAgo)
            guard let raw = notes[d.key]?.t, !raw.isEmpty else { continue }
            let open = Checklist.openTasks(in: raw)
            guard !open.isEmpty else { continue }
            let items = open.map { CarryoverItem(day: d, daysAgo: daysAgo, taskIndex: $0.taskIndex, bodyText: $0.bodyText) }
            total += items.count
            groups.append(CarryoverGroup(day: d, daysAgo: daysAgo, items: items))
        }
        let prompt: CarryoverPrompt?
        if groups.isEmpty {
            prompt = nil
        } else if groups.count == 1, let g = groups.first {
            let full: String
            let compact: String
            switch g.daysAgo {
            case 1:
                full = "昨日 \(total) 项未完"
                compact = "昨 \(total) 未完"
            case 2:
                full = "前日 \(total) 项未完"
                compact = "前 \(total) 未完"
            default:
                full = "\(g.day.m)/\(g.day.d) \(total) 项未完"
                compact = "\(g.day.m)/\(g.day.d)·\(total)"
            }
            prompt = CarryoverPrompt(totalOpen: total, fullLabel: full, compactLabel: compact, groups: groups)
        } else {
            prompt = CarryoverPrompt(totalOpen: total,
                                     fullLabel: "近7日 \(total) 项未完",
                                     compactLabel: "近 \(total) 未完",
                                     groups: groups)
        }
        cachedCarryover = (today, notesRevision, prompt)
        return prompt
    }

    func isCarryoverTaskDone(day: YMD, taskIndex: Int, expectedBody: String) -> Bool? {
        guard let raw = notes[day.key]?.t else { return nil }
        let list = Checklist(raw)
        guard list.tasks.indices.contains(taskIndex),
              list.text.substring(with: list.tasks[taskIndex].body) == expectedBody else { return nil }
        return list.tasks[taskIndex].done == true
    }

    @discardableResult
    func toggleCarryoverTask(day: YMD, taskIndex: Int, expectedBody: String) -> Bool {
        guard ensureLoaded(), let cur = notes[day.key],
              let nextText = Checklist.togglingTask(in: cur.t, taskIndex: taskIndex, expectedBody: expectedBody) else { return false }
        var candidate = notes
        let now = Date().timeIntervalSince1970
        var updated = cur
        updated.t = nextText
        updated.u = max((cur.u ?? 0) + 0.001, now)
        candidate[day.key] = updated
        return commitCarryover(candidate, changedKeys: [day.key])
    }

    @discardableResult
    func moveCarryoverToToday(_ targets: [CarryoverItem]) -> Int {
        guard ensureLoaded(), !targets.isEmpty else { return 0 }
        var byDay: [YMD: [CarryoverItem]] = [:]
        for item in targets where item.day != today {
            byDay[item.day, default: []].append(item)
        }
        guard !byDay.isEmpty else { return 0 }
        var candidate = notes
        let now = Date().timeIntervalSince1970
        var changedKeys = Set<String>()
        var matchedIDs = Set<String>()
        for (sourceDay, items) in byDay {
            guard let cur = candidate[sourceDay.key] else { continue }
            let indices = Set(items.map(\.taskIndex))
            var expected: [Int: String] = [:]
            for item in items { expected[item.taskIndex] = item.bodyText }
            let list = Checklist(cur.t)
            for item in items {
                if list.tasks.indices.contains(item.taskIndex),
                   list.tasks[item.taskIndex].done == false,
                   list.text.substring(with: list.tasks[item.taskIndex].body) == item.bodyText,
                   !item.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    matchedIDs.insert(item.id)
                }
            }
            let (remaining, removed) = Checklist.removingTasks(in: cur.t, indices: indices, expectedBodies: expected)
            guard !removed.isEmpty else { continue }
            var updated = cur
            updated.t = remaining
            updated.u = max((cur.u ?? 0) + 0.001, now)
            candidate[sourceDay.key] = updated
            changedKeys.insert(sourceDay.key)
        }
        var seen = Set<String>()
        var orderedBodies: [String] = []
        for item in targets where matchedIDs.contains(item.id) && seen.insert(item.id).inserted {
            orderedBodies.append(item.bodyText)
        }
        guard !orderedBodies.isEmpty else { return 0 }
        let todayPrev = candidate[today.key] ?? Note(t: "", c: 0)
        var updatedToday = todayPrev
        updatedToday.t = Checklist.appendingOpenTasks(to: todayPrev.t, bodies: orderedBodies)
        updatedToday.u = max((todayPrev.u ?? 0) + 0.001, now)
        candidate[today.key] = updatedToday
        changedKeys.insert(today.key)
        guard commitCarryover(candidate, changedKeys: changedKeys) else { return 0 }
        return orderedBodies.count
    }

    private func commitCarryover(_ candidate: [String: Note], changedKeys: Set<String>) -> Bool {
        let allEdits: Set<String>? = mergedChanges ? nil : editedText.union(changedKeys)
        do {
            try persist(candidate, edits: allEdits)
            notes = candidate
            cachedCarryover.rev = -1
            notesRevision &+= 1
            syncEditorHeader()
            if icloud {
                localGen += 1
                cloudSync()
            }
            return true
        } catch CocoaError.fileWriteFileExists {
            localIssue = .changed
        } catch {
            localIssue = .write
        }
        return false
    }
    enum LocalIssue: String {
        case unreadable = "无法读取本机记录，已暂停编辑"
        case corrupt = "无法解析记录，原文件已保留"
        case newer = "记录版本较新，请升级岁时"
        case write = "修改未保存，请检查磁盘和权限"
        case changed = "原文件已变化，修改未保存"
    }
    @Published private(set) var localIssue: LocalIssue?
    var notesAvailable: Bool { localIssue == nil || localIssue == .write || localIssue == .changed }
    private(set) var needsSave = false
    private var savedData: Data?     // last known good bytes, nil for a new store
    @Published var focusTick = 0
    let toggleChecklist = PassthroughSubject<Void, Never>()
    let checkLine = PassthroughSubject<Void, Never>()
    let focusSearch = PassthroughSubject<Void, Never>()
    var popoverOpen = false      // its own keys (Esc, arrows, Return) must not reach the calendar behind it
    let undoChecklist = PassthroughSubject<Bool, Never>()
    @Published var holidayStatus = ""
    @Published var holidayIssue: String?
    @Published var holidaySyncing = false
    lazy var holidaySync = HolidaySync(model: self)

    // settings
    @Published var theme: String { didSet { save("theme", theme); applyTheme() } }
    @Published var paletteID: String { didSet { save("palette", paletteID); T.palette = Palette.named(paletteID); objectWillChange.send() } }
    @Published var weekNo: Bool { didSet { save("weekNo", weekNo) } }
    @Published var huangli: Bool { didSet { save("huangli", huangli) } }
    /// 星座运势 for this sign (as named in shim.js). Empty = not shown.
    @Published var sign: String { didSet { save("sign", sign) } }
    @Published var horoscopeOpen = false
    @Published var intl: Bool { didSet { save("intl", intl); syncEngine() } }
    @Published var xiaonian: String { didSet { save("xiaonian", xiaonian); syncEngine() } }
    @Published var menuStyle: MenuBarStyle { didSet { save("menuStyle", menuStyle.rawValue); onMenuChange?() } }
    @Published var hotkey: Bool { didSet { save("hotkey", hotkey); onHotkeyChange?() } }
    @Published var hotkeyFailed = false
    @Published private(set) var showInDock: Bool
    @Published var dockFailed = false

    func setDockVisible(_ visible: Bool) {
        guard NSApp.setActivationPolicy(visible ? .regular : .accessory) else {
            showInDock = NSApp.activationPolicy() == .regular
            dockFailed = true
            return
        }
        dockFailed = false
        showInDock = visible
        save("showInDock", visible)
    }

    /// First run: the panel opens by itself once and the footer says where the app lives.
    @Published var welcome: Bool
    @Published var icloud: Bool = false
    @Published var panelW: CGFloat = PANEL_W
    @Published var panelH: CGFloat = PANEL_H
    /// Largest panel the current screen can show; the saved size is kept but displayed no larger than this.
    @Published var screenLimit = CGSize(width: CGFloat.infinity, height: .infinity)
    var shownW: CGFloat { min(panelW, screenLimit.width) }
    var shownH: CGFloat { min(panelH, screenLimit.height) }
    /// Fixed for a given panel size. Never animate the detail card as the number of weeks changes.
    var monthHeight: CGFloat { min(348, max(246, (246 * shownW / PANEL_W).rounded())) }
    @Published var syncStatus = ""
    /// Set when the panel is shown; month changes in the first moment (the jump back to today) are not animated.
    var shownAt = Date.distantPast
    var panelSettled: Bool { Date().timeIntervalSince(shownAt) > 0.3 }
    private var loginItem: LoginItemService?
    @Published private(set) var loginStatus: SMAppService.Status?
    @Published private(set) var loginFailed = false
    var launchAtLogin: Bool { loginStatus == .enabled }
    var canToggleLogin: Bool { loginStatus != nil && loginStatus != .requiresApproval }

    var onMenuChange: (() -> Void)?
    var onHotkeyChange: (() -> Void)?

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
    static var cloudRootOverride: URL?
    /// iCloud Drive root (no entitlement needed — it's a regular folder synced by the system)
    static var cloudRoot: URL {
        cloudRootOverride ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }
    static var cloudAvailable: Bool { FileManager.default.fileExists(atPath: cloudRoot.path) }
    static var cloudDir: URL { cloudRoot.appendingPathComponent("岁时", isDirectory: true) }
    static var cloudURL: URL { cloudDir.appendingPathComponent("notes.json") }

    init() {
        let t = YMD.today
        viewY = t.y; viewM = t.m; selected = t
        let ud = Self.defaults
        reminders = Reminders(defaults: ud)
        anniversaries = AnniversaryStore(local: Self.dataDir.appendingPathComponent("anniversaries.json"),
                                         cloud: Self.cloudDir.appendingPathComponent("anniversaries.json"), defaults: ud)
        theme = ud.string(forKey: "theme") ?? "auto"
        paletteID = ud.string(forKey: "palette") ?? "xuan"
        T.palette = Palette.named(ud.string(forKey: "palette") ?? "xuan")
        weekNo = ud.object(forKey: "weekNo") as? Bool ?? false
        huangli = ud.object(forKey: "huangli") as? Bool ?? true
        sign = ud.string(forKey: "sign") ?? ""
        intl = ud.object(forKey: "intl") as? Bool ?? true
        xiaonian = ud.string(forKey: "xiaonian") ?? "north"
        // Older releases never persisted their default. Pin the new default before
        // setting panelPresetsMigrated so it survives every subsequent launch.
        let returning = ud.bool(forKey: "panelPresetsMigrated") || ud.bool(forKey: "welcomed")
        let style = MenuBarStyle(rawValue: ud.string(forKey: "menuStyle") ?? "") ?? (returning ? .iconLunar : .icon)
        menuStyle = style
        if !returning { ud.set(style.rawValue, forKey: "menuStyle") }
        showInDock = ud.bool(forKey: "showInDock")
        hotkey = ud.object(forKey: "hotkey") as? Bool ?? true
        welcome = !ud.bool(forKey: "welcomed")
        loadNotes()
        icloud = ud.bool(forKey: "icloud") && Self.cloudAvailable
        if var w = ud.object(forKey: "panelW") as? Double, var h = ud.object(forKey: "panelH") as? Double {
            // once only: dragging to exactly an old preset size later must stick
            if !ud.bool(forKey: "panelPresetsMigrated"), let n = PANEL_OLD_PRESETS.first(where: { $0.old == CGSize(width: w, height: h) })?.new {
                w = n.width; h = n.height
                ud.set(w, forKey: "panelW"); ud.set(h, forKey: "panelH")
            }
            panelW = min(PANEL_MAX.width, max(PANEL_MIN.width, w)); panelH = min(PANEL_MAX.height, max(PANEL_MIN.height, h))
        }
        ud.set(true, forKey: "panelPresetsMigrated")
        anniversaries.onStatus = { [weak self] in self?.objectWillChange.send() }
        anniversaries.onChange = { [weak self] ask in
            guard let self else { return }
            self.objectWillChange.send()
            self.reminders.anniversariesChanged(self.anniversaries.alarms, requestPermission: ask)
            if self.icloud { self.anniversaries.sync() }
        }
        reminders.anniversariesChanged(anniversaries.alarms, requestPermission: false)
        anniversaries.cloudEnabled = icloud
        if icloud { cloudSync() }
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
    private var hiddenAt: ContinuousClock.Instant?

    func panelDidHide(at now: ContinuousClock.Instant = .now) { hiddenAt = now }

    // Only count time actually hidden. ContinuousClock includes system sleep.
    func preparePanel(at now: ContinuousClock.Instant = .now, settings: Bool = false,
                      reminder: YMD? = nil, anniversary: Bool = false) {
        let expired = hiddenAt.map { $0.duration(to: now) >= .seconds(30) } ?? false
        hiddenAt = nil
        refreshDay()
        if let reminder {
            dismissWelcome()
            openReminder(reminder, anniversary: anniversary)
            return
        }
        let restoring = needsSave || pendingReminder != nil
        retryNotes()
        guard !restoring, anniversaryDraft?.protectOnReopen != true else { return }
        if settings || expired {
            if anniversaryDraft != nil { anniversaryDraft = nil }
            let destination: Overlay = settings ? .settings : .none
            if overlay != destination { overlay = destination }
            if !settings && (!isAtToday || openedReminder != nil) { select(today) }
        }
    }

    func go(months n: Int) {
        var y = viewY, m = viewM + n
        while m < 1 { m += 12; y -= 1 }
        while m > 12 { m -= 12; y += 1 }
        guard YMD.range.contains(y) else { return }
        if viewY != y { viewY = y }
        if viewM != m { viewM = m }
    }
    func go(years n: Int) { viewY = min(YMD.range.upperBound, max(YMD.range.lowerBound, viewY + n)) }
    func select(_ d: YMD, shift: Bool = false) {
        guard d.isValid else { return }
        if pendingReminder != nil { pendingReminder = nil }
        if openedReminder != nil { openedReminder = nil }
        if reminders.hint != nil && d != selected { reminders.dismissHint() }
        if shift { rangeEnd = (d == selected) ? nil : d }
        else {
            if selected != d {
                selected = d
                syncEditorHeader()
            }
            if rangeEnd != nil { rangeEnd = nil }
        }
        if viewY != d.y { viewY = d.y }
        if viewM != d.m { viewM = d.m }
    }
    func finishRange() {
        guard rangeEnd != nil else { return }
        rangeEnd = nil
        if viewY != selected.y { viewY = selected.y }
        if viewM != selected.m { viewM = selected.m }
    }
    func resizePanel(to s: CGSize) {
        let w = min(PANEL_MAX.width, screenLimit.width, max(PANEL_MIN.width, s.width)).rounded()
        let h = min(PANEL_MAX.height, screenLimit.height, max(PANEL_MIN.height, s.height)).rounded()
        if w != panelW { panelW = w }
        if h != panelH { panelH = h }
    }
    func dismissWelcome() { guard welcome else { return }; welcome = false; ud.set(true, forKey: "welcomed") }
    func savePanelSize() { ud.set(Double(panelW), forKey: "panelW"); ud.set(Double(panelH), forKey: "panelH") }
    /// After turning to another month, the first step lands on the visible page instead of jumping back.
    func move(days n: Int) {
        if selected.y == viewY && selected.m == viewM { select(selected.adding(days: n)) }
        else { select(YMD(viewY, viewM, min(selected.d, YMD.daysIn(viewY, viewM)))) }
    }
    func jump(to d: YMD) { overlay = .none; select(d) }
    func goToday() { refreshDay(); select(today) }
    var isAtToday: Bool { viewY == today.y && viewM == today.m && selected == today && rangeEnd == nil }

    func refreshDay() {
        let t = YMD.today
        guard t != today else { return }
        let followToday = isAtToday && overlay == .none && !needsSave &&
            anniversaryDraft?.protectOnReopen != true && !isUserEditingNote()
        today = t
        if followToday { select(t) }
        onMenuChange?()
        reminders.refresh()
    }

    private func syncEditorHeader() {
        let key = selected.key
        editorHeader.reset(day: selected, raw: notes[key]?.t ?? "", pending: editedText.contains(key))
    }

    // MARK: notes
    // Deleted notes stay as empty "tombstones" (with a timestamp) so deletions also sync between Macs.
    var visibleNotes: [String: Note] { notes.filter { !$0.value.isEmpty } }
    func note(_ d: YMD) -> Note? { note(forKey: d.key) }
    func note(forKey key: String) -> Note? { notes[key].flatMap { $0.isEmpty ? nil : $0 } }
    func setNote(_ d: YMD, text: String? = nil, color: Int? = nil,
                 summary: Checklist.Summary? = nil, fromEditor: Bool = false) {
        guard ensureLoaded() else { return }
        let key = d.key, previous = notes[key] ?? Note(t: "", c: 0)
        var n = previous
        if let text { n.t = text }
        if let color { n.c = color }
        guard n != previous else { return }
        if previous.t != n.t {
            editedText.insert(key)
            cachedCarryover.rev = -1
        }
        n.u = Date().timeIntervalSince1970
        needsSave = true
        notes[key] = n
        if fromEditor && d == selected {
            let s = summary ?? Checklist(n.t).summary
            editorHeader.recordEdit(day: d, raw: n.t, summary: s, pending: editedText.contains(key))
            if previous.isEmpty != n.isEmpty || previous.c != n.c || overlay != .none {
                notesRevision &+= 1
            }
        } else {
            notesRevision &+= 1
            if d == selected { syncEditorHeader() }
        }
        scheduleSave()
    }
    /// A missing file is a new library only on the initial read. Never turn a failed read into an empty save.
    private func readLocal() throws -> Data? {
        do { return try Data(contentsOf: localURL) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    private func loadNotes() {
        do {
            guard let data = try readLocal() else {
                syncEditorHeader()
                if localIssue == nil { reminders.committed([:]) }
                return
            }
            let file = try JSONDecoder().decode(NotesFile.self, from: data)
            guard (file.v ?? 0) <= NotesFile.version else { localIssue = .newer; return }
            savedData = data
            notes = Self.sanitize(file.notes)
            localIssue = nil
            notesRevision &+= 1
            syncEditorHeader()
            reminders.committed(notes)
        } catch is DecodingError {
            localIssue = .corrupt
        } catch {
            localIssue = .unreadable
        }
    }

    private func ensureLoaded() -> Bool {
        if !notesAvailable { loadNotes() }
        return notesAvailable
    }

    func openReminder(_ day: YMD, anniversary: Bool = false) {
        guard day.isValid else { return }
        pendingReminder = day
        pendingAnniversary = anniversary
        guard anniversaryDraft?.protectOnReopen != true else { return }
        if anniversaryDraft != nil { anniversaryDraft = nil }
        overlay = .none
        retryNotes()
    }

    func retryNotes() {
        let viewingEvent = pendingReminder != nil && pendingAnniversary
        guard (ensureLoaded() || viewingEvent), savePending() else { return }
        if let target = pendingReminder, anniversaryDraft == nil {
            pendingReminder = nil
            jump(to: target)
            openedAnniversary = viewingEvent
            openedReminder = target
            readTick += 1
        }
        cloudSync()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.writeNotes() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }
    /// Drops entries the UI cannot show: impossible dates, non-canonical keys ("2027-2-5" → "2027-02-05"),
    /// colour indexes out of range. Applied to everything read from disk, iCloud or an import.
    static func sanitize(_ notes: [String: Note]) -> [String: Note] {
        var out: [String: Note] = [:]
        for (k, n) in notes {
            guard let d = YMD(key: k) else { continue }
            var n = n
            n.c = min(max(n.c, 0), Note.colorCount - 1)
            if let cur = out[d.key], (cur.u ?? 0) >= (n.u ?? 0) { continue }
            out[d.key] = n
        }
        return out
    }
    /// What actually gets written: tombstones are forgotten after 180 days.
    static func pruned(_ notes: [String: Note]) -> [String: Note] {
        let cutoff = Date().timeIntervalSince1970 - 180 * 86400
        return notes.filter { !$0.value.isEmpty || ($0.value.u ?? 0) > cutoff }
    }
    static func encode(_ notes: [String: Note]) -> Data? {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(NotesFile(app: "suishi", v: NotesFile.version, notes: pruned(notes)))
    }
    /// Per-day merge: the newer edit wins; equal timestamps keep `a`.
    /// Two notes without timestamps (saved by 1.0.x) can't be ordered, so their texts are combined instead of one being dropped.
    static func merge(_ a: [String: Note], _ b: [String: Note]) -> [String: Note] {
        var out = a
        for (k, v) in b {
            guard let cur = out[k] else { out[k] = v; continue }
            if cur == v { continue }
            if cur.u == nil && v.u == nil { out[k] = combineLegacy(cur, v) }
            else if (v.u ?? 0) > (cur.u ?? 0) { out[k] = v }
        }
        return out
    }
    static func combineLegacy(_ a: Note, _ b: Note) -> Note {
        let ta = a.t.trimmingCharacters(in: .whitespacesAndNewlines), tb = b.t.trimmingCharacters(in: .whitespacesAndNewlines)
        let t: String
        if tb.isEmpty || ta.contains(tb) { t = a.t }
        else if ta.isEmpty || tb.contains(ta) { t = b.t }
        else { t = a.t + "\n\n" + b.t }
        return Note(t: t, c: a.c != 0 ? a.c : b.c, u: Date().timeIntervalSince1970)
    }
    /// One gate for autosave, import, cloud merges, hide and quit. A failed write keeps its dirty flag.
    private func persist(_ candidate: [String: Note], edits: Set<String>? = nil) throws {
        guard notesAvailable, let data = Self.encode(candidate) else { throw CocoaError(.fileWriteUnknown) }
        guard try readLocal() == savedData else { throw CocoaError(.fileWriteFileExists) }
        try data.write(to: localURL, options: .atomic)
        savedData = data
        saveWork?.cancel()
        saveWork = nil
        needsSave = false
        if localIssue != nil { localIssue = nil }
        let hadEdits = !editedText.isEmpty
        reminders.committed(candidate, edits: edits)
        editedText.removeAll()
        mergedChanges = false
        if hadEdits {
            notesRevision &+= 1
            syncEditorHeader()
        }
    }

    private func savePending(push: Bool = true) -> Bool {
        guard needsSave else { return true }
        do {
            try persist(notes, edits: mergedChanges ? nil : editedText)
            if icloud && push { localGen += 1 }
            return true
        } catch CocoaError.fileWriteFileExists {
            localIssue = .changed
        } catch {
            localIssue = .write
        }
        return false
    }

    @discardableResult
    func writeNotes() -> Bool {
        guard needsSave else { return true }
        guard savePending() else { return false }
        cloudSync()
        return true
    }
    func exportData() -> Data? { notesAvailable ? Self.encode(visibleNotes) : nil }

    /// An export omits deletion markers and must never replace the live store.
    func exportNotes(to url: URL) throws {
        try protectExport(url)
        guard let data = exportData() else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }

    enum ImportError: Int, Error { case invalid = -1, write = -2, newer = -3 }
    enum ImportMode { case keepNewer, overwrite }
    struct ImportInspection { let total: Int; let conflicts: Int }

    private func decodeImport(_ data: Data) -> Result<[String: Note], ImportError> {
        guard let f = try? JSONDecoder().decode(NotesFile.self, from: data) else { return .failure(.invalid) }
        if let app = f.app, app != "suishi" { return .failure(.invalid) }
        guard (f.v ?? 0) <= NotesFile.version else { return .failure(.newer) }
        guard ensureLoaded() else { return .failure(.write) }
        return .success(Self.sanitize(f.notes).filter { !$0.value.isEmpty })
    }

    func inspectImport(_ data: Data) -> Result<ImportInspection, ImportError> {
        switch decodeImport(data) {
        case .failure(let e): return .failure(e)
        case .success(let incoming):
            var conflicts = 0
            for (k, inc) in incoming {
                if let cur = note(forKey: k), (cur.t != inc.t || cur.c != inc.c) { conflicts += 1 }
            }
            return .success(ImportInspection(total: incoming.count, conflicts: conflicts))
        }
    }

    func importData(_ data: Data, mode: ImportMode = .overwrite) -> Int {
        let incoming: [String: Note]
        switch decodeImport(data) {
        case .failure(let e): return e.rawValue
        case .success(let parsed): incoming = parsed
        }
        guard !incoming.isEmpty else { return 0 }
        var candidate = notes
        var n = 0
        let now = Date().timeIntervalSince1970
        for (k, inc) in incoming {
            switch mode {
            case .overwrite:
                if let cur = note(forKey: k), cur.t == inc.t && cur.c == inc.c { continue }
                var v = inc
                v.u = max(inc.u ?? 0, (candidate[k]?.u ?? 0) + 0.001, now)
                candidate[k] = v
                n += 1
            case .keepNewer:
                if let cur = note(forKey: k) {
                    if cur.t == inc.t && cur.c == inc.c { continue }
                    if cur.u == nil && inc.u == nil {
                        let combined = Self.combineLegacy(cur, inc)
                        if combined.t != cur.t || combined.c != cur.c { candidate[k] = combined; n += 1 }
                    } else if (inc.u ?? 0) > (cur.u ?? 0) {
                        var v = inc
                        v.u = max(inc.u ?? 0, (cur.u ?? 0) + 0.001)
                        candidate[k] = v
                        n += 1
                    }
                } else {
                    var v = inc
                    v.u = max(inc.u ?? 0, (candidate[k]?.u ?? 0) + 0.001, now)
                    candidate[k] = v
                    n += 1
                }
            }
        }
        guard n > 0 else { return 0 }
        do { try persist(candidate) }
        catch { return ImportError.write.rawValue }
        notes = candidate
        notesRevision &+= 1
        syncEditorHeader()
        if icloud { localGen += 1; cloudSync() }
        return n
    }

    // MARK: iCloud Drive sync
    private let cloudQueue = DispatchQueue(label: "suishi.cloud")
    private var cloudSeen: Date?          // modification date of the cloud file we last merged
    private var cloudTimer: Timer?
    private var cloudBusy = false
    private var localGen = 0, syncedGen = 0   // differ while local edits haven't reached the cloud file

    func setICloud(_ on: Bool) {
        guard on != icloud else { return }
        if on && !Self.cloudAvailable {
            syncStatus = "没有找到 iCloud 云盘：请在 系统设置 → Apple 账户 → iCloud 中打开 iCloud 云盘"
            return
        }
        icloud = on
        anniversaries.cloudEnabled = on
        ud.set(on, forKey: "icloud")
        cloudTimer?.invalidate(); cloudTimer = nil
        cloudSeen = nil
        if on { localGen += 1; cloudSync(force: true) } else { syncStatus = "" }
    }

    /// Merge with the cloud file off the main thread. Polls every 5 s; cheap when nothing changed on either side.
    func cloudSync(force: Bool = false) {
        guard icloud else { return }
        anniversaries.sync(force: force)
        if cloudTimer == nil {
            cloudTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.cloudSync() }
        }
        guard notesAvailable, !needsSave, !cloudBusy else { return }          // the running pass re-checks `localGen` when it finishes
        let url = cloudFile, local = notes, gen = localGen, seen = cloudSeen, dirty = localGen != syncedGen
        cloudBusy = true
        cloudQueue.async { [weak self] in
            let mdate = Self.cloudModified(url)
            if !force, !dirty, mdate != nil, mdate == seen {          // nothing new on either side
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.cloudBusy = false
                    if self.localGen != gen { self.cloudSync() }
                }
                return
            }
            let r = Self.exchange(local: local, url: url)
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudBusy = false
                guard self.applyExchange(r, gen: gen) else { return }
                if self.localGen != self.syncedGen { self.cloudSync() }
            }
        }
    }

    @discardableResult
    func applyExchange(_ r: Exchange, gen: Int) -> Bool {
        // An earlier request can finish after an edit or a failed save. Retry from disk after it commits.
        guard icloud, notesAvailable, !needsSave else { return false }
        let merged = Self.merge(notes, r.notes)
        if merged != notes {
            needsSave = true
            notes = merged
            mergedChanges = true
            notesRevision &+= 1
            syncEditorHeader()
            guard savePending(push: merged != r.notes) else { return false }
        }
        if let e = r.error { syncStatus = e; return false }       // cloudSeen/syncedGen untouched → retried on the next tick
        cloudSeen = r.mdate
        syncedGen = max(syncedGen, gen)
        if !needsSave && syncedGen == localGen { cloudStatus() }
        return true
    }

    /// Synchronous merge with the cloud file — used by the self-test.
    func syncNowBlocking() {
        guard notesAvailable, savePending(), icloud else { return }
        let gen = localGen
        let result = cloudQueue.sync { Self.exchange(local: notes, url: cloudFile) }
        applyExchange(result, gen: gen)
    }

    var hasActiveCloudSync: Bool {
        cloudBusy || anniversaries.hasPendingCloudSync || (icloud && notesAvailable && localGen != syncedGen)
    }

    /// On quit: save locally at once; give the iCloud merge (notes + anniversaries) at most two seconds so quitting never hangs.
    @discardableResult
    func flushOnQuit() -> Bool {
        guard savePending() else { return false }
        guard icloud else { return true }
        let group = DispatchGroup()
        if notesAvailable && localGen != syncedGen {
            let local = notes, url = cloudFile
            group.enter()
            cloudQueue.async { _ = Self.exchange(local: local, url: url); group.leave() }
        }
        anniversaries.enqueueFlush(into: group)
        _ = group.wait(timeout: .now() + 2)
        return true
    }

    struct Exchange { var notes: [String: Note]; var error: String?; var mdate: Date? = nil }
    enum CloudRead { case missing, ok([String: Note], [NSFileVersion]), failed(String) }

    static func cloudModified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// Read the cloud file, merge it with `local`, write the result back if it differs.
    /// Never writes over a cloud file it could not read. Blocking: call off the main thread (or from the self-test).
    static func exchange(local: [String: Note], url: URL) -> Exchange {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        guard fm.fileExists(atPath: dir.deletingLastPathComponent().path) else {     // iCloud Drive switched off
            return Exchange(notes: local, error: "iCloud 云盘当前不可用，记录只保存在本机")
        }
        if !fm.fileExists(atPath: dir.path) { try? fm.createDirectory(at: dir, withIntermediateDirectories: false) }
        let merged: [String: Note], remote: [String: Note]?, conflicts: [NSFileVersion]
        switch readCloud(url) {
        case .failed(let msg): return Exchange(notes: local, error: msg)
        case .missing:
            if local.isEmpty { return Exchange(notes: local, error: nil) }
            merged = local; remote = nil; conflicts = []
        case .ok(let r, let c):
            merged = merge(local, r); remote = r; conflicts = c
        }
        if pruned(merged) != remote || !conflicts.isEmpty, let data = encode(merged) {
            if let e = writeCloud(data, to: url, resolving: conflicts) { return Exchange(notes: merged, error: e) }
        }
        return Exchange(notes: merged, error: nil, mdate: cloudModified(url))
    }

    static func readCloud(_ url: URL) -> CloudRead {
        let fm = FileManager.default
        let placeholder = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        let exists = fm.fileExists(atPath: url.path)
        let status = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus
        if fm.fileExists(atPath: placeholder.path) || (exists && status == .notDownloaded) {
            try? fm.startDownloadingUbiquitousItem(at: url)
            return .failed("正在从 iCloud 云盘下载记录，下载完成后自动合并")
        }
        guard exists else { return .missing }
        var result: CloudRead = .failed("无法读取 iCloud 云盘中的记录")
        var err: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &err) { u in
            do {
                let f = try JSONDecoder().decode(NotesFile.self, from: Data(contentsOf: u))
                if (f.v ?? 0) > NotesFile.version {
                    result = .failed("iCloud 中的记录来自更新版本的岁时，请升级后再同步"); return
                }
                var notes = sanitize(f.notes)
                // Edits from two Macs that iCloud couldn't reconcile: fold every readable conflict copy in.
                var folded: [NSFileVersion] = []
                for v in NSFileVersion.unresolvedConflictVersionsOfItem(at: u) ?? [] {
                    let cf = try JSONDecoder().decode(NotesFile.self, from: Data(contentsOf: v.url))
                    guard (cf.v ?? 0) <= NotesFile.version else {
                        result = .failed("iCloud 冲突副本来自更新版本的岁时，请升级后再同步"); return
                    }
                    notes = merge(notes, sanitize(cf.notes)); folded.append(v)
                }
                result = .ok(notes, folded)
            } catch {
                result = .failed("iCloud 中的记录文件无法解析，已暂停同步以免覆盖（\(error.localizedDescription)）")
            }
        }
        if let err { return .failed("读取 iCloud 云盘失败：\(err.localizedDescription)") }
        return result
    }

    /// Coordinated write. Returns an error message on failure.
    static func writeCloud(_ data: Data, to url: URL, resolving conflicts: [NSFileVersion]) -> String? {
        var err: NSError?
        var writeErr: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &err) { u in
            do {
                try data.write(to: u, options: .atomic)
                if !conflicts.isEmpty {
                    conflicts.forEach { $0.isResolved = true }
                    try? NSFileVersion.removeOtherVersionsOfItem(at: u)
                }
            } catch { writeErr = error }
        }
        let e: Error? = err ?? writeErr
        return e.map { "写入 iCloud 云盘失败，稍后自动重试（\($0.localizedDescription)）" }
    }

    private func cloudStatus() {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        syncStatus = "iCloud 云盘 / 岁时 / notes.json · \(f.string(from: Date())) 已同步"
    }

    // Even a status query can redirect an existing macOS login item to the calling bundle.
    // Models for screenshots and tests must have no service, including when rendering Settings.
    func connectLoginItem(_ service: LoginItemService) {
        loginItem = service
        refreshLoginItem()
    }

    func refreshLoginItem() {
        guard let status = loginItem?.status else { return }
        if status != loginStatus {
            loginStatus = status
            if status == .enabled || status == .requiresApproval { loginFailed = false }
        }
    }

    func toggleLaunchAtLogin(_ on: Bool) {
        guard canToggleLogin, let loginItem else { return }
        do {
            if on { try loginItem.register() } else { try loginItem.unregister() }
            loginFailed = false
        } catch {
            loginFailed = true
            NSLog("Suishi login item: \(error)")
        }
        refreshLoginItem()
    }
}

struct NotesFile: Codable {
    static let version = 2
    var app: String?; var v: Int?; var notes: [String: Note]
}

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
    private var currentData: Data?
    private var lastCheckKey = "holidayLastCheck"
    private var manualCheck = false

    init(model: AppModel) { self.model = model }
    var cacheURL: URL { AppModel.dataDir.appendingPathComponent("holidays.json") }

    private static func meta(_ data: Data) -> (coverage: Int, updated: String)? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let years = o["years"] as? [String: Any], !years.isEmpty else { return nil }
        let cov = years.keys.compactMap { Int($0) }.max() ?? 0
        return (cov, o["updated"] as? String ?? "")
    }

    /// Bundled copy vs. downloaded cache — use whichever is newer.
    /// Bundled copy vs. downloaded cache — use the newest one the engine accepts.
    func loadLocal() {
        var cands: [(url: URL, data: Data, meta: (coverage: Int, updated: String))] = []
        for url in [Bundle.main.url(forResource: "holidays", withExtension: "json"), cacheURL].compactMap({ $0 }) {
            guard let d = try? Data(contentsOf: url), let m = Self.meta(d) else { continue }
            cands.append((url, d, m))
        }
        cands.sort { ($0.meta.coverage, $0.meta.updated) > ($1.meta.coverage, $1.meta.updated) }
        for c in cands {
            if apply(c.data, c.meta) { return }
            if c.url == cacheURL { try? FileManager.default.removeItem(at: cacheURL) }    // bad download: forget it
        }
        refreshStatus()
    }

    @discardableResult
    private func apply(_ data: Data, _ m: (coverage: Int, updated: String)) -> Bool {
        guard let s = String(data: data, encoding: .utf8), let r = model.engine.setHolidayData(s), !(r.years ?? []).isEmpty else {
            // rejected: put back whatever was active before (or just the built-in data)
            model.engine.setHolidayData(currentData.flatMap { String(data: $0, encoding: .utf8) } ?? "{\"years\":{}}")
            return false
        }
        current = m; currentData = data
        refreshStatus()
        model.objectWillChange.send()
        return true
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
        manualCheck = force
        if force { model.holidayIssue = nil }
        model.holidaySyncing = true
        fetch(0)
    }

    private func fetch(_ i: Int) {
        guard i < Self.sources.count, let url = URL(string: Self.sources[i]) else {
            if manualCheck { model.holidayIssue = "暂时无法连接节假日更新源，当前使用本机数据" }
            return finish()
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        req.setValue("Suishi-Calendar", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let data, (resp as? HTTPURLResponse)?.statusCode == 200, let m = Self.meta(data) else { return self.fetch(i + 1) }
                self.model.holidayIssue = nil
                AppModel.defaults.set(Date(), forKey: self.lastCheckKey)
                if (m.coverage, m.updated) > self.current, self.apply(data, m) {
                    try? data.write(to: self.cacheURL, options: .atomic)      // cache only data the engine accepted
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
