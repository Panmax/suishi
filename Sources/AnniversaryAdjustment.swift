import SwiftUI

extension Anniversary {
    var conversion: String {
        guard let solar, let n = CivilMonths.solar.ordinal(solar) else { return "" }
        if lunar { return "公历 " + solar.displayDate }
        let other = CivilMonths.lunar.date(n)
        return "农历 " + (other.y == solar.y ? "" : "\(other.y)年") + other.lunarText
    }
}

/// Edits are staged separately. A temporarily invalid date (e.g. changing
/// the year of a leap month) must never enter the saved rule or its preview.
struct AnniversaryAdjustment: View {
    @ObservedObject var draft: AnniversaryDraft
    let field: AnniversaryDraft.Adjustment
    @State private var pending: Anniversary
    @FocusState private var editing: Bool
    @State private var year: String
    @State private var interval: String

    init(draft: AnniversaryDraft, field: AnniversaryDraft.Adjustment) {
        self.draft = draft
        self.field = field
        _pending = State(initialValue: draft.rule)
        _year = State(initialValue: String(draft.rule.start.y))
        _interval = State(initialValue: String(draft.rule.interval))
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.21).contentShape(Rectangle())
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text(field == .date ? (pending.kind == .birthday ? "出生日期" : "起始日") : "重复规则")
                        .font(T.serif(18, .bold))
                    Spacer()
                    IconButton(system: "xmark") { draft.adjustment = nil }.accessibilityLabel("关闭")
                }
                if field == .date { dateFields } else { periodFields }
                HStack {
                    Spacer()
                    TextButton(title: "取消", color: T.ink2, size: 13) { draft.adjustment = nil }
                    Button("确定", action: apply).buttonStyle(SealButton()).disabled(!valid)
                }.paperFooter()
            }.padding(16).frame(maxWidth: 328)
                .background(RoundedRectangle(cornerRadius: 16).fill(T.paper)
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 6))
                .padding(13)
                .onReturn(perform: apply)
        }.accessibilityAddTraits(.isModal).onAppear { DispatchQueue.main.async { editing = true } }
    }

    private var valid: Bool {
        if field == .date { return pending.solar != nil }
        return pending.unit == .once || (1...99).contains(Int(interval) ?? 0)
    }

    private func apply() {
        guard valid else { return }
        if field == .period {
            draft.rule.unit = pending.unit
            draft.rule.interval = pending.unit == .once ? 1 : Int(interval)!
        } else {
            draft.rule.start = pending.start
        }
        draft.adjustment = nil
    }

    private var dateFields: some View {
        let lunar = pending.lunar
        let months = pending.calendar.year(pending.start.y)
        let length = months.first { $0.number == pending.start.m }?.length ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            Text(lunar ? "农历" : "公历").foregroundStyle(T.ink2)
            HStack(spacing: 8) {
                TextField("年份", text: Binding(get: { year }, set: {
                    year = $0
                    pending.start.y = Int($0) ?? 0
                })).textFieldStyle(.plain).multilineTextAlignment(.center).frame(width: 57)
                    .padding(.vertical, 7).paperCard().focused($editing)
                Text("年")
                Picker("月", selection: $pending.start.m) {
                    if length == 0 { Text("选月").tag(pending.start.m) }
                    ForEach(months.map(\.number), id: \.self) { number in
                        Text(lunar ? CivilMonths.monthText(number) : "\(number)月").tag(number)
                    }
                }.labelsHidden()
                    .keyMenu(months.map { ($0.number, lunar ? CivilMonths.monthText($0.number) : "\($0.number)月") },
                             selection: $pending.start.m, radius: 6)
                    .disabled(months.isEmpty)
                Picker("日", selection: $pending.start.d) {
                    if pending.start.d > length { Text("选日").tag(pending.start.d) }
                    ForEach(0..<length, id: \.self) { i in
                        Text(lunar ? CivilMonths.dayNames[i] : "\(i + 1)日").tag(i + 1)
                    }
                }.labelsHidden()
                    .keyMenu((0..<length).map { ($0 + 1, lunar ? CivilMonths.dayNames[$0] : "\($0 + 1)日") },
                             selection: $pending.start.d, radius: 6)
                    .disabled(length == 0)
            }
            Text(valid ? pending.conversion : "请选有效日期，对应公历须在 1901 至 2099 年间。")
                .font(.system(size: 12)).foregroundStyle(valid ? T.ink2 : T.red)
                .fixedSize(horizontal: false, vertical: true)
        }.tint(T.red)
    }

    private var periodFields: some View {
        VStack(alignment: .leading, spacing: 13) {
            PaperSegments(options: [(Anniversary.Unit.year, "年"), (.month, "月"), (.week, "周"), (.once, "不重复")],
                          selection: $pending.unit)
            if pending.unit != .once {
                HStack {
                    Text("每")
                    TextField("间隔", text: $interval).textFieldStyle(.plain).multilineTextAlignment(.center)
                        .frame(width: 50).padding(.vertical, 7).paperCard().focused($editing)
                    Text(pending.unit == .month ? "个月" : (pending.unit == .year ? "年" : "周"))
                    Spacer()
                    Stepper("间隔", value: Binding(get: { min(99, max(1, Int(interval) ?? 1)) }, set: { interval = String($0) }),
                            in: 1...99).labelsHidden()
                }
                Text("间隔可选 1 至 99，按起始日期计算。").font(.system(size: 12)).foregroundStyle(valid ? T.ink2 : T.red)
            }
        }
    }
}
