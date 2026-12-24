import SwiftUI

final class AnniversaryDraft: ObservableObject {
    enum Confirmation { case discard, remove }
    let original: AnniversaryEntry?
    let returnTo: Overlay
    private let initial: Anniversary
    private let initialLead: Int
    @Published var rule: Anniversary
    @Published var lead: Int
    enum Adjustment { case date, period }
    @Published var adjustment: Adjustment?
    @Published var confirmation: Confirmation?
    @Published var error: String?

    init(_ entry: AnniversaryEntry?, day: YMD, store: AnniversaryStore, returnTo: Overlay) {
        let r = entry?.rule ?? Anniversary(start: day)
        let n = entry.map { store.lead($0.event) } ?? -1
        self.returnTo = returnTo
        original = entry
        initial = r
        initialLead = n
        rule = r
        lead = n
    }

    var dirty: Bool { initial != rule || initialLead != lead }
    var protectOnReopen: Bool { dirty || adjustment != nil || error != nil || confirmation != nil }

    func changeCalendar(_ lunar: Bool) {
        guard rule.lunar != lunar, let day = rule.solar,
              let n = CivilMonths.solar.ordinal(day) else { return }
        rule.start = lunar ? CivilMonths.lunar.date(n) : day
        rule.lunar = lunar
    }
}

struct AnniversaryEditor: View {
    @ObservedObject var model: AppModel
    @ObservedObject var draft: AnniversaryDraft
    @ObservedObject var reminders: Reminders
    @FocusState var focus: Bool
    @State private var returned: (from: AnniversaryDraft.Adjustment?, count: Int) = (nil, 0)
    private func refocus(_ f: AnniversaryDraft.Adjustment) -> Int { returned.from == f ? returned.count : 0 }
    private var r: Anniversary { draft.rule }
    private var compact: Bool { model.shownH < 690 }
    private var rowHeight: CGFloat { compact ? 34 : 46 }
    private var dateTitle: String { r.kind == .birthday ? "出生日期" : "起始日" }

    private var dateRow: some View {
        Button { draft.adjustment = .date } label: {
            FormRow(title: dateTitle, symbol: "calendar", height: compact ? 48 : 58, disclosure: true) {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(r.lunar ? "\(r.start.y)年" + r.start.lunarText : r.start.displayDate)
                        .font(T.serif(14)).lineLimit(1)
                    Text(r.conversion).font(.system(size: 11)).foregroundStyle(T.ink2)
                }
            }
        }.buttonStyle(PaperButtonStyle(outset: CGSize(width: 6, height: -3), refocus: refocus(.date), keys: [.space])).hoverBG().accessibilityLabel(dateTitle)
            .accessibilityValue((r.lunar ? "农历\(r.start.y)年" + r.start.lunarText : r.start.displayDate) + "，" + r.conversion)
    }

    private var rules: some View {
        VStack(spacing: 0) {
            FormRow(title: "历法", symbol: "moon", height: rowHeight) {
                PaperSegments(options: [(false, "公历"), (true, "农历")],
                              selection: Binding(get: { r.lunar }, set: draft.changeCalendar), height: 24)
                    .frame(width: 110)
            }
            PaperLine()
            dateRow
            PaperLine()
            Button { draft.adjustment = .period } label: {
                FormRow(title: "重复", symbol: "repeat", height: rowHeight, disclosure: true) {
                    Text(r.frequency).foregroundStyle(T.ink2)
                }
            }.buttonStyle(PaperButtonStyle(outset: CGSize(width: 6, height: -3), refocus: refocus(.period), keys: [.space])).hoverBG().accessibilityLabel("重复").accessibilityValue(r.frequency)
            if r.unit == .year && r.lunar && r.start.m < 0 {
                PaperLine()
                ChoiceRow(title: "无对应闰月", height: rowHeight,
                          options: [(false, "同名普通月"), (true, "跳过该年")], selection: $draft.rule.skipMissingLeap)
            }
            if r.needsDayPolicy {
                PaperLine()
                ChoiceRow(title: "缺少这一天", height: rowHeight,
                          options: [(false, "按月末"), (true, "跳过这次")], selection: $draft.rule.skipMissingDay)
            }
            if r.kind != .other && r.unit == .year {
                PaperLine()
                let title = r.kind == .birthday ? "显示周岁" : "显示周年数"
                FormRow(title: title, symbol: "number", height: rowHeight) {
                    Toggle(title, isOn: $draft.rule.showCount).toggleStyle(SealToggle()).accessibilityLabel(title)
                }
            }
        }.padding(.horizontal, 13).paperCard()
    }

    private func reminderText(_ dates: [Anniversary.Hit]) -> String {
        guard let target = dates.first?.day else { return "暂无可安排的提醒" }
        let day = target.adding(days: -draft.lead)
        guard let fire = Reminder.fire(day, minutes: reminders.minutes), fire > Date() else {
            return "提醒时间已过，本次不补发。"
        }
        return "将于 \(day.displayDate) \(reminders.time) 提醒"
    }

    private func occurrenceRow(_ hit: Anniversary.Hit, first: Bool) -> some View {
        let n = CivilMonths.solar.ordinal(hit.day)!
        let distance = CivilMonths.solar.ordinal(model.today).map { n - $0 }
        let relative = distance.map { $0 == 0 ? "今天" : "\($0) 天后" } ?? ""
        let weekday = String(Array("一二三四五六日")[n % 7])
        return HStack(spacing: 8) {
            Text(hit.day.displayDate).font(T.serif(first ? 16 : 14, first ? .bold : .semibold))
                .frame(width: compact ? 127 : 136, alignment: .leading)
            Text("周" + weekday).foregroundStyle(T.ink2).font(.system(size: 11))
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(hit.count.isEmpty ? relative : hit.count)
                    .font(.system(size: 12, weight: first ? .medium : .regular))
                if !hit.reason.isEmpty {
                    Text(hit.reason).font(.system(size: 10)).foregroundStyle(T.green)
                }
            }
        }.foregroundStyle(first ? T.red : T.ink).frame(minHeight: compact ? 30 : 44)
    }

    private var preview: some View {
        let dates = r.hits(from: model.today)
        return VStack(spacing: compact ? 7 : 17) {
            VStack(alignment: .leading, spacing: 0) {
                ChoiceRow(title: "本机提醒", symbol: "bell", height: rowHeight,
                          options: [(-1, "不提醒"), (0, "当天"), (1, "提前一天"), (7, "提前一周")], selection: $draft.lead)
                if draft.lead >= 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(reminderText(dates)).foregroundStyle(T.red)
                        Text("仅此 Mac · 通知隐藏纪念日名称").foregroundStyle(T.ink2)
                    }.font(.system(size: 11)).padding(.bottom, 9)
                }
            }.padding(.horizontal, 13).paperCard()
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title: r.unit == .once ? "这一次" : (dates.count == 3 ? "接下来三次" : "接下来的日期"),
                             hint: r.lunar ? "公历日期" : "")
                    .padding(.bottom, compact ? 5 : 9)
                PaperLine()
                ForEach(dates) { hit in
                    occurrenceRow(hit, first: hit == dates.first)
                    if hit != dates.last { PaperLine() }
                }
                if dates.isEmpty {
                    Text(r.unit == .once ? "日期已过，仍可保存。" : "至 2099 年没有下一次，仍可保存。")
                        .font(.system(size: 12)).foregroundStyle(T.ink2).padding(.vertical, 10)
                }
            }
        }
    }

    private var changed: Bool { draft.original.map { !model.anniversaries.entries.contains($0) } ?? false }

    private func submit() {
        guard draft.adjustment == nil, draft.confirmation == nil, r.valid else { return }
        save(changed ? nil : draft.original)
    }

    private func save(_ replacement: AnniversaryEntry?) {
        var rule = r
        rule.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try model.anniversaries.save(rule, replacing: replacement, lead: draft.lead)
            model.finishEditing(jumpTo: rule.hits(from: model.today, limit: 1).first?.day ?? rule.solar)
        } catch { draft.error = error.localizedDescription }
    }

    @ViewBuilder private var footer: some View {
        if let prompt = draft.confirmation {
            VStack(alignment: .leading, spacing: 6) {
                Text(prompt == .remove ? "删除这条规则的所有日期和提醒？每天的记录会保留。" : "放弃本次修改？")
                    .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                HStack {
                    TextButton(title: "继续编辑", color: T.ink, start: true) { draft.confirmation = nil }.padding(.leading, -7)
                    Spacer()
                    TextButton(title: prompt == .remove ? "确认删除" : "放弃修改", color: T.red) {
                        if prompt == .remove, let item = draft.original {
                            do { try model.anniversaries.remove(item) }
                            catch { draft.error = error.localizedDescription; draft.confirmation = nil; return }
                        }
                        model.finishEditing()
                    }
                }
            }
        } else {
            if changed {
                Text("此项已在其他地方更改，可另存一份。").font(.system(size: 11)).foregroundStyle(T.red)
            }
            HStack {
                if draft.original != nil && !changed {
                    TextButton(title: "删除纪念日", color: T.red) { draft.confirmation = .remove }.padding(.leading, -7)
                }
                Spacer()
                TextButton(title: "取消", color: T.ink2) { model.closeOverlay() }
                Button(changed ? "另存一份" : "保存") { submit() }
                    .buttonStyle(SealButton()).disabled(!r.valid)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverlayHeader(model: model)
            form
        }
            .onReturn(perform: submit)
            .padding(16)
            .disabled(draft.adjustment != nil)
            // Otherwise focus falls to the name field with everything selected, and typing would replace it.
            .onChange(of: draft.adjustment) { old, new in if new == nil { returned = (old, returned.count + 1) } }
            .accessibilityHidden(draft.adjustment != nil)
            .overlay {
                if let field = draft.adjustment {
                    AnniversaryAdjustment(draft: draft, field: field)
                }
            }
    }

    @ViewBuilder private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 7 : 14) {
                HStack(alignment: .bottom, spacing: 2) {
                    TextField("纪念日名称", text: $draft.rule.name, prompt: Text(""))
                        .modifier(PaperPrompt(prompt: "纪念日名称", text: draft.rule.name))
                        .font(T.serif(compact ? 20 : 22, .regular)).textFieldStyle(.plain).focused($focus)
                        .padding(.bottom, 6)
                        .overlay(alignment: .bottom) { PaperLine() }
                    PlumSprig().frame(width: compact ? 52 : 82)
                }
                if r.name.count > 60 { Text("名称最多 60 个字符").foregroundStyle(T.red).font(.caption) }
                PaperSegments(options: [(Anniversary.Kind.anniversary, "纪念日"), (.birthday, "生日"), (.other, "其他")],
                              selection: $draft.rule.kind, height: compact ? 26 : 32)
                rules
                preview
            }.padding(.horizontal, 1).padding(.bottom, 20)
        }.scrollIndicators(.never).modifier(SoftBottom())
            // A turn later: set while the page is being inserted, the focus request is dropped.
            .onAppear { if draft.original == nil { DispatchQueue.main.async { focus = true } } }
        if let error = draft.error {
            Text(error).font(.system(size: 11)).foregroundStyle(T.red)
            if !model.anniversaries.available {
                TextButton(title: "重读文件，保留草稿", color: T.red) {
                    model.anniversaries.reload()
                    draft.error = model.anniversaries.localIssue
                }
            }
        }
        if model.pendingReminder != nil {
            Text("结束编辑后将打开刚才的通知。").font(.system(size: 11)).foregroundStyle(T.ink2)
        }
        VStack(spacing: 5) { footer }.paperFooter()
    }
}

struct AnniversaryList: View {
    @ObservedObject var model: AppModel
    @ObservedObject var reminders: Reminders
    private var store: AnniversaryStore { model.anniversaries }

    private var upcoming: [(AnniversaryEntry, Anniversary.Hit?)] {
        let past = YMD(2100, 1, 1)
        var items: [(AnniversaryEntry, Anniversary.Hit?)] = []
        for item in store.entries {
            let hit = item.rule.hits(from: model.today, limit: 1).first
            items.append((item, hit))
        }
        items.sort { left, right in
            let a = left.1?.day ?? past
            let b = right.1?.day ?? past
            return a == b ? left.0.rule.name < right.0.rule.name : a < b
        }
        return items
    }

    var body: some View {
        let rows = upcoming
        let groups = Dictionary(grouping: store.entries, by: \.event)
        let firstPast = rows.first { $0.1 == nil }?.0.id
        if let error = store.localIssue {
            VStack(alignment: .leading, spacing: 10) {
                Text(error).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.red)
                    .fixedSize(horizontal: false, vertical: true)
                Text("为保护已有数据，岁时已暂停纪念日写入与覆盖，原文件仍完整保留在本机。可检查文件后重新读取。")
                    .font(.system(size: 11.5)).foregroundStyle(T.ink2).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("重新读取") { store.reload() }.buttonStyle(SealButton())
                    TextButton(title: "打开数据文件夹", color: T.ink2, size: 12) {
                        NSWorkspace.shared.open(store.local.deletingLastPathComponent())
                    }
                }.padding(.top, 2)
            }.padding(14).paperCard()
            Spacer(minLength: 0)
        } else {
            if let error = store.cloudIssue {
                TextButton(title: error + " · 重试", color: T.red) { store.sync(force: true) }
            }
            if reminders.hasAlarms {
                HStack {
                    if reminders.blocked {
                        Text("请在系统设置中允许通知").foregroundStyle(T.red)
                    } else if let date = reminders.nextAnniversary {
                        Text("下次提醒 · ") + Text(date, format: .dateTime.month().day().hour().minute())
                    } else {
                        Text(reminders.busy ? "正在核对提醒…" : "暂无已安排的纪念日提醒")
                    }
                    Spacer()
                    TextButton(title: "提醒设置", color: T.red) {
                        model.reminderSettings = true
                        model.overlay = .settings
                    }.padding(.trailing, -7)
                }.font(.system(size: 11)).foregroundStyle(T.ink2).padding(.bottom, 10)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    if rows.isEmpty {
                        PlumSprig().frame(width: 108).frame(maxWidth: .infinity).padding(.top, 32)
                        Text("还没有纪念日").font(T.serif(19)).frame(maxWidth: .infinity)
                        Text("记下生日或重要的日子。\n支持农历，也能按周、月、年重复。")
                            .multilineTextAlignment(.center).lineSpacing(4).frame(maxWidth: .infinity)
                            .font(.system(size: 12)).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
                    } else if rows.first?.1 != nil {
                        SectionTitle(title: "即将到来", hint: "按下次日期排序")
                    }
                    ForEach(rows, id: \.0.id) { entry, hit in
                        if entry.id == firstPast { SectionTitle(title: "没有后续日期") }
                        itemRow(entry, hit, conflict: (groups[entry.event]?.count ?? 0) > 1)
                    }
                }.padding(.bottom, 20)
            }.scrollIndicators(.never).modifier(SoftBottom())
            VStack(alignment: .leading, spacing: 8) {
                if rows.isEmpty {
                    Text("导入仅支持岁时导出的纪念日备份（.json）")
                        .font(.system(size: 11)).foregroundStyle(T.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    TextButton(title: "导入", color: T.ink2) { AppDelegate.shared?.backup(.anniversaries, export: false) }
                        .padding(.leading, -7)
                        .help(AppDelegate.Backup.anniversaries.instructions)
                    TextButton(title: "导出", color: T.ink2) { AppDelegate.shared?.backup(.anniversaries, export: true) }
                        .disabled(rows.isEmpty)
                    Spacer()
                    Button("新建纪念日") { model.editAnniversary() }.buttonStyle(SealButton())
                }
            }.paperFooter()
        }
    }

    private func itemRow(_ entry: AnniversaryEntry, _ hit: Anniversary.Hit?, conflict: Bool) -> some View {
        HStack(spacing: 3) {
            Button {
                if let target = hit?.day ?? entry.rule.solar { model.jump(to: target) }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(entry.rule.name).font(T.serif(16)).lineLimit(1).help(entry.rule.name)
                        Spacer(minLength: 3)
                        Text(hit?.day.displayDate ?? "已过").font(.system(size: 12)).foregroundStyle(T.red).fixedSize()
                    }
                    Text(entry.rule.description + alarmLabel(store.lead(entry.event)))
                        .font(.system(size: 11)).foregroundStyle(T.ink2)
                    if conflict {
                        Text("有不同版本，已分别保留").foregroundStyle(T.red).font(.caption)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.paper)
            IconButton(system: "pencil") { model.editAnniversary(entry) }
                .accessibilityLabel("编辑" + entry.rule.name)
        }.padding(12).paperCard()
    }

    private func alarmLabel(_ n: Int) -> String {
        switch n {
        case 0: return " · 当天提醒"
        case 1: return " · 提前一天提醒"
        case 7: return " · 提前一周提醒"
        default: return ""
        }
    }
}

struct DayAnniversaries: View {
    @ObservedObject var model: AppModel
    let day: YMD
    var body: some View {
        ForEach(model.anniversaries.on(day), id: \.0.id) { entry, hit in
            Button { model.editAnniversary(entry) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bookmark")
                    Text(entry.rule.name).lineLimit(1).fontWeight(.medium)
                    Spacer(minLength: 1)
                    Text(hit.reason).foregroundStyle(T.ink2)
                    Text(hit.count)
                    Image(systemName: "chevron.right").font(.system(size: 10))
                }.font(.system(size: 12)).foregroundStyle(T.red)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(T.redSoft))
            }.buttonStyle(.paper).padding(.top, 7).help(entry.rule.description)
        }
    }
}
