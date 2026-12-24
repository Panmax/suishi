import AppKit
import SwiftUI

struct NoteEditor: View {
    @ObservedObject var model: AppModel
    let day: YMD
    let height: CGFloat
    @State private var control = EditorControl()
    @State private var more = false
    @State private var carryover = false

    var body: some View {
        VStack(spacing: height < 80 ? 5 : 7) {
            NoteEditorHeader(model: model, header: model.editorHeader, day: day,
                             control: control, more: $more, carryover: $carryover)
            ZStack(alignment: .topLeading) {
                ChecklistField(model: model, day: day, control: control, revision: model.notesRevision)
                NotePlaceholder(model: model, header: model.editorHeader, day: day)
            }
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.work))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .onChange(of: day) { _, _ in
            if carryover { carryover = false }
        }
        .onReceive(model.$focusTick.dropFirst()) { _ in
            let target = model.selected
            if control.textView?.currentLoadedDay == target {
                control.pendingFocusDay = nil
                control.textView?.focusEnd()
            } else {
                control.pendingFocusDay = target
            }
        }
        .onChange(of: more || carryover) { _, open in model.popoverOpen = open }
        .onChange(of: model.overlay) { _, page in if page != .none { more = false; carryover = false } }
        .onDisappear { model.popoverOpen = false }
        .onReceive(model.toggleChecklist) { _ in control.textView?.toggleList() }
        .onReceive(model.checkLine) { _ in control.textView?.checkSelection() }
        .onReceive(model.undoChecklist) { redo in control.textView?.performUndo(redo: redo) }
    }

    /// Depends on the card only, never on the day, so the box holds still while dates change.
    /// Tall panels show the whole day first, and only then give the note more lines.
    static func height(card: CGFloat) -> CGFloat {
        (min(126, max(58, card * 0.4 - 24)) + min(80, max(0, card - 520) * 0.5)).rounded()
    }
}

private struct NoteEditorHeader: View {
    @ObservedObject var model: AppModel
    @ObservedObject var header: EditorHeaderState
    let day: YMD
    let control: EditorControl
    @Binding var more: Bool
    @Binding var carryover: Bool

    var body: some View {
        let _ = header.tick
        let _ = model.notesRevision
        let raw = model.notes[day.key]?.t ?? ""
        let list = header.summary(for: day, raw: raw)
        let crossMonth = day.y != model.viewY || day.m != model.viewM
        let prompt = (day == model.today && !crossMonth && model.notesAvailable) ? model.carryoverPrompt() : nil
        let showCarryover = day == model.today && !crossMonth && model.notesAvailable && (prompt != nil || carryover)
        let fullTitle = !crossMonth ? "记录" :
            (day.y == model.viewY ? "记录 · \(day.m)月\(day.d)日" : "记录 · \(day.y)年\(day.m)月\(day.d)日")
        let compactTitle = !crossMonth ? "记录" :
            (day.y == model.viewY ? "记录·\(day.m)/\(day.d)" : String(format: "记录·%02d/%d/%d", day.y % 100, day.m, day.d))
        HStack(spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(fullTitle)
                        .font(.system(size: 11.5, weight: crossMonth ? .medium : .regular))
                        .foregroundStyle(crossMonth ? T.red : T.ink2)
                        .fixedSize()
                    if list.total > 0 {
                        Text(list.total == list.completed ? "已全部完成" : "\(list.completed) / \(list.total)")
                            .font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(T.green)
                            .fixedSize()
                            .accessibilityLabel("共 \(list.total) 项，已完成 \(list.completed) 项")
                    }
                }
                HStack(spacing: 4) {
                    Text(compactTitle)
                        .font(.system(size: 11, weight: crossMonth ? .medium : .regular)).monospacedDigit()
                        .foregroundStyle(crossMonth ? T.red : T.ink2)
                        .fixedSize()
                    if list.total > 0 {
                        Text(list.total == list.completed ? "✓" : "\(list.completed)/\(list.total)")
                            .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(T.green)
                            .fixedSize()
                            .accessibilityLabel("共 \(list.total) 项，已完成 \(list.completed) 项")
                    }
                }
            }
            Spacer(minLength: 2)
            if showCarryover {
                CarryoverPill(model: model, prompt: prompt, control: control, isPresented: $carryover)
            }
            Button { control.textView?.toggleList() } label: {
                Label("待办", systemImage: "checklist")
                    .font(.system(size: 12)).foregroundStyle(T.red).fixedSize()
                    .padding(.horizontal, 7).frame(height: 23).background(RoundedRectangle(cornerRadius: 6).fill(T.redSoft))
            }.buttonStyle(.paper).disabled(!model.notesAvailable)
                .help("添加待办，或将选中行在文字与待办之间切换（⇧⌘L），⇧⌘U 勾选光标所在行")
            if day >= model.today && list.hasReminder {
                ReminderButton(model: model, reminders: model.reminders, day: day)
            }
            IconButton(system: "ellipsis") { more.toggle() }
                .frame(width: 24, height: 22)
                .accessibilityLabel("标记与纪念日").help("标记与纪念日")
                .popover(isPresented: $more, arrowEdge: .top) {
                    VStack(spacing: 12) {
                        MarkPicker(model: model, day: day).disabled(!model.notesAvailable)
                        Divider()
                        Button {
                            more = false
                            model.editAnniversary()
                        } label: {
                            Label("为这天添加纪念日", systemImage: "bookmark")
                                .font(.system(size: 12)).foregroundStyle(T.ink2)
                        }.buttonStyle(PaperButtonStyle(radius: 6, outset: CGSize(width: 6, height: 4))).disabled(!model.anniversaries.available)
                    }.padding(14).frame(width: 196).background(T.card)
                }
        }.frame(height: 23).fixedSize(horizontal: false, vertical: true)
    }
}

private struct CarryoverPill: View {
    @ObservedObject var model: AppModel
    let prompt: AppModel.CarryoverPrompt?
    let control: EditorControl
    @Binding var isPresented: Bool

    private func pillContent(_ text: String, cleared: Bool) -> some View {
        HStack(spacing: 4) {
            if cleared {
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(T.green)
            } else {
                Circle().fill(T.red).frame(width: 5, height: 5)
            }
            Text(text)
                .font(.system(size: 11.5, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(cleared ? T.green : T.ink2)
                .fixedSize()
        }
        .padding(.horizontal, 7)
        .frame(height: 23)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(cleared ? T.greenSoft : T.work)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(cleared ? Color.clear : T.line, lineWidth: 0.5)
        )
    }

    var body: some View {
        let label = prompt?.fullLabel ?? "已处理"
        Button { isPresented.toggle() } label: {
            if let prompt {
                ViewThatFits(in: .horizontal) {
                    pillContent(prompt.fullLabel, cleared: false)
                    pillContent(prompt.compactLabel, cleared: false)
                    pillContent("\(prompt.totalOpen)", cleared: false)
                }
            } else {
                pillContent("已处理", cleared: true)
            }
        }
        .buttonStyle(.paper)
        .accessibilityLabel(prompt.map { "\($0.fullLabel)，点击查看或顺延到今天" } ?? "近期未完成待办已处理")
        .help(label + "：可在原日期直接勾掉，或顺延到今天")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            CarryoverPopover(model: model, control: control, isPresented: $isPresented)
        }
    }
}

private struct CarryoverPopover: View {
    @ObservedObject var model: AppModel
    let control: EditorControl
    @Binding var isPresented: Bool
    @State private var slots: [AppModel.CarryoverItem]

    // Filled before the popover appears, so keyboard focus has somewhere to land inside it.
    init(model: AppModel, control: EditorControl, isPresented: Binding<Bool>) {
        self.model = model
        self.control = control
        _isPresented = isPresented
        _slots = State(initialValue: model.carryoverPrompt()?.allItems ?? [])
    }

    private struct DisplayGroup: Identifiable {
        let day: YMD
        let daysAgo: Int
        let items: [AppModel.CarryoverItem]
        var id: String { day.key }
        var title: String {
            switch daysAgo {
            case 1: return "昨天 · \(day.m)月\(day.d)日"
            case 2: return "前天 · \(day.m)月\(day.d)日"
            default: return "\(day.m)月\(day.d)日 \(day.weekdayName)"
            }
        }
    }

    private var groups: [DisplayGroup] {
        var out: [DisplayGroup] = []
        for slot in slots {
            if let last = out.last, last.day == slot.day {
                out[out.count - 1] = DisplayGroup(day: last.day, daysAgo: last.daysAgo, items: last.items + [slot])
            } else {
                out.append(DisplayGroup(day: slot.day, daysAgo: slot.daysAgo, items: [slot]))
            }
        }
        return out
    }

    private var remainingOpenSlots: [AppModel.CarryoverItem] {
        slots.filter {
            model.isCarryoverTaskDone(day: $0.day, taskIndex: $0.taskIndex, expectedBody: $0.bodyText) == false
        }
    }

    private func moveSingle(_ slot: AppModel.CarryoverItem) {
        control.textView?.commitComposition()
        guard model.moveCarryoverToToday([slot]) > 0 else { return }
        var next: [AppModel.CarryoverItem] = []
        for item in slots {
            if item.id == slot.id { continue }
            if item.day == slot.day && item.taskIndex > slot.taskIndex {
                next.append(AppModel.CarryoverItem(day: item.day, daysAgo: item.daysAgo,
                                                   taskIndex: item.taskIndex - 1, bodyText: item.bodyText))
            } else {
                next.append(item)
            }
        }
        slots = next
        if slots.isEmpty || remainingOpenSlots.isEmpty {
            let anyInPlace = slots.contains {
                model.isCarryoverTaskDone(day: $0.day, taskIndex: $0.taskIndex, expectedBody: $0.bodyText) != nil
            }
            if !anyInPlace { isPresented = false }
        }
    }

    private func moveAllOpen() {
        control.textView?.commitComposition()
        let open = remainingOpenSlots
        guard !open.isEmpty else { isPresented = false; return }
        if model.moveCarryoverToToday(open) > 0 {
            isPresented = false
        }
    }

    @ViewBuilder
    private var groupListContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        isPresented = false
                        model.jump(to: group.day)
                    } label: {
                        HStack(spacing: 3) {
                            Text(group.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(T.mute)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(T.mute.opacity(0.75))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PaperButtonStyle(radius: 6, outset: CGSize(width: 6, height: 4)))
                    .accessibilityLabel("查看 \(group.title) 记录")
                    .help("跳转到 \(group.day.m)月\(group.day.d)日")

                    ForEach(group.items) { slot in
                        let done = model.isCarryoverTaskDone(day: slot.day, taskIndex: slot.taskIndex,
                                                             expectedBody: slot.bodyText) ?? true
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Button {
                                control.textView?.commitComposition()
                                _ = model.toggleCarryoverTask(day: slot.day, taskIndex: slot.taskIndex,
                                                              expectedBody: slot.bodyText)
                            } label: {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(done ? T.red : T.mute)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.paper)
                            .accessibilityLabel((done ? "恢复未完成，" : "在原日期标记完成，") + slot.bodyText)
                            .help(done ? "点击恢复为未完成" : "在原日期直接标记完成")

                            Text(slot.bodyText)
                                .font(.system(size: 12.5))
                                .foregroundStyle(done ? T.mute : T.ink)
                                .strikethrough(done, color: T.mute)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if !done {
                                Button {
                                    moveSingle(slot)
                                } label: {
                                    Text("移到今天")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(T.red)
                                        .fixedSize()
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(T.redSoft))
                                }
                                .buttonStyle(.paper)
                                .accessibilityLabel("移到今天，" + slot.bodyText)
                                .help("从原日期移出并追加到今天")
                            }
                        }
                        .padding(.vertical, 1.5)
                    }
                }
            }
        }
    }

    var body: some View {
        let _ = model.notesRevision
        let openCount = remainingOpenSlots.count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近期未完待办")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(T.ink)
                Spacer()
                if openCount >= 2 {
                    Button(action: moveAllOpen) {
                        Text("全部移到今天")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(T.red)
                    }
                    .buttonStyle(PaperButtonStyle(radius: 6, outset: CGSize(width: 6, height: 4)))
                    .accessibilityLabel("全部移到今天，共 \(openCount) 项")
                }
            }
            Divider()
            if slots.count > 6 {
                ScrollView(showsIndicators: true) {
                    groupListContent.padding(.trailing, 2)
                }
                .frame(maxHeight: 240)
            } else if !slots.isEmpty {
                groupListContent
            } else {
                Text("近期待办已全部处理")
                    .font(.system(size: 12))
                    .foregroundStyle(T.mute)
                    .padding(.vertical, 4)
            }
        }
        .padding(14)
        .frame(width: 268)
        .background(T.card)
    }
}

private struct NotePlaceholder: View {
    @ObservedObject var model: AppModel
    @ObservedObject var header: EditorHeaderState
    let day: YMD

    var body: some View {
        let _ = header.tick
        let raw = model.notes[day.key]?.t ?? ""
        if raw.isEmpty {
            Text(!model.notesAvailable ? "本机记录暂时无法读取" :
                 model.openedReminder == day && !model.openedAnniversary ? "这天的记录已清空" : "写点什么…  ⏎ 开始编辑，自动保存")
                .font(.system(size: 13)).foregroundStyle(T.mute)
                .padding(.horizontal, 11).padding(.vertical, 8).allowsHitTesting(false)
        }
    }
}

private final class EditorControl {
    weak var textView: ChecklistTextView?
    var pendingFocusDay: YMD?
}

/// Fades the last line while more of the note is below, except when writing: the caret may be on it.
final class NoteScrollView: NSScrollView {
    private let fade = CAGradientLayer()

    override func reflectScrolledClipView(_ clip: NSClipView) {
        super.reflectScrolledClipView(clip)
        updateFade()
    }

    override func layout() {
        super.layout()
        updateFade()
    }

    func updateFade() {
        wantsLayer = true
        guard let layer, let text = documentView, bounds.height > 0 else { return }
        let more = text.frame.maxY - contentView.bounds.maxY > 8 && window?.firstResponder !== text
        guard more else { layer.mask = nil; return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = layer.bounds
        fade.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        let start = NSNumber(value: Double(max(0, 1 - min(20, bounds.height * 0.24) / bounds.height)))
        fade.locations = [0, start, 1]
        let down = layer.contentsAreFlipped()
        fade.startPoint = CGPoint(x: 0.5, y: down ? 0 : 1)
        fade.endPoint = CGPoint(x: 0.5, y: down ? 1 : 0)
        layer.mask = fade
        CATransaction.commit()
    }
}

private struct ChecklistField: NSViewRepresentable {
    let model: AppModel
    let day: YMD
    let control: EditorControl
    let revision: Int

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NoteScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        let view = ChecklistTextView(frame: .zero)
        view.configure()
        view.requiresExplicitFocus = true
        view.onDayEdit = { [weak model] editedDay, text, summary in
            model?.setNote(editedDay, text: text, summary: summary, fromEditor: true)
        }
        view.autoresizingMask = [.width]
        scroll.documentView = view
        control.textView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? ChecklistTextView else { return }
        view.isEditable = model.notesAvailable
        let liveRaw = model.notes[day.key]?.t ?? ""
        view.load(liveRaw, day: day, palette: model.paletteID)
        if control.pendingFocusDay == day {
            control.pendingFocusDay = nil
            view.focusEnd()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

/// Keep real characters in NSTextStorage. Checkboxes cover the six-character
/// markers, so copy, paste, selection and undo use ordinary plain-text ranges.
final class ChecklistTextView: NSTextView, NSTextStorageDelegate, NSTextViewDelegate {
    var onEdit: ((String) -> Void)?
    var onDayEdit: ((YMD, String, Checklist.Summary) -> Void)?
    var requiresExplicitFocus = false
    private var allowFocus = false
    private var loadedDay: YMD?
    var currentLoadedDay: YMD? { loadedDay }
    private var snapshot = Checklist("")
    private var palette = ""
    private var buttons: [NSButton] = []
    private var drawingButtons = false
    private var editedRange: NSRange?
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
    private let bodyFont = NSFont.systemFont(ofSize: 13)
    private let markerFont = NSFont.monospacedSystemFont(ofSize: 6, weight: .regular)
    private var indent: CGFloat { (Checklist.open as NSString).size(withAttributes: [.font: markerFont]).width }

    override var acceptsFirstResponder: Bool {
        isEditable && (!requiresExplicitFocus || allowFocus || window?.firstResponder === self)
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { allowFocus = false; refreshFade() }
        return ok
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { refreshFade() }
        return ok
    }

    /// The window changes its first responder only after these calls return.
    private func refreshFade() {
        DispatchQueue.main.async { [weak self] in (self?.enclosingScrollView as? NoteScrollView)?.updateFade() }
    }

    override func mouseDown(with event: NSEvent) {
        if isEditable {
            allowFocus = true
            if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        }
        super.mouseDown(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        if isEditable {
            allowFocus = true
            if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        }
        super.rightMouseDown(with: event)
    }

    override func setAccessibilityFocused(_ focused: Bool) {
        if focused && isEditable { allowFocus = true }
        super.setAccessibilityFocused(focused)
    }

    private func requestFocus() {
        guard isEditable else { return }
        allowFocus = true
        window?.makeFirstResponder(self)
    }

    func configure() {
        isRichText = false
        delegate = self
        textStorage?.delegate = self
        importsGraphics = false
        allowsUndo = true
        isAutomaticTextReplacementEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isVerticallyResizable = true
        isHorizontallyResizable = false
        drawsBackground = false
        textContainerInset = NSSize(width: 6, height: 7)
        textContainer?.widthTracksTextView = true
        textContainer?.containerSize.height = .greatestFiniteMagnitude
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        font = bodyFont
        setAccessibilityLabel("当天记录")
        setAccessibilityHelp("选中一行或多行，按 Shift Command L 切换待办。")
    }

    func load(_ raw: String, day: YMD? = nil, palette name: String) {
        let dayChanged = day != nil && loadedDay != nil && loadedDay != day
        if dayChanged {
            if hasMarkedText() { unmarkText() }
            if window?.firstResponder === self {
                allowFocus = false
                window?.makeFirstResponder(nil)
            }
        }
        guard !hasMarkedText() else { return }
        if let day { loadedDay = day }
        let changed = !snapshot.text.isEqual(to: raw)
        guard dayChanged || changed || palette != name else { return }
        palette = name
        if dayChanged || changed {
            history.removeAllActions()
            string = raw
            snapshot = Checklist(raw)
            setSelectedRange(NSRange(location: 0, length: 0))
            if dayChanged { scroll(.zero) }
        }
        insertionPointColor = NSColor(T.red)
        editedRange = nil
        applyStyle()
    }

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        if let prev = editedRange {
            let shiftedEnd = max(prev.location, NSMaxRange(prev) + (range.location < NSMaxRange(prev) ? delta : 0))
            let lo = min(prev.location, range.location)
            let hi = min(textStorage.length, max(shiftedEnd, NSMaxRange(range)))
            editedRange = NSRange(location: lo, length: max(0, hi - lo))
        } else {
            editedRange = range
        }
    }

    override func didChangeText() {
        super.didChangeText()
        commit()
    }

    override func unmarkText() {
        super.unmarkText()
        commit()
    }

    func commitComposition() {
        if hasMarkedText() { unmarkText() }
    }

    override func accessibilityChildren() -> [Any]? {
        let base = super.accessibilityChildren() ?? []
        return buttons.isEmpty ? (base.isEmpty ? nil : base) : base + buttons
    }

    private func commit() {
        guard !hasMarkedText(), !snapshot.text.isEqual(to: string) else { return }
        let hadTasks = !snapshot.tasks.isEmpty
        snapshot = Checklist(string)
        if hadTasks || !snapshot.tasks.isEmpty { applyStyle(in: editedRange) }
        editedRange = nil
        if let d = loadedDay, let onDayEdit {
            onDayEdit(d, string, snapshot.summary)
        }
        onEdit?(string)
    }

    private func applyStyle(in edits: NSRange? = nil) {
        guard let storage = textStorage else { return }
        let plain = NSMutableParagraphStyle()
        plain.minimumLineHeight = 22
        let item = NSMutableParagraphStyle()
        item.minimumLineHeight = 22
        item.headIndent = indent
        let attrs: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: NSColor(T.ink), .paragraphStyle: plain]
        // Reformat only changed lines. Replacing every attribute would invalidate
        // layout all the way back to the top for each keystroke at the bottom.
        let safeEdits: NSRange? = edits.flatMap { r in
            let lo = min(max(0, r.location), snapshot.text.length)
            let hi = min(snapshot.text.length, max(lo, NSMaxRange(r)))
            return NSRange(location: lo, length: hi - lo)
        }
        let changed = safeEdits.map { snapshot.text.lineRange(for: $0) } ?? NSRange(location: 0, length: storage.length)
        let muted = NSColor(T.mute)
        storage.beginEditing()
        storage.setAttributes(attrs, range: changed)
        for task in snapshot.tasks where NSLocationInRange(task.start, changed) {
            storage.addAttribute(.paragraphStyle, value: item, range: task.range)
            storage.addAttributes([.font: markerFont, .foregroundColor: NSColor.clear], range: task.mark)
            if task.done == true && task.body.length > 0 {
                storage.addAttributes([.foregroundColor: muted, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: task.body)
            }
        }
        storage.endEditing()
        if edits == nil { defaultParagraphStyle = plain }
        typingAttributes = attrs
        needsLayout = true
        if edits == nil { needsDisplay = true }
    }

    override func layout() {
        super.layout()
        positionButtons()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSView.boundsDidChangeNotification, object: nil)
        if let clip = enclosingScrollView?.contentView {
            clip.postsBoundsChangedNotifications = true
            center.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
        }
    }

    @objc private func scrolled() {
        needsLayout = true
        positionButtons()
    }

    private func positionButtons() {
        guard !drawingButtons, !hasMarkedText(), let layoutManager, let textContainer,
              textContainer.size.width > 0, textStorage?.length == snapshot.text.length else { return }
        drawingButtons = true
        defer { drawingButtons = false }
        // Keep only the controls in and just outside the inner editor viewport.
        // Using the inner clip view prevents an outer DetailCard scroll view from hiding lower checkboxes.
        let viewport: NSRect
        if let clip = enclosingScrollView?.contentView {
            viewport = convert(clip.bounds, from: clip)
        } else {
            viewport = visibleRect
        }
        let visible = viewport.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y).insetBy(dx: 0, dy: -22)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        let chars = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var count = 0
        for (i, task) in snapshot.tasks.enumerated() {
            if task.start >= NSMaxRange(chars) { break }
            if task.start < chars.location { continue }
            if count >= buttons.count {
                let b = NSButton(title: "", target: self, action: #selector(check(_:)))
                b.isBordered = false
                b.imagePosition = .imageOnly
                b.setButtonType(.momentaryChange)
                addSubview(b)
                buttons.append(b)
            }
            let button = buttons[count]
            count += 1
            let glyph = layoutManager.glyphIndexForCharacter(at: task.start)
            let rect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let done = task.done == true
            let symbol = done ? "checkmark.circle.fill" : "circle"
            button.tag = i
            button.frame = NSRect(x: textContainerOrigin.x + 2, y: textContainerOrigin.y + rect.midY - 8, width: 21, height: 22)
            button.contentTintColor = NSColor(done ? T.red : T.mute)
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
            button.setAccessibilityLabel((done ? "恢复待办，" : "标记完成，") + snapshot.text.substring(with: task.body))
            button.isEnabled = isEditable
        }
        while buttons.count > count { buttons.removeLast().removeFromSuperview() }
    }

    func performUndo(redo: Bool) {
        guard isEditable, !hasMarkedText() else { return }
        breakUndoCoalescing()
        if redo { history.redo() } else { history.undo() }
        // TextKit selects what it restored. The next key would then replace the whole task.
        if selectedRange().length > 0 { setSelectedRange(NSRange(location: NSMaxRange(selectedRange()), length: 0)) }
    }

    func focusEnd() {
        guard isEditable else { return }
        requestFocus()
        setSelectedRange(NSRange(location: (string as NSString).length, length: 0))
        scrollRangeToVisible(selectedRange())
    }

    private func replace(_ range: NSRange, with value: String, select: NSRange?) {
        guard isEditable, !hasMarkedText() else { return }
        breakUndoCoalescing()
        if shouldChangeText(in: range, replacementString: value) {
            textStorage?.replaceCharacters(in: range, with: value)
            didChangeText()
        }
        breakUndoCoalescing()
        if let select { setSelectedRange(select) }
    }

    @objc private func check(_ sender: NSButton) {
        guard isEditable, snapshot.tasks.indices.contains(sender.tag), !hasMarkedText() else { return }
        let line = snapshot.tasks[sender.tag]
        let wasEditing = window?.firstResponder === self
        let selection = selectedRange()
        let origin = visibleRect.origin
        replace(line.mark, with: line.done == true ? Checklist.open : Checklist.checked,
                select: wasEditing ? selection : nil)
        scroll(origin)
    }

    /// Check the task at the caret, or every selected one. Mixed selections are completed first.
    func checkSelection() {
        guard isEditable, !hasMarkedText() else { return }
        guard window?.firstResponder === self else { focusEnd(); return }
        let selection = selectedRange()
        let tasks = snapshot.lines(in: selection).filter { $0.done != nil }
        guard let first = tasks.first, let last = tasks.last else { return }
        let mark = tasks.contains { $0.done == false } ? Checklist.checked : Checklist.open
        let span = NSUnionRange(first.range, last.range)
        let result = NSMutableString(string: snapshot.text.substring(with: span))
        for task in tasks {
            result.replaceCharacters(in: NSRange(location: task.start - span.location, length: Checklist.width), with: mark)
        }
        replace(span, with: result as String, select: selection)
    }

    func toggleList() {
        guard isEditable, !hasMarkedText() else { return }
        let selection = selectedRange()
        let text = snapshot.text
        if window?.firstResponder !== self && selection.length == 0 && text.length > 0 {
            let last = Checklist.Line(text, at: text.length)
            let extra = last.range.length == 0 ? Checklist.open : "\n" + Checklist.open
            focusEnd()
            replace(selectedRange(), with: extra, select: NSRange(location: text.length + extra.utf16.count, length: 0))
        } else {
            requestFocus()
            let edit = snapshot.conversion(selection)
            replace(edit.range, with: edit.replacement, select: edit.selection)
        }
        scrollRangeToVisible(selectedRange())
    }

    // A checkbox is atomic when navigating: never type inside its hidden prefix.
    func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange old: NSRange,
                  toCharacterRange next: NSRange) -> NSRange {
        let text = snapshot.text
        guard next.length == 0, next.location <= text.length, textStorage?.length == text.length,
              !snapshot.tasks.isEmpty, !hasMarkedText() else { return next }
        let line = Checklist.Line(text, at: next.location)
        guard line.done != nil, next.location < line.body.location else { return next }
        if old.length == 0, old.location == line.body.location, line.start > 0,
           next.location == old.location - 1 {
            let previous = Checklist.Line(text, at: line.start - 1)
            return NSRange(location: NSMaxRange(previous.range), length: 0)
        }
        return NSRange(location: line.body.location, length: 0)
    }

    override func insertNewline(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length == 0, !hasMarkedText() else { super.insertNewline(sender); return }
        let line = Checklist.Line(snapshot.text, at: sel.location)
        guard line.done != nil else { super.insertNewline(sender); return }
        if snapshot.text.substring(with: line.body).trimmingCharacters(in: .whitespaces).isEmpty {
            replace(line.range, with: "", select: NSRange(location: line.start, length: 0))
        } else if sel.location >= line.body.location {
            replace(sel, with: "\n" + Checklist.open, select: NSRange(location: sel.location + 1 + Checklist.width, length: 0))
        } else { super.insertNewline(sender) }
        scrollRangeToVisible(selectedRange())
    }

    override func deleteBackward(_ sender: Any?) {
        let sel = selectedRange()
        if sel.length == 0 && !hasMarkedText() {
            let line = Checklist.Line(snapshot.text, at: sel.location)
            if line.done != nil && sel.location == line.body.location {
                replace(line.mark, with: "", select: NSRange(location: line.start, length: 0))
                return
            }
        }
        super.deleteBackward(sender)
    }
}
