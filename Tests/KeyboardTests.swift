import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Every step of the no-mouse route, driven through the same handler as real key presses.
@MainActor enum KeyboardTests {
    static func run(check: (Bool, String) -> Void) {
        let delegate = AppDelegate()
        let model = delegate.model
        model.welcome = false
        let size = CGSize(width: model.panelW, height: model.panelH)
        let host = NSHostingView(rootView: RootView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        let panel = SuishiPanel(calendarFrame: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size))
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        panel.orderFrontRegardless()
        delegate.panel = panel
        defer { panel.orderOut(nil) }

        func spin(_ t: Double = 0.08) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
        func find<V: NSView>(_ v: NSView, _ type: V.Type) -> V? {
            if let hit = v as? V { return hit }
            for child in v.subviews { if let hit = find(child, type) { return hit } }
            return nil
        }
        @discardableResult func press(_ code: Int, _ chars: String = "", _ flags: NSEvent.ModifierFlags = []) -> Bool {
            let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                     windowNumber: panel.windowNumber, context: nil, characters: chars,
                                     charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(code))!
            defer { spin() }
            return delegate.handleKey(e)
        }
        func editor() -> ChecklistTextView? { find(host, ChecklistTextView.self) }
        spin(0.3)

        // pages
        press(kVK_ANSI_F, "f", .command)
        check(model.overlay == .notes, "⌘F 打开全部记录")
        press(kVK_Escape)
        check(model.overlay == .none, "一次 Esc 离开空搜索")
        press(kVK_ANSI_F, "F", [.command, .capsLock])
        check(model.overlay == .notes, "大写锁定时 ⌘F 仍有效")
        press(kVK_Escape)
        press(kVK_ANSI_T, "T", [.command, .shift])
        check(model.overlay == .picker, "⇧⌘T 打开跳转")
        press(kVK_Escape)
        check(!press(kVK_ANSI_Q, "Q", [.command, .shift]) && !press(kVK_ANSI_W, "W", [.command, .shift]),
              "⇧⌘Q、⇧⌘W 不会误退出或收起")

        // arrows, as in Calendar
        model.select(YMD(2026, 1, 31))
        press(kVK_RightArrow)
        check(model.selected == YMD(2026, 2, 1) && model.viewM == 2, "→ 后一天，跨月时月历跟着翻")
        press(kVK_LeftArrow)
        check(model.selected == YMD(2026, 1, 31) && model.viewM == 1, "← 前一天")
        press(kVK_RightArrow, "", .option)
        check(model.selected == YMD(2026, 2, 1), "旧习惯 ⌥→ 仍是后一天")
        press(kVK_LeftArrow, "", [.command, .numericPad, .function])
        check(model.viewM == 1 && model.selected == YMD(2026, 2, 1), "⌘← 上个月，选中日期不变")
        press(kVK_RightArrow, "", [.shift, .numericPad, .function])
        check(model.viewY == 2027 && model.viewM == 1, "⇧→ 下一年")
        model.overlay = .settings
        check(!press(kVK_RightArrow, "", .command) && model.viewM == 1, "打开页面时 ⌘→ 不会翻动后面的月历")
        press(kVK_Escape)

        // turning months, then stepping by week
        model.select(YMD(2026, 1, 31))
        press(kVK_RightArrow, "", .command)
        press(kVK_DownArrow)
        check(model.selected == YMD(2026, 2, 28) && model.viewM == 2, "翻月后按 ↓ 落在正在看的月份，不跳回原月")
        press(kVK_DownArrow)
        check(model.selected == YMD(2026, 3, 7), "落位后按 ↓ 正常前进一周")

        // unsaved anniversary: Esc asks, Esc again goes on editing, neither loses the draft
        press(kVK_ANSI_N, "n", .command)
        check(model.overlay == .anniversaryEditor && model.anniversaryDraft != nil, "⌘N 新建纪念日")
        model.anniversaryDraft?.rule.name = "妈妈生日"
        press(kVK_Escape)
        check(model.anniversaryDraft?.confirmation == .discard, "有修改时 Esc 先询问")
        press(kVK_Escape)
        check(model.anniversaryDraft?.rule.name == "妈妈生日" && model.anniversaryDraft?.confirmation == nil, "再按 Esc 继续编辑")
        press(kVK_ANSI_F, "f", .command)
        check(model.overlay == .anniversaryEditor, "未保存的纪念日不会被快捷键盖住")
        model.anniversaryDraft?.confirmation = .remove
        press(kVK_Escape)
        check(model.anniversaryDraft != nil && model.anniversaryDraft?.confirmation == nil, "删除确认时 Esc 只取消删除")
        model.finishEditing()
        KeyFocus.shared.show(false)      // the running app does this when a page closes
        spin()

        // popovers own their keys
        model.popoverOpen = true
        let before = model.selected
        check(!press(kVK_Escape) && !press(kVK_LeftArrow) && !press(kVK_RightArrow, "", .command) && !press(kVK_Return) && panel.isVisible && model.selected == before,
              "气泡打开时，Esc、方向键与回车不会作用到后面的日历")
        model.popoverOpen = false

        // checking the line at the caret
        let day = YMD(2026, 3, 9)
        model.setNote(day, text: "买菜\n- [ ] 葱\n- [x] 姜\n- [ ] 蒜")
        model.select(day)
        spin(0.2)
        press(kVK_Return)
        spin(0.3)
        check(panel.firstResponder === editor(), "回车进入记录")
        check(!press(kVK_LeftArrow, "", .command) && !press(kVK_LeftArrow) && model.selected == day && model.viewM == 3,
              "写记录时 ← 与 ⌘← 只移动光标，不换日期")
        press(kVK_ANSI_U, "U", [.command, .shift])
        check(model.note(day)?.t == "买菜\n- [ ] 葱\n- [x] 姜\n- [x] 蒜", "⇧⌘U 勾选光标所在行")
        press(kVK_ANSI_Z, "z", .command)
        check(model.note(day)?.t == "买菜\n- [ ] 葱\n- [x] 姜\n- [ ] 蒜", "⌘Z 撤销勾选")
        check(editor()?.selectedRange() == NSRange(location: ((editor()?.string ?? "") as NSString).length, length: 0), "撤销后只留光标，接着打字不会覆盖待办")
        editor()?.selectAll(nil)
        press(kVK_ANSI_U, "U", [.command, .shift])
        check(model.note(day)?.t == "买菜\n- [x] 葱\n- [x] 姜\n- [x] 蒜", "选中多行时先全部完成，普通文字不变")
        press(kVK_ANSI_U, "U", [.command, .shift])
        check(model.note(day)?.t == "买菜\n- [ ] 葱\n- [ ] 姜\n- [ ] 蒜", "再按一次全部恢复")
        editor()?.setSelectedRange(NSRange(location: 1, length: 0))
        press(kVK_ANSI_U, "U", [.command, .shift])
        check(model.note(day)?.t == "买菜\n- [ ] 葱\n- [ ] 姜\n- [ ] 蒜", "光标在普通文字上时 ⇧⌘U 不改动")

        // input method
        editor()?.focusEnd()
        editor()?.setMarkedText("jiang", selectedRange: NSRange(location: 5, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        check(!press(kVK_Escape) && !press(kVK_Return) && !press(kVK_ANSI_U, "U", [.command, .shift]) && editor()?.hasMarkedText() == true,
              "拼音未上屏时，所有按键都归输入法")
        delegate.hidePanel()
        check(model.note(day)?.t.hasSuffix("蒜jiang") == true && !model.needsSave, "拼音打到一半收起面板，已输入的内容会保存")

        // typed destinations
        check(PickerOverlay.parse("２０２７／２／５", defaultYear: 2026) == YMD(2027, 2, 5) &&
              PickerOverlay.parse("2月5日", defaultYear: 2026) == YMD(2026, 2, 5) &&
              PickerOverlay.parse("2。5", defaultYear: 2026) == YMD(2026, 2, 5) &&
              PickerOverlay.parse("2/30", defaultYear: 2026) == nil, "全角数字与中文标点也能跳转，无效日期不放行")
        model.viewY = 2026
        let picker = PickerOverlay(model: model)
        check(picker.named("冬至") == YMD(2026, 12, 22) && picker.named(" 中秋 ") == YMD(2026, 9, 25) &&
              picker.named("") == nil && picker.named("没有") == nil, "输入节日或节气名字直接跳转")
    }

    /// Small text in every theme must stay readable: 4.5:1 against the paper and the card.
    static func contrast(check: (Bool, String) -> Void) {
        func part(_ v: UInt32) -> Double { let c = Double(v & 255) / 255; return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func light(_ h: UInt32) -> Double { 0.2126 * part(h >> 16) + 0.7152 * part(h >> 8) + 0.0722 * part(h) }
        func ratio(_ a: UInt32, _ b: UInt32) -> Double { let x = light(a), y = light(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
        for p in Palette.all where !p.system {
            for (name, s) in [("浅色", p.light), ("深色", p.dark)] {
                let worst = [s.ink, s.ink2, s.mute, s.red, s.green].flatMap { [ratio($0, s.paper), ratio($0, s.card)] }.min()!
                check(worst >= 4.5 && ratio(s.paper, s.red) >= 4.5 && ratio(s.ink2, s.paper) > ratio(s.mute, s.paper) + 0.8,
                      "\(p.name)\(name)：小字对比度不低于 4.5，且主次分明（最低 \(String(format: "%.2f", worst))）")
            }
        }
    }
}
