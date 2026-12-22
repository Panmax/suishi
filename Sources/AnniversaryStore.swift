import Foundation

struct AnniversaryEntry: Codable, Equatable, Identifiable {
    let id: UUID             // immutable revision, also the row identity
    let event: UUID          // stable across edits, used by per-device preferences
    let rule: Anniversary
}

enum AnniversaryError: String, LocalizedError {
    case invalid = "纪念日文件或规则无效，未覆盖原文件"
    case newer = "纪念日来自较新版本，请先升级岁时"
    case changed = "纪念日已变化，请重新读取后再编辑"
    case unreadable = "纪念日暂时无法读取，已暂停写入"
    case cloud = "iCloud 云盘暂不可用，纪念日仍保存在本机"
    case downloading = "正在下载纪念日，稍后自动合并"
    var errorDescription: String? { rawValue }
}

// Observed-remove set. Rewriting a rule retires its old revision. An offline edit
// made against that same revision survives as a separate recoverable row.
struct AnniversaryBook: Codable, Equatable {
    var app = "suishi.anniversaries"
    var v = 1
    var entries: [AnniversaryEntry] = []
    var removed: Set<UUID> = []

    static func decode(_ data: Data) throws -> Self {
        struct Header: Decodable { let app: String; let v: Int }
        do {
            let header = try JSONDecoder().decode(Header.self, from: data)
            guard header.app == Self().app else { throw AnniversaryError.invalid }
            guard header.v == 1 else { throw AnniversaryError.newer }
            let book = try JSONDecoder().decode(Self.self, from: data)
            guard Set(book.entries.map(\.id)).count == book.entries.count,
                  book.entries.allSatisfy({ $0.rule.valid && !book.removed.contains($0.id) }) else {
                throw AnniversaryError.invalid
            }
            return book
        } catch is DecodingError { throw AnniversaryError.invalid }
    }

    func merging(_ other: Self) throws -> Self {
        var result = Self()
        result.removed = removed.union(other.removed)
        var kept = [UUID: AnniversaryEntry]()
        for item in entries + other.entries where !result.removed.contains(item.id) {
            if let old = kept[item.id], old != item { throw AnniversaryError.invalid }
            kept[item.id] = item
        }
        result.entries = kept.values.sorted { $0.id.uuidString < $1.id.uuidString }
        return result
    }
}

final class AnniversaryStore {
    typealias Entry = AnniversaryEntry
    let local: URL, cloud: URL
    private let defaults: UserDefaults
    private var data: Data?
    private var book = AnniversaryBook()
    private var leads: [String: Int]
    private var queue = DispatchQueue(label: "suishi.anniversaries")
    private var syncing = false
    private var seen: Date?
    private var generation = 0
    private var synced = -1
    private var queueSynced = -1   // accessed only on `queue`
    var onChange: ((_ requestPermission: Bool) -> Void)?
    var onStatus: (() -> Void)?
    private(set) var localIssue: String?
    private(set) var cloudIssue: String? {
        didSet { if oldValue != cloudIssue { onStatus?() } }
    }
    var entries: [Entry] { book.entries }
    var available: Bool { localIssue == nil }
    private var cache: (lo: YMD, hi: YMD, marks: Set<YMD>)?

    init(local: URL, cloud: URL, defaults: UserDefaults) {
        self.local = local
        self.cloud = cloud
        self.defaults = defaults
        leads = defaults.dictionary(forKey: "anniversary.leads") as? [String: Int] ?? [:]
        reload()
    }

    func lead(_ event: UUID) -> Int {
        guard let lead = leads[event.uuidString], [0,1,7].contains(lead) else { return -1 }
        return lead
    }

    var alarms: [(Anniversary, Int)]? {
        guard available else { return nil }
        return entries.compactMap { e in
            let n = lead(e.event)
            return n < 0 ? nil : (e.rule, n)
        }
    }

    func marks(from lo: YMD, through hi: YMD) -> Set<YMD> {
        guard !entries.isEmpty else { return [] }
        if let cache, cache.lo == lo, cache.hi == hi { return cache.marks }
        var result = Set<YMD>()
        for item in entries {
            result.formUnion(item.rule.hits(from: lo, through: hi, limit: 42).map(\.day))
        }
        cache = (lo, hi, result)
        return result
    }

    func on(_ day: YMD) -> [(Entry, Anniversary.Hit)] {
        entries.compactMap { item in
            item.rule.hits(from: day, through: day, limit: 1).first.map { (item, $0) }
        }
    }

    private func read() throws -> Data? {
        do { return try Data(contentsOf: local) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func reload() {
        do {
            let bytes = try read()
            guard bytes != nil || data == nil else { throw AnniversaryError.changed }
            book = try bytes.map(AnniversaryBook.decode) ?? AnniversaryBook()
            data = bytes
            localIssue = nil
            cache = nil
            generation += 1
        } catch { localIssue = (error as? AnniversaryError ?? .unreadable).rawValue }
        onChange?(false)
    }

    private func commit(_ candidate: AnniversaryBook, preferences: [String: Int]? = nil, ask: Bool = false) throws {
        guard available else { throw AnniversaryError.unreadable }
        guard try read() == data else {
            localIssue = AnniversaryError.changed.rawValue
            onStatus?()
            throw AnniversaryError.changed
        }
        if candidate != book {
            let bytes = try JSONEncoder().encode(candidate)
            try bytes.write(to: local, options: .atomic)
            data = bytes
            book = candidate
            generation += 1
            cache = nil
        }
        let ids = Set(entries.map { $0.event.uuidString })
        leads = (preferences ?? leads).filter { ids.contains($0.key) }
        defaults.set(leads, forKey: "anniversary.leads")
        onChange?(ask)
    }

    @discardableResult
    func save(_ rule: Anniversary, replacing original: Entry?, lead: Int) throws -> Entry {
        guard rule.valid, [-1,0,1,7].contains(lead) else { throw AnniversaryError.invalid }
        var candidate = book
        let event = original?.event ?? UUID()
        let entry: Entry
        if let original, !entries.contains(original) { throw AnniversaryError.changed }
        if let original, rule == original.rule { entry = original }
        else {
            if let original {
                candidate.entries.removeAll { $0.id == original.id }
                candidate.removed.insert(original.id)
            }
            entry = Entry(id: UUID(), event: event, rule: rule)
            candidate.entries.append(entry)
        }
        var prefs = leads
        prefs[event.uuidString] = lead < 0 ? nil : lead
        try commit(candidate, preferences: prefs, ask: lead >= 0 && self.lead(event) != lead)
        return entry
    }

    func remove(_ entry: Entry) throws {
        guard entries.contains(entry) else { throw AnniversaryError.changed }
        var candidate = book
        candidate.entries.removeAll { $0.id == entry.id }
        candidate.removed.insert(entry.id)
        try commit(candidate)
    }

    func export(to url: URL) throws {
        guard available else { throw AnniversaryError.unreadable }
        var backup = AnniversaryBook()
        backup.entries = entries
        try JSONEncoder().encode(backup).write(to: url, options: .atomic)
    }

    // A backup can add records but never carry deletions into this library.
    func importData(_ bytes: Data) throws -> Int {
        let backup = try AnniversaryBook.decode(bytes)
        guard backup.removed.isEmpty else { throw AnniversaryError.invalid }
        var candidate = book
        var added = 0
        for e in backup.entries {
            if let existing = candidate.entries.first(where: { $0.id == e.id }) {
                guard existing == e else { throw AnniversaryError.invalid }
                continue
            }
            if candidate.entries.contains(where: { $0.event == e.event && $0.rule == e.rule }) { continue }
            let restored = candidate.removed.contains(e.id) ? Entry(id: UUID(), event: e.event, rule: e.rule) : e
            candidate.entries.append(restored)
            added += 1
        }
        if added > 0 { try commit(candidate) }
        return added
    }

    // Driven by the existing iCloud timer, independently of notes.json health.
    var cloudEnabled = false {
        didSet {
            seen = nil; synced = -1; cloudIssue = nil
            queue.async { [weak self] in self?.queueSynced = -1 }
        }
    }
    var hasPendingCloudSync: Bool { cloudEnabled && available && (syncing || generation != synced) }

    func enqueueFlush(into group: DispatchGroup) {
        guard hasPendingCloudSync else { return }
        let url = cloud, snapshot = book, gen = generation
        group.enter()
        queue.async { [weak self] in
            defer { group.leave() }
            guard (self?.queueSynced ?? -1) < gen else { return }
            if (try? Self.exchange(snapshot, url)) != nil {
                self?.queueSynced = max(self?.queueSynced ?? -1, gen)
            }
        }
    }

    func sync(force: Bool = false) {
        guard cloudEnabled, available, !syncing else { return }
        syncing = true
        let url = cloud, snapshot = book, gen = generation, stamp = seen
        let dirty = force || gen != synced
        queue.async { [weak self] in
            let result = Result { () -> (AnniversaryBook, Date?)? in
                if !dirty, let stamp, AppModel.cloudModified(url) == stamp { return nil }
                let r = try Self.exchange(snapshot, url)
                self?.queueSynced = max(self?.queueSynced ?? -1, gen)
                return r
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.syncing = false
                guard self.cloudEnabled, self.available else { return }
                do {
                    if let (remote, date) = try result.get() {
                        let merged = try self.book.merging(remote)
                        if merged != self.book { try self.commit(merged) }
                        self.seen = date
                        if merged == remote { self.synced = self.generation }
                    }
                    self.cloudIssue = nil
                    if self.generation != self.synced { self.sync() }
                } catch { self.cloudIssue = "纪念日同步暂停 · " + error.localizedDescription }
            }
        }
    }

    static func exchange(_ local: AnniversaryBook, _ url: URL) throws -> (AnniversaryBook, Date?) {
        let fm = FileManager.default, dir = url.deletingLastPathComponent()
        guard fm.fileExists(atPath: dir.deletingLastPathComponent().path) else { throw AnniversaryError.cloud }
        if !fm.fileExists(atPath: dir.path) {
            if local == AnniversaryBook() { return (local, nil) }
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let placeholder = dir.appendingPathComponent("." + url.lastPathComponent + ".icloud")
        func checkDownload(_ file: URL) throws {
            if fm.fileExists(atPath: placeholder.path) ||
                (try? file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus == .notDownloaded {
                try fm.startDownloadingUbiquitousItem(at: file)
                throw AnniversaryError.downloading
            }
        }
        try checkDownload(url)
        if local == AnniversaryBook() && !fm.fileExists(atPath: url.path) { return (local, nil) }
        var result: Result<(AnniversaryBook, Date?), Error>?
        var error: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forMerging, error: &error) { file in
            result = Result {
                try checkDownload(file)
                var remote = AnniversaryBook()
                do { remote = try AnniversaryBook.decode(Data(contentsOf: file)) }
                catch CocoaError.fileReadNoSuchFile { /* first write */ }
                var merged = try local.merging(remote)
                let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: file) ?? []
                for conflict in conflicts {
                    let copy = try AnniversaryBook.decode(Data(contentsOf: conflict.url))
                    merged = try merged.merging(copy)
                }
                if merged != remote || !conflicts.isEmpty {
                    try JSONEncoder().encode(merged).write(to: file, options: .atomic)
                    for conflict in conflicts { conflict.isResolved = true }
                }
                return (merged, AppModel.cloudModified(file))
            }
        }
        if let error { throw error }
        guard let result else { throw AnniversaryError.cloud }
        return try result.get()
    }
}
