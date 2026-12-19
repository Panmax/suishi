import SwiftUI

final class AnniversaryDraft: ObservableObject {
    enum Confirmation { case discard, remove }
    let original: AnniversaryEntry?
    let returnTo: Overlay
    private let initial: Anniversary
    private let initialLead: Int
    @Published var rule: Anniversary
    @Published var lead: Int
    @Published var yearText: String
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
        yearText = String(r.start.y)
    }

    var dirty: Bool { initial != rule || initialLead != lead || yearText != String(initial.start.y) }

    func changeCalendar(_ lunar: Bool) {
        guard rule.lunar != lunar, let day = rule.solar,
              let n = CivilMonths.solar.ordinal(day) else { return }
        rule.start = lunar ? CivilMonths.lunar.date(n) : day
        rule.lunar = lunar
        yearText = String(rule.start.y)
    }
}

struct AnniversaryEditor: View {
    @ObservedObject var model: AppModel
    @ObservedObject var draft: AnniversaryDraft
    @ObservedObject var reminders: Reminders
    @FocusState var focus: Bool
    private var r: Anniversary { draft.rule }
    private var months: [Int] { r.calendar.year(r.start.y).map(\.number) }
    private var length: Int { r.calendar.year(r.start.y).first { $0.number == r.start.m }?.length ?? 0 }

    private func line<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 5) {
            Text(title).foregroundStyle(T.ink2)
            Spacer(minLength: 1)
            content()
        }.frame(minHeight: 31).font(.system(size: 12.5)).controlSize(.small)
    }

    private var dateFields: some View {
        Group {
            line("历法") {
                Picker("历法", selection: Binding(get: { r.lunar }, set: draft.changeCalendar)) {
                    Text("公历").tag(false)
                    Text("农历").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 146).disabled(r.solar == nil)
            }
            line(r.kind == .birthday ? "出生日期" : "起始日") {
                TextField("年份", text: Binding(get: { draft.yearText }, set: {
                    draft.yearText = $0
                    draft.rule.start.y = Int($0) ?? 0
                })).frame(width: 48).multilineTextAlignment(.center)
                Text("年")
                Picker("月", selection: $draft.rule.start.m) {
                    if !months.contains(r.start.m) { Text("选月").tag(r.start.m) }
                    ForEach(months, id: \.self) { m in
                        Text(r.lunar ? CivilMonths.monthText(m) : "\(m)月").tag(m)
                    }
                }.labelsHidden().frame(width: 77)
                Picker("日", selection: $draft.rule.start.d) {
                    if r.start.d > length { Text("选日").tag(r.start.d) }
                    ForEach(0..<length, id: \.self) { i in
                        Text(r.lunar ? CivilMonths.dayNames[i] : "\(i+1)日").tag(i+1)
                    }
                }.labelsHidden().frame(width: 67)
            }
        }
    }

    private var repeatFields: some View {
        Group {
            line("重复") {
                if r.unit != .once {
                    Stepper("每 \(r.interval)", value: $draft.rule.interval, in: 1...99)
                        .fixedSize().monospacedDigit()
                }
                Picker("重复单位", selection: $draft.rule.unit) {
                    Text("年").tag(Anniversary.Unit.year)
                    Text("个月").tag(Anniversary.Unit.month)
                    Text("周").tag(Anniversary.Unit.week)
                    Text("不重复").tag(Anniversary.Unit.once)
                }.labelsHidden().frame(width: 93)
            }
            if r.unit == .year && r.lunar && r.start.m < 0 {
                line("没有" + CivilMonths.monthText(r.start.m) + "时") {
                    Picker("无闰月时", selection: $draft.rule.skipMissingLeap) {
                        Text("同名普通月").tag(false)
                        Text("跳过该年").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
            }
            if r.needsDayPolicy {
                line("当月没有这一天") {
                    Picker("缺日时", selection: $draft.rule.skipMissingDay) {
                        Text("按月末").tag(false)
                        Text("跳过这次").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
            }
            if r.kind != .other && r.unit == .year {
                line(r.kind == .birthday ? "显示周岁" : "显示周年数") {
                    Toggle("显示年数", isOn: $draft.rule.showCount).labelsHidden().toggleStyle(SealToggle())
                }
            }
            line("这台 Mac 提醒") {
                Picker("这台 Mac 提醒", selection: $draft.lead) {
                    Text("不提醒").tag(-1)
                    Text("当天").tag(0)
                    Text("提前一天").tag(1)
                    Text("提前一周").tag(7)
                }.labelsHidden().frame(width: 119)
            }
        }
    }

    private func conversion(_ day: YMD) -> String {
        if r.lunar { return "对应公历 " + day.displayDate }
        let other = CivilMonths.lunar.date(CivilMonths.solar.ordinal(day)!)
        return "对应农历 \(other.y)年" + other.lunarText
    }

    private func reminderText(_ dates: [Anniversary.Hit]) -> String {
        guard let target = dates.first?.day else { return "暂无可安排的提醒" }
        let day = target.adding(days: -draft.lead)
        guard let fire = Reminder.fire(day, minutes: reminders.minutes), fire > Date() else {
            return "提醒时间已过，本次不补发。"
        }
        return "将于 \(day.displayDate) \(reminders.time) 提醒"
    }

    private func occurrenceRow(_ hit: Anniversary.Hit) -> some View {
        HStack(spacing: 5) {
            Text(hit.day.displayDate).monospacedDigit()
            Text(hit.reason).foregroundStyle(T.green).font(.system(size: 10.5))
            Spacer(minLength: 0)
            Text(hit.count).foregroundStyle(T.ink2)
        }
    }

    @ViewBuilder private var preview: some View {
        if let solar = r.solar {
            let dates = r.hits(from: model.today)
            VStack(alignment: .leading, spacing: 7) {
                Text(conversion(solar)).foregroundStyle(T.ink2)
                if r.unit != .once {
                    Text(dates.count == 3 ? "接下来三次" : "接下来的日期").fontWeight(.medium)
                }
                ForEach(dates) { hit in occurrenceRow(hit) }
                if dates.isEmpty {
                    Text(r.unit == .once ? "日期已过，仍可保存。" : "至 2099 年没有下一次，仍可保存。").foregroundStyle(T.ink2)
                }
                if draft.lead >= 0 {
                    Text(reminderText(dates)).foregroundStyle(T.red)
                    Text("仅此 Mac · 通知隐藏纪念日名称").font(.system(size: 11)).foregroundStyle(T.ink2)
                }
            }.font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(T.card))
        } else {
            Text("请选择有效日期，对应的公历须在 1901 至 2099 年间。").font(.system(size: 12)).foregroundStyle(T.red)
        }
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
                    TextButton(title: "继续编辑", color: T.ink) { draft.confirmation = nil }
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
            let changed = draft.original.map { !model.anniversaries.entries.contains($0) } ?? false
            if changed {
                Text("此项已在其他地方更改，可另存一份。").font(.system(size: 11)).foregroundStyle(T.red)
            }
            HStack {
                if draft.original != nil && !changed {
                    TextButton(title: "删除纪念日", color: T.red) { draft.confirmation = .remove }
                }
                Spacer()
                TextButton(title: "取消", color: T.ink2) { model.closeOverlay() }
                Button(changed ? "另存一份" : "保存") { save(changed ? nil : draft.original) }
                    .buttonStyle(.borderedProminent).tint(T.red).disabled(!r.valid)
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                TextField("纪念日名称", text: $draft.rule.name)
                    .font(T.serif(19)).textFieldStyle(.plain).focused($focus)
                    .padding(10).background(RoundedRectangle(cornerRadius: 9).fill(T.card))
                if r.name.count > 60 { Text("名称最多 60 个字符").foregroundStyle(T.red).font(.caption) }
                line("类型") {
                    Picker("类型", selection: $draft.rule.kind) {
                        Text("纪念日").tag(Anniversary.Kind.anniversary)
                        Text("生日").tag(Anniversary.Kind.birthday)
                        Text("其他").tag(Anniversary.Kind.other)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                dateFields
                repeatFields
                preview
            }.padding(.horizontal, 2).padding(.bottom, 10)
        }.scrollIndicators(.never).onAppear { if draft.original == nil { focus = true } }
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
        footer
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
        if let error = store.localIssue {
            Text(error).foregroundStyle(T.red)
            Button("重新读取") { store.reload() }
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
                    }
                }.font(.system(size: 11)).foregroundStyle(T.ink2)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if rows.isEmpty {
                        Text("还没有纪念日").font(T.serif(19)).padding(.top, 25)
                        Text("记下生日或重要的日子。支持农历，也能按周、月、年重复。")
                            .font(.system(size: 12)).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(rows, id: \.0.id) { entry, hit in
                        itemRow(entry, hit, conflict: (groups[entry.event]?.count ?? 0) > 1)
                    }
                }
            }.scrollIndicators(.never)
            HStack {
                TextButton(title: "导入") { AppDelegate.shared?.anniversaryBackup(export: false) }
                TextButton(title: "导出") { AppDelegate.shared?.anniversaryBackup(export: true) }.disabled(rows.isEmpty)
                Spacer()
                Button("新建纪念日") { model.editAnniversary() }.buttonStyle(.borderedProminent).tint(T.red)
            }.padding(.top, 8)
        }
    }

    private func itemRow(_ entry: AnniversaryEntry, _ hit: Anniversary.Hit?, conflict: Bool) -> some View {
        HStack(spacing: 3) {
            Button {
                if let target = hit?.day ?? entry.rule.solar { model.jump(to: target) }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(entry.rule.name).font(T.serif(15)).lineLimit(1)
                        Spacer(minLength: 3)
                        Text(hit?.day.displayDate ?? "已过").font(.system(size: 11)).foregroundStyle(T.red)
                    }
                    Text(entry.rule.description + alarmLabel(store.lead(entry.event)))
                        .font(.system(size: 11)).foregroundStyle(T.ink2)
                    if conflict {
                        Text("有不同版本，已分别保留").foregroundStyle(T.red).font(.caption)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            IconButton(system: "pencil") { model.editAnniversary(entry) }
                .accessibilityLabel("编辑" + entry.rule.name)
        }.padding(10).background(RoundedRectangle(cornerRadius: 10).fill(T.card))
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
            }.buttonStyle(.plain).padding(.top, 7).help(entry.rule.description)
        }
    }
}
