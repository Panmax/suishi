import Foundation
import Combine
import UserNotifications

/// Only the running app connects this adapter. Snapshots and tests never ask for permission.
@MainActor protocol ReminderCenter {
    func permission() async -> UNAuthorizationStatus
    func authorize() async throws -> Bool
    func pending() async -> [UNNotificationRequest]
    func delivered() async -> [UNNotificationRequest]
    func add(_ request: UNNotificationRequest) async throws
    func cancel(_ ids: [String])
    func clear(_ ids: [String])
}

struct MacReminderCenter: ReminderCenter {
    let center: UNUserNotificationCenter
    func permission() async -> UNAuthorizationStatus { await center.notificationSettings().authorizationStatus }
    func authorize() async throws -> Bool { try await center.requestAuthorization(options: [.alert]) }
    func pending() async -> [UNNotificationRequest] { await center.pendingNotificationRequests() }
    func delivered() async -> [UNNotificationRequest] { await center.deliveredNotifications().map(\.request) }
    func add(_ request: UNNotificationRequest) async throws { try await center.add(request) }
    func cancel(_ ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }
    func clear(_ ids: [String]) { center.removeDeliveredNotifications(withIdentifiers: ids) }
}

enum Reminder {
    static let prefix = "suishi.note."
    static let privateBody = "点按查看当天记录"
    static func day(_ id: String) -> YMD? {
        guard id.hasPrefix(prefix), let d = YMD(key: String(id.dropFirst(prefix.count))),
              id == prefix + d.key else { return nil }
        return d
    }

    static func preview(_ text: String) -> String {
        let lines = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var it = lines.makeIterator()
        guard let line = it.next() else { return privateBody }
        let part = line.prefix(26)
        return String(part) + (part.endIndex != line.endIndex || it.next() != nil ? "…" : "")
    }

    static func fire(_ day: YMD, minutes: Int) -> Date? {
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0,
                                       of: day.date, matchingPolicy: .nextTime, repeatedTimePolicy: .first),
              calendar.isDate(date, inSameDayAs: day.date) else { return nil }
        return date
    }

    static func request(day: YMD, date: Date, previewText: String?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "\(day.m) 月 \(day.d) 日的备忘"
        content.body = previewText.map(preview) ?? privateBody
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return UNNotificationRequest(identifier: prefix + day.key, content: content, trigger: trigger)
    }

    static func matches(_ a: UNNotificationRequest, _ b: UNNotificationRequest) -> Bool {
        guard a.identifier == b.identifier, a.content.title == b.content.title, a.content.body == b.content.body,
              let x = a.trigger as? UNCalendarNotificationTrigger, let y = b.trigger as? UNCalendarNotificationTrigger,
              !x.repeats, !y.repeats else { return false }
        return x.dateComponents.date == y.dateComponents.date && y.dateComponents.date != nil
    }
}

/// Main-thread state. Keep only local date keys and preferences in defaults, never note text.
/// A date must have been eligible before midnight to qualify today. Never infer delivery
/// from a missing banner: it could have been dismissed, suppressed or delayed by macOS.
final class Reminders: ObservableObject {
    private let defaults: UserDefaults
    private var center: ReminderCenter?
    private var saved: [String: Note]?
    private var eligible: Set<String>
    private var closedThrough: String
    private var scheduled: [String: Date]
    private var generation = 0
    private var rebuild = true
    private var changed = Set<String>()
    private var nextCheck: Date?
    // Local scheduling policy, not a claim about the system limit.
    private static let window = 60
    @Published private(set) var busy = false
    var now: () -> Date = Date.init
    @Published private(set) var enabled: Bool
    @Published private(set) var minutes: Int
    @Published private(set) var showsText: Bool
    @Published private(set) var muted: Set<String>
    @Published private(set) var permission: UNAuthorizationStatus?
    @Published private(set) var asking = false
    @Published private(set) var hint: String?
    @Published private(set) var confirmed = Set<String>()
    @Published private(set) var waiting = 0
    @Published private(set) var issue: String?
    @Published private(set) var failed = Set<String>()

    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: "reminder.enabled")
        let time = defaults.object(forKey: "reminder.time") as? Int ?? 540
        minutes = (0..<1440).contains(time) ? time : 540
        showsText = defaults.bool(forKey: "reminder.preview")
        muted = Set(defaults.stringArray(forKey: "reminder.muted") ?? [])
        eligible = Set(defaults.stringArray(forKey: "reminder.eligible") ?? [])
        scheduled = defaults.dictionary(forKey: "reminder.scheduled") as? [String: Date] ?? [:]
        closedThrough = defaults.string(forKey: "reminder.closed") ?? ""
    }

    var time: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
    var blocked: Bool { permission == .denied || permission == .notDetermined }
    var active: Bool { enabled && (permission == .authorized || permission == .provisional) }
    var next: String? { confirmed.min() }
    func includes(_ key: String) -> Bool { eligible.contains(key) }

    func connect(_ center: ReminderCenter) {
        self.center = center
        refresh()
    }

    /// Call only after the corresponding bytes were read or committed locally.
    func committed(_ notes: [String: Note], edits: Set<String>? = nil) {
        saved = notes
        if !enabled && !defaults.bool(forKey: "reminder.offered"),
           let key = edits?.first(where: { $0 > YMD.today.key && hasText($0) }) {
            hint = key
        }
        guard enabled else { return }
        if let edits {
            guard !edits.isEmpty else { return }
            // With private banners an edit that keeps existing text nonempty changes
            // nothing in the system request. Only clear the editor’s saving indicator.
            if !showsText && edits.allSatisfy({ confirmed.contains($0) && hasText($0) }) {
                objectWillChange.send()
                checkTime()
                return
            }
            changed.formUnion(edits)
            confirmed.subtract(edits)
        } else {
            rebuild = true
            confirmed = []
        }
        refresh()
    }

    func sawHint() { defaults.set(true, forKey: "reminder.offered") }
    func dismissHint() { hint = nil }

    /// Only called in direct response to the settings switch.
    func enable() {
        guard let center, !asking else { return }
        sawHint()
        dismissHint()
        asking = true
        Task { @MainActor in
            defer { asking = false }
            let status = await center.permission()
            if status == .notDetermined {
                do { _ = try await center.authorize() }
                catch { issue = "无法申请通知权限"; return }
            }
            permission = await center.permission()
            rebuild = true
            enabled = true
            defaults.set(true, forKey: "reminder.enabled")
            refresh()
        }
    }

    func disable() {
        enabled = false
        defaults.set(false, forKey: "reminder.enabled")
        defaults.set(true, forKey: "reminder.cleanup")
        confirmed = []
        nextCheck = nil
        setEligible([])
        refresh()
    }

    func changeTime(_ value: Int) {
        guard value != minutes, (0..<1440).contains(value) else { return }
        updateDates()  // close dates that have already elapsed at the old time
        minutes = value
        rebuild = true
        defaults.set(value, forKey: "reminder.time")
        confirmed = []
        refresh()
    }

    func changePreview(_ value: Bool) {
        guard value != showsText else { return }
        showsText = value
        defaults.set(value, forKey: "reminder.preview")
        confirmed = []
        refresh()
    }

    func toggleMute(_ key: String) {
        guard enabled, eligible.contains(key) else { return }
        if !muted.insert(key).inserted { muted.remove(key) }
        defaults.set(Array(muted), forKey: "reminder.muted")
        confirmed.remove(key)
        refresh()
    }

    private func hasText(_ key: String) -> Bool {
        guard let note = saved?[key] else { return false }
        return !note.t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Foreground callbacks may race a mute, a deletion or a switch back to private previews.
    func mayPresent(_ id: String, body: String) -> Bool {
        guard enabled, let day = Reminder.day(id), !muted.contains(day.key) else { return false }
        guard saved == nil || hasText(day.key) else { return false }
        if body == Reminder.privateBody { return true }
        guard showsText, let text = saved?[day.key]?.t else { return false }
        return body == Reminder.preview(text)
    }

    private func setEligible(_ dates: Set<String>) {
        guard dates != eligible else { return }
        eligible = dates
        defaults.set(Array(dates), forKey: "reminder.eligible")
        objectWillChange.send()
    }

    private func updateDates() {
        guard enabled, let saved else { return }
        let date = now()
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        let day = YMD(parts.year!, parts.month!, parts.day!), today = day.key
        let fire = Reminder.fire(day, minutes: minutes)
        nextCheck = fire.flatMap { $0 > date ? $0 : nil }
        let beforeTime = nextCheck != nil
        // A dismissed notification no longer appears in deliveredNotifications().
        // Keep absolute trigger times so a westward trip cannot re-arm a past slot.
        let elapsed = scheduled.compactMap { $0.value <= date ? $0.key : nil }.max() ?? ""
        let cutoff = max(elapsed, beforeTime ? day.adding(days: -1).key : today)
        let advanced = cutoff > closedThrough
        if advanced {
            closedThrough = cutoff
            defaults.set(cutoff, forKey: "reminder.closed")
        }
        guard advanced || rebuild || !changed.isEmpty else { return }
        // Ordinary saves only inspect edited dates. Import/merge and startup rebuild
        // from the successfully committed snapshot, never the live editing buffer.
        func qualifies(_ key: String) -> Bool {
            key > closedThrough && (key > today || (key == today && eligible.contains(key))) && hasText(key)
        }
        if rebuild {
            setEligible(Set(saved.keys.filter(qualifies)))
        } else {
            var keys = advanced ? eligible.filter { $0 > closedThrough } : eligible
            for key in changed {
                if qualifies(key) { keys.insert(key) }
                else { keys.remove(key) }
            }
            setEligible(keys)
        }
        changed.removeAll()
        rebuild = false
        if !muted.isEmpty {
            let keep = muted.filter { $0 > closedThrough }
            if muted != keep {
                muted = keep
                defaults.set(Array(keep), forKey: "reminder.muted")
            }
        }
    }

    // A menu-bar activation should not scan the whole notification queue.
    func checkPermission() {
        guard let center, enabled, !busy, !asking else { return }
        Task { @MainActor in
            let status = await center.permission()
            if status != permission && enabled { refresh() }
        }
    }

    func checkTime() {
        if let nextCheck, nextCheck <= now() { refresh() }
    }

    func retry() {
        if enabled || defaults.bool(forKey: "reminder.cleanup") { refresh() }
        else { enable() }
    }

    func refresh() {
        guard let center, enabled || defaults.bool(forKey: "reminder.cleanup") else { return }
        updateDates()
        generation &+= 1
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            // One writer even while the system is replying. A newer pass will see any
            // request accepted after the user cleared, muted or replaced its record.
            while true {
                let version = generation
                await reconcile(center, version)
                if version == generation { break }
            }
        }
    }

    @MainActor private func reconcile(_ center: ReminderCenter, _ version: Int) async {
        let status = await center.permission()
        guard version == generation else { return }
        if permission != status { permission = status }
        let pending = await center.pending().filter { Reminder.day($0.identifier) != nil }
        let delivered = await center.delivered().filter { Reminder.day($0.identifier) != nil }
        guard version == generation else { return }
        // The app can have been quit while the system delivered, before a clock rollback.
        if let latest = delivered.compactMap({ Reminder.day($0.identifier)?.key }).max(),
           latest > closedThrough {
            closedThrough = latest
            defaults.set(latest, forKey: "reminder.closed")
            setEligible(eligible.filter { $0 > latest })
        }
        let removeAll = !active
        let clear = delivered.filter { request in
            let key = String(request.identifier.dropFirst(Reminder.prefix.count))
            if removeAll || muted.contains(key) { return true }
            if saved == nil { return !showsText && request.content.body != Reminder.privateBody }
            // A corrected note can leave yesterday's preview visible in Notification Center.
            return !mayPresent(request.identifier, body: request.content.body)
        }.map(\.identifier)
        if !clear.isEmpty { center.clear(clear) }

        // Unknown storage is never an empty library. Respect an explicit opt-out even
        // while reading failed, and redact previews without reading any note text.
        var desired = [String: UNNotificationRequest]()
        var deferred = 0
        if active, saved == nil {
            for request in pending {
                guard let day = Reminder.day(request.identifier), !muted.contains(day.key) else { continue }
                if !showsText, let trigger = request.trigger as? UNCalendarNotificationTrigger,
                   let fire = trigger.nextTriggerDate() {
                    desired[request.identifier] = Reminder.request(day: day, date: fire, previewText: nil)
                } else { desired[request.identifier] = request }
            }
        } else if active {
            // Keep a rolling window of the nearest dates. Never claim the rest were accepted.
            let dates = eligible.subtracting(muted).sorted()
            deferred = max(0, dates.count - Self.window)
            for key in dates.prefix(Self.window) {
                guard let day = YMD(key: key), let date = Reminder.fire(day, minutes: minutes), date > now() else { continue }
                let request = Reminder.request(day: day, date: date, previewText: showsText ? saved?[key]?.t : nil)
                desired[request.identifier] = request
            }
        }
        let old = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
        let obsolete = pending.filter { request in
            guard let replacement = desired[request.identifier] else { return true }
            // Withdraw obsolete text even if the system later rejects its replacement.
            let body = request.content.body
            return body != Reminder.privateBody && body != replacement.content.body
        }.map(\.identifier)
        if !obsolete.isEmpty { center.cancel(obsolete) }
        var rejected = Set<String>()
        for id in desired.keys.sorted() {
            guard version == generation, let request = desired[id] else { return }
            if let existing = old[id], Reminder.matches(existing, request) { continue }
            guard let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  let date = trigger.dateComponents.date, date > now() else { continue }
            do { try await center.add(request) }
            catch { rejected.insert(id) }  // a failed notification never rolls back a saved note
        }
        guard version == generation else { return }
        let observed = await center.pending().filter { Reminder.day($0.identifier) != nil }
        let left = clear.isEmpty ? false : await center.delivered().contains { clear.contains($0.identifier) }
        guard version == generation else { return }
        var verified = Set<String>(), stale = left
        for request in observed {
            if let target = desired[request.identifier], Reminder.matches(request, target) {
                verified.insert(request.identifier)
            } else { stale = true }
        }
        let missing = Set(desired.keys).subtracting(verified).union(rejected)
        let keys = Set(verified.subtracting(missing).map { String($0.dropFirst(Reminder.prefix.count)) })
        let bad = Set(missing.map { String($0.dropFirst(Reminder.prefix.count)) })
        var times = [String: Date]()
        for key in keys {
            let trigger = desired[Reminder.prefix + key]?.trigger as? UNCalendarNotificationTrigger
            times[key] = trigger?.dateComponents.date
        }
        if times != scheduled {
            scheduled = times
            defaults.set(times, forKey: "reminder.scheduled")
        }
        if confirmed != keys { confirmed = keys }
        if failed != bad { failed = bad }
        if waiting != deferred { waiting = deferred }
        let message: String?
        if stale { message = "提醒未更新，旧提醒可能仍生效" }
        else if let day = bad.min().flatMap(YMD.init(key:)) {
            message = bad.count == 1 ? "\(day.m)月\(day.d)日已保存，提醒未安排" : "有 \(bad.count) 天已保存，提醒未安排"
        } else { message = nil }
        if issue != message { issue = message }
        if !stale && defaults.bool(forKey: "reminder.cleanup") { defaults.set(false, forKey: "reminder.cleanup") }
    }
}
