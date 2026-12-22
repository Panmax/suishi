import Foundation

/// The document stays plain text, including line endings and the original case of [X].
/// All ranges use UTF-16 so clicks, selections and replacements share TextKit's indices.
struct Checklist {
    static let open = "- [ ] "
    static let checked = "- [x] "
    static let width = open.utf16.count

    struct Line {
        let range: NSRange          // excluding newline
        let done: Bool?
        var start: Int { range.location }
        var mark: NSRange { NSRange(location: start, length: Checklist.width) }
        var body: NSRange {
            let offset = done == nil ? 0 : Checklist.width
            return NSRange(location: start + offset, length: range.length - offset)
        }
        init(_ text: NSString, at index: Int) {
            var start = 0, end = 0
            text.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: index, length: 0))
            range = NSRange(location: start, length: end - start)
            if end - start >= Checklist.width && text.character(at: start) == 45 {
                switch text.substring(with: NSRange(location: start, length: Checklist.width)) {
                case Checklist.open: done = false
                case Checklist.checked, "- [X] ": done = true
                default: done = nil
                }
            } else { done = nil }
        }
    }

    struct Summary: Equatable {
        var total = 0
        var completed = 0
        var hasReminder = false
    }

    let text: NSString
    var tasks: [Line] = []
    var total = 0
    var completed = 0
    var hasReminder = false
    var summary: Summary { Summary(total: total, completed: completed, hasReminder: hasReminder) }

    static func cellAccessibilitySuffix(_ raw: String) -> String {
        if raw.isEmpty { return " · 已标记" }
        if (raw as NSString).length <= 120 {
            return " · 记录：" + Checklist(raw).display(forReminder: false)
        }
        return " · 记录：" + Checklist(String(raw.prefix(120))).display(forReminder: false) + "…"
    }

    init(_ raw: String) {
        text = raw as NSString
        if !raw.contains("- [") {
            hasReminder = !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return
        }
        for line in lines(in: NSRange(location: 0, length: text.length)) {
            if line.done != nil { tasks.append(line) }
            if text.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: [], range: line.body).location == NSNotFound { continue }
            if line.done != nil { total += 1 }
            if line.done == true { completed += 1 }
            else { hasReminder = true }
        }
    }

    func lines(in selection: NSRange) -> [Line] {
        var result: [Line] = []
        var at = selection.location
        repeat {
            let line = Line(text, at: at)
            result.append(line)
            if NSMaxRange(line.range) >= NSMaxRange(selection) { break }
            at = NSMaxRange(text.lineRange(for: line.range))
        } while at < NSMaxRange(selection)
        return result
    }

    /// Strip the control syntax for list previews. Completed tasks never enter a banner.
    func display(forReminder: Bool) -> String {
        guard !tasks.isEmpty else { return text as String }
        let result = NSMutableString(string: text)
        for task in tasks.reversed() {
            if forReminder && task.done == true { result.deleteCharacters(in: task.range) }
            else { result.replaceCharacters(in: task.mark, with: forReminder ? "" : task.done == true ? "☑ " : "☐ ") }
        }
        return result as String
    }

    struct Edit {
        let range: NSRange
        let replacement: String
        let selection: NSRange
    }

    /// One replacement for a whole selection gives a single undo step. Endpoints
    /// are mapped through each changed prefix, including a cursor at the line start.
    func conversion(_ selection: NSRange) -> Edit {
        let selected = lines(in: selection)
        let remove = selected.allSatisfy { $0.done != nil }
        let span = NSUnionRange(selected.first!.range, selected.last!.range)
        let result = NSMutableString(string: text.substring(with: span))
        var lo = selection.location, hi = NSMaxRange(selection)
        for line in selected.reversed() where remove || line.done == nil {
            let prefix = NSRange(location: line.start - span.location, length: remove ? Self.width : 0)
            result.replaceCharacters(in: prefix, with: remove ? "" : Self.open)
            func moved(_ p: Int) -> Int {
                guard p >= line.start else { return p }
                return remove ? max(line.start, p - Self.width) : p + Self.width
            }
            lo = moved(lo)
            hi = moved(hi)
        }
        return Edit(range: span, replacement: result as String, selection: NSRange(location: lo, length: hi - lo))
    }
}
