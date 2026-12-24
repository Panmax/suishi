import AppKit
import SwiftUI

@MainActor enum ChecklistTests {
    static func compactPanel(_ model: AppModel, check: (Bool, String) -> Void) {
        let size = CGSize(width: 330, height: 640)
        model.resizePanel(to: size)
        model.welcome = false
        model.weekNo = true
        model.select(YMD(2026, 11, 28))
        let text = "今晚包饺子。\n- [x] 确认时间\n- [ ] 买肉馅\n- [ ] 拿围巾\n- [ ] 拿大衣"
        model.setNote(model.selected, text: text)
        let host = NSHostingView(rootView: RootView(model: model))
        let bounds = NSRect(origin: NSPoint(x: -20000, y: -20000), size: size)
        host.frame = NSRect(origin: .zero, size: size)
        let panel = SuishiPanel(calendarFrame: bounds)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.setFrameOrigin(bounds.origin)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        func editor(_ v: NSView) -> ChecklistTextView? {
            if let field = v as? ChecklistTextView { return field }
            for child in v.subviews {
                if let field = editor(child) { return field }
            }
            return nil
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        model.toggleChecklist.send()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let field = editor(host)
        check(model.note(model.selected)?.t == text + "\n- [ ] ", "未在编辑时快捷键在末尾追加一项")
        /// The whole box, not a part of it: the card must never clip or scroll the note away.
        func boxInView() -> Bool {
            guard let box = editor(host)?.enclosingScrollView else { return false }
            return box.bounds.height >= 58 && box.visibleRect.height >= box.bounds.height - 0.5 && box.enclosingScrollView == nil
        }
        func caretInView() -> Bool {
            guard let e = editor(host), let box = e.enclosingScrollView, let lm = e.layoutManager, let tc = e.textContainer else { return false }
            let length = (e.string as NSString).length
            let glyphs = lm.glyphRange(forCharacterRange: NSRange(location: max(0, length - 1), length: 1), actualCharacterRange: nil)
            let line = lm.boundingRect(forGlyphRange: glyphs, in: tc).offsetBy(dx: 0, dy: e.textContainerOrigin.y)
            return box.contentView.bounds.minY <= line.minY + 1 && box.contentView.bounds.maxY >= line.maxY - 1
        }
        check(boxInView() && caretInView(), "紧凑面板新增待办后，光标和整块记录区可见")

        // PANEL_MIN.height == 620: the note box is in full view before any key is pressed
        model.resizePanel(to: CGSize(width: 300, height: 500))
        check(model.panelW == 330 && model.panelH == 620, "最小尺寸限制为 330x620，保证记录区入口不消失")
        host.frame = NSRect(origin: .zero, size: CGSize(width: 330, height: 620))
        panel.setFrame(NSRect(origin: bounds.origin, size: CGSize(width: 330, height: 620)), display: true)
        let nextDay = YMD(2026, 11, 29)
        model.setNote(nextDay, text: (1...6).map { "- [ ] 明天第\($0)项" }.joined(separator: "\n"))
        model.select(nextDay)
        host.layoutSubtreeIfNeeded()
        // Every row in view needs its circle at once; rows further down get theirs as the note scrolls.
        // SwiftUI may apply the new day after layoutSubtreeIfNeeded returns (about 50 ms on the macOS 15 CI runner).
        func buttonCount() -> Int { editor(host)?.subviews.filter { $0 is NSButton }.count ?? 0 }
        func editorState() -> String {
            guard let e = editor(host) else { return "找不到编辑器" }
            let clip = e.enclosingScrollView?.contentView.bounds ?? .zero
            return "圆圈 \(buttonCount())，日期 \(e.currentLoadedDay?.key ?? "无")，待办 \(Checklist(e.string).tasks.count)，"
                + "可见区 y=\(clip.minY) h=\(clip.height)，整框可见 \(boxInView())，"
                + "聚焦 \(panel.firstResponder === e)，待排版 \(e.needsLayout)"
        }
        /// Waits up to 1 s for a slow machine, and logs the state before and after so a CI failure explains itself.
        func settle(_ label: String, until done: () -> Bool) {
            let atOnce = editorState(), started = Date()
            while !done() && Date().timeIntervalSince(started) < 1 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            let waited = Int(Date().timeIntervalSince(started) * 1000)
            print("INFO \(label)：起初 [\(atOnce)]；等待 \(waited) ms 后 [\(editorState())]；\(ProcessInfo.processInfo.operatingSystemVersionString)")
        }
        func rowsInView() -> Int { Int(((editor(host)?.enclosingScrollView?.bounds.height ?? 0) - 7) / 22 + 0.999) }
        settle("切日后勾选圆圈") { buttonCount() >= rowsInView() && editor(host)?.currentLoadedDay == nextDay }
        check(rowsInView() >= 3 && buttonCount() >= rowsInView(), "记录框内每个可见行都有勾选圆圈（\(rowsInView()) 行，圆圈 \(buttonCount())）")
        check(boxInView(), "最小面板未按任何键时，整块记录框已在视野内")
        model.focusTick += 1
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        func revealed() -> Bool {
            guard let e = editor(host) else { return false }
            return boxInView() && caretInView() && panel.firstResponder === e
        }
        settle("切日后按回车 0.3 秒", until: revealed)
        let reusedField = editor(host)
        check(reusedField === field, "切换选中日期复用同一编辑器视图，不销毁重建")
        check(revealed(),
              "最小高度面板切日后按回车直接聚焦，光标行可见")

        // H2.2: Clicking checkbox when NOT editing keeps non-editing focus (Esc stays free) while Cmd+Z undoes
        panel.makeFirstResponder(nil)
        check(!(panel.firstResponder is NSTextView), "测试前处于非编辑态")
        reusedField?.scroll(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let btn = reusedField?.subviews.compactMap { $0 as? NSButton }.sorted { $0.tag < $1.tag }.first
        btn?.performClick(nil)
        check(model.note(nextDay)?.t.hasPrefix("- [x] 明天第1项") == true && !(panel.firstResponder is NSTextView),
              "非编辑态勾选待办不抢文本焦点，Esc 与方向键继续生效")
        model.undoChecklist.send(false)
        check(model.note(nextDay)?.t.hasPrefix("- [ ] 明天第1项") == true, "非编辑态按 Cmd+Z 可撤销刚才的勾选")
        model.undoChecklist.send(true)
        check(model.note(nextDay)?.t.hasPrefix("- [x] 明天第1项") == true, "非编辑态按 Shift+Cmd+Z 可重做勾选")

        // H2.1: Focus clicked at ~120ms is never stolen at 200ms+
        model.select(YMD(2026, 11, 28))
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        reusedField?.focusEnd()
        let focusedAt120 = (panel.firstResponder === reusedField)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        check(focusedAt120 && panel.firstResponder === reusedField, "打开或切日后 120ms 内聚焦编辑框，200ms 后焦点不被夺走")

        // H3.1: Typing ordinary characters inside an existing note does not invalidate AppModel (MonthGrid)
        var modelPublishes = 0
        let sub = model.objectWillChange.sink { modelPublishes += 1 }
        let repl = NSRange(location: NSNotFound, length: 0)
        reusedField?.insertText("甲", replacementRange: repl)
        modelPublishes = 0
        reusedField?.insertText("乙", replacementRange: repl)
        reusedField?.insertText("丙", replacementRange: repl)
        check(modelPublishes == 0 && model.note(YMD(2026, 11, 28))?.t.hasSuffix("甲乙丙") == true,
              "连续输入普通字符不触发整月日历网格重排")
        sub.cancel()

        // H3.4: Switching day during IME markedText commits cleanly to old day without polluting new day
        let nextText = model.note(nextDay)?.t
        reusedField?.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: repl)
        model.select(nextDay)
        host.layoutSubtreeIfNeeded()
        // As above, the new day may arrive a moment later on a slow machine.
        settle("组词中切日") { editor(host)?.currentLoadedDay == nextDay }
        check(reusedField?.hasMarkedText() == false && reusedField?.string.hasPrefix("- [x] 明天第1项") == true,
              "组词中切换日期先结束旧日组词，新日期准确加载自身内容")
        check(model.note(YMD(2026, 11, 28))?.t.hasSuffix("甲乙丙pin") == true && model.note(nextDay)?.t == nextText,
              "未上屏的拼音留在旧日期，不写进新日期")
    }

    static func run(check: (Bool, String) -> Void) {
        let raw = "👩🏽‍🚀 出发\r\n- [X] 已取票\r\n- [ ] 带证件\r\n- [ ] "
        let mixed = Checklist(raw)
        check(mixed.completed == 1 && mixed.total == 2 && mixed.hasReminder, "混排按行统计，空白项目不计数")
        check(mixed.display(forReminder: false) == "👩🏽‍🚀 出发\r\n☑ 已取票\r\n☐ 带证件\r\n☐ ", "列表显示完成状态，不泄露控制语法")
        check(Reminder.preview("- [x] 先前内容\n- [ ] 待办理\n- [x] 隐藏") == "待办理", "通知预览不含已完成的首尾行")
        check(Checklist("- [X] 已完成\n- [ ] \n").hasReminder == false, "没有需提醒的正文")
        let old = "文本 [x] A\n- [ ]缺少空格\n[ ] 原样\n- [a] B\n  - [x] 引用"
        check(Checklist(old).tasks.isEmpty && Checklist(old).display(forReminder: false) == old, "老记录和非标准前缀不改写")
        let data = AppModel.encode(["2026-12-21": Note(t: raw, c: 3)])!
        let file = try! JSONDecoder().decode(NotesFile.self, from: data)
        check(file.v == 2 && file.notes["2026-12-21"]?.t == raw && file.notes["2026-12-21"]?.c == 3, "沿用 v2 原文备份，保留 CRLF、表情及颜色")
        let plain = Checklist("甲\n\n乙\n丙")
        let a = plain.conversion(NSRange(location: 0, length: 5))
        check(plain.text.replacingCharacters(in: a.range, with: a.replacement) == "- [ ] 甲\n- [ ] \n- [ ] 乙\n丙", "批量转换不误带下一行")
        let b = Checklist("标题\n- [x] 带伞\n- [ ] 约车")
        let edit = b.conversion(NSRange(location: 3, length: b.text.length - 3))
        check(edit.replacement == "带伞\n约车", "选中清单批量恢复为文字")
        let trailing = Checklist("标题\n").conversion(NSRange(location: 3, length: 0))
        check(trailing.replacement == "- [ ] " && trailing.selection.location == 9, "文末空行可直接插入待办")

        let engine = LunarEngine()
        var counts = [Int: Int](), valid = true
        for year in 2026...2035 {
            for month in 1...12 {
                let cells = engine.month(year, month)!.displayedCells
                counts[cells.count / 7, default: 0] += 1
                let all = cells.filter(\.inMonth).map(\.d)
                valid = valid && cells.count % 7 == 0 && cells.suffix(7).contains(where: \.inMonth)
                    && all == Array(1...YMD.daysIn(year, month))
            }
        }
        check(valid && counts == [4: 1, 5: 93, 6: 26], "连续 120 个月只显示必要周，日期完整且不重复")

        let view = ChecklistTextView(frame: NSRect(x: 0, y: 0, width: 308, height: 126))
        view.configure()
        let window = SuishiPanel(calendarFrame: NSRect(x: -20000, y: -20000, width: 308, height: 126))
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        var stored = ""
        view.onEdit = { stored = $0 }
        view.load(raw, palette: "xuan")
        check(stored.isEmpty && view.string == raw, "加载不触发一次伪编辑")
        window.makeFirstResponder(view)
        view.layoutSubtreeIfNeeded()
        let boxes = view.subviews.compactMap { $0 as? NSButton }.sorted { $0.tag < $1.tag }
        check(boxes.count == 3, "原生勾选控件覆盖每个标记")
        boxes.first?.performClick(nil)
        check(stored == raw.replacingOccurrences(of: "[X]", with: "[ ]"), "只修改点击的那一行")
        view.performUndo(redo: false)
        check(view.string == raw && stored == raw, "撤销勾选还原原有大小写与换行符")
        view.performUndo(redo: true)
        check(stored == raw.replacingOccurrences(of: "[X]", with: "[ ]"), "重做勾选")
        view.load("甲\n乙", palette: "xuan")
        view.performUndo(redo: false)
        check(view.string == "甲\n乙", "切换记录后不能撤销到别的日期")
        view.selectAll(nil)
        view.toggleList()
        check(stored == "- [ ] 甲\n- [ ] 乙", "多行转换一次写入")
        view.performUndo(redo: false)
        check(stored == "甲\n乙", "一次撤销整批转换")
        view.load("- [x] 👩🏽‍🚀", palette: "xuan")
        view.focusEnd()
        view.insertNewline(nil)
        check(stored == "- [x] 👩🏽‍🚀\n- [ ] ", "已完成行回车新建未完成行")
        view.insertNewline(nil)
        check(stored == "- [x] 👩🏽‍🚀\n", "空行回车退出待办")
        view.toggleList()
        view.deleteBackward(nil)
        check(stored == "- [x] 👩🏽‍🚀\n", "退格一次去除行首标记")
        view.load("- [ ] 取票\n- [x] 买菜", palette: "xuan")
        view.focusEnd()
        let previous = stored
        let useSelection = NSRange(location: NSNotFound, length: 0)
        view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: useSelection)
        check(view.hasMarkedText() && stored == previous, "组词中不保存未上屏的拼音")
        view.insertText("拼", replacementRange: useSelection)
        check(stored == "- [ ] 取票\n- [x] 买菜拼", "选字提交后保存最终汉字")
        view.load("", palette: "xuan")
        for c in "- [ ] 记一笔" { view.insertText(String(c), replacementRange: useSelection) }
        view.layoutSubtreeIfNeeded()
        check(stored == "- [ ] 记一笔" && view.subviews.compactMap { $0 as? NSButton }.count == 1, "逐字输入行首语法变为待办")
        view.load("昨天\r\n- [ ] 取票\n- [x] 买菜", palette: "xuan")
        let start = ("昨天\r\n" as NSString).length + Checklist.width
        view.setSelectedRange(NSRange(location: start + 1, length: 0))
        view.moveToLeftEndOfLine(nil)
        check(view.selectedRange().location == start, "行首快捷键落在勾选框后的可编辑正文")
        view.setSelectedRange(NSRange(location: start, length: 0))
        view.moveLeft(nil)
        check(view.selectedRange().location == 2, "左移跳过行首标记和完整 CRLF 实际位置 \(view.selectedRange().location)")
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.moveRight(nil)
        check(view.selectedRange().location == start, "右移跳过行首标记")
        view.setSelectedRange(NSRange(location: start, length: 0))
        view.insertText("前往", replacementRange: useSelection)
        let end = (view.string as NSString).length
        let attrs = view.textStorage!
        check(attrs.attribute(.foregroundColor, at: start - 1, effectiveRange: nil) as? NSColor == .clear
              && attrs.attribute(.foregroundColor, at: start, effectiveRange: nil) as? NSColor != .clear
              && attrs.attribute(.strikethroughStyle, at: end - 1, effectiveRange: nil) != nil, "局部重绘只隐藏标记，并保留相邻待办的完成样式")
        let long = (1...300).map { "- [ ] 条目\($0)" }.joined(separator: "\n")
        let scroll = NSScrollView(frame: window.contentView!.bounds)
        window.contentView = scroll
        view.autoresizingMask = .width
        scroll.documentView = view
        view.load(long, palette: "xuan")
        view.focusEnd()
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        let last = view.subviews.compactMap { $0 as? NSButton }
        check(last.count < 12 && last.contains { $0.tag == 299 }, "滚到末尾只创建可见行附近的按钮")
        last.first { $0.tag == 299 }?.performClick(nil)
        check(stored == long.replacingOccurrences(of: "[ ] 条目300", with: "[x] 条目300"), "长清单复用按钮不会勾错项目")
        view.scroll(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        check(view.subviews.compactMap { $0 as? NSButton }.contains { $0.tag == 0 }, "滚回开头更新勾选控件")
        check((view.accessibilityChildren() ?? []).contains { ($0 as? NSButton)?.tag == 0 }, "无障碍树暴露待办勾选按钮供屏幕阅读器操作")

        // Carryover pure text helpers: openTasks, togglingTask, removingTasks (LF / CRLF / EOF / consecutive), appendingOpenTasks
        let carryDoc = "会议纪要\r\n- [ ] 寄出合同\r\n- [ ]   \r\n- [X] 已归档\r\n- [ ] 回电话"
        let openItems = Checklist.openTasks(in: carryDoc)
        check(openItems == [Checklist.OpenTask(taskIndex: 0, bodyText: "寄出合同"),
                            Checklist.OpenTask(taskIndex: 3, bodyText: "回电话")],
              "提取未完成待办跳过空白待办与已完成项，保留准确任务序号")

        let toggled = Checklist.togglingTask(in: carryDoc, taskIndex: 3, expectedBody: "回电话")
        check(toggled == "会议纪要\r\n- [ ] 寄出合同\r\n- [ ]   \r\n- [X] 已归档\r\n- [x] 回电话" &&
              Checklist.togglingTask(in: toggled!, taskIndex: 3, expectedBody: "回电话") == carryDoc &&
              Checklist.togglingTask(in: carryDoc, taskIndex: 3, expectedBody: "不匹配") == nil,
              "原日期勾选与撤销保持 CRLF 换行及正文校验")

        let remBoth = Checklist.removingTasks(in: "备注\n- [ ] 甲\n- [ ] 乙", indices: [0, 1])
        check(remBoth.remaining == "备注" && remBoth.removedBodies == ["甲", "乙"],
              "连续删除末尾多项待办不留多余空行")

        let remAll = Checklist.removingTasks(in: "- [ ] 唯一待办", indices: [0])
        check(remAll.remaining == "" && remAll.removedBodies == ["唯一待办"],
              "移走唯一一行待办后正文清空为纯空串")

        let remCRLF = Checklist.removingTasks(in: "- [ ] 头\r\n正文\r\n- [x] 留\r\n- [ ] 尾", indices: [0, 2])
        check(remCRLF.remaining == "正文\r\n- [x] 留" && remCRLF.removedBodies == ["头", "尾"],
              "CRLF 混排移除首尾未完待办保留中间正文与已完成项")

        check(Checklist.appendingOpenTasks(to: "", bodies: ["买茶", "取件"]) == "- [ ] 买茶\n- [ ] 取件" &&
              Checklist.appendingOpenTasks(to: "- [ ] ", bodies: ["买茶"]) == "- [ ] 买茶" &&
              Checklist.appendingOpenTasks(to: "晨会\n- [ ] ", bodies: ["买茶"]) == "晨会\n- [ ] 买茶" &&
              Checklist.appendingOpenTasks(to: "晨会\r\n记录", bodies: ["买茶"]) == "晨会\r\n记录\r\n- [ ] 买茶",
              "顺延追加到今天：复用尾部空白待办占位并继承换行风格")
    }
}
