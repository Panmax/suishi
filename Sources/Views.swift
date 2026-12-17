import SwiftUI
import AppKit

let PANEL_W: CGFloat = 360
let PANEL_H: CGFloat = 648

// MARK: - Root

struct RootView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                CalendarSection(model: model).padding(.horizontal, 12).padding(.top, 14)
                DetailCard(model: model).padding(.horizontal, 10).padding(.top, 8)
                FooterBar(model: model)
            }
            if model.overlay != .none {
                OverlayContainer(model: model).transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: model.overlay)
        .frame(width: PANEL_W, height: PANEL_H)
        .background(T.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(T.line, lineWidth: 0.5))
        .foregroundStyle(T.ink)
    }
}

// MARK: - Small controls

/// Vermilion switch that looks the same whether or not the panel is key.
struct SealToggle: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Capsule()
            .fill(c.isOn ? T.red : T.line)
            .frame(width: 34, height: 20)
            .overlay(alignment: c.isOn ? .trailing : .leading) {
                Circle().fill(Color.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5).padding(2)
            }
            .contentShape(Capsule())
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { c.isOn.toggle() } }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(c.isOn ? "开" : "关")
            .accessibilityAction { c.isOn.toggle() }
    }
}


struct HoverBG: ViewModifier {
    var radius: CGFloat = 8
    @State private var hover = false
    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: radius).fill(hover ? T.work : .clear)).onHover { hover = $0 }
    }
}
extension View { func hoverBG(_ r: CGFloat = 8) -> some View { modifier(HoverBG(radius: r)) } }

struct IconButton: View {
    let system: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 12.5, weight: .medium)).foregroundStyle(T.ink2)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).hoverBG()
    }
}

struct TextButton: View {
    let title: String
    var color: Color = T.mute
    var size: CGFloat = 11.5
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: size)).foregroundStyle(color).padding(.horizontal, 7).padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain).hoverBG(6)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); w = max(w, x - spacing)
        }
        return CGSize(width: proposal.width ?? w, height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > b.minX && x + sz.width > b.maxX { x = b.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

func segText(_ segs: [[String]]) -> Text {
    segs.reduce(Text("")) { acc, s in
        let t = Text(s.first ?? "")
        switch s.count > 1 ? s[1] : "" {
        case "em": return acc + t.foregroundColor(T.red).fontWeight(.semibold)
        case "mute": return acc + t.foregroundColor(T.mute)
        default: return acc + t
        }
    }
}

// MARK: - Calendar

struct CalendarSection: View {
    @ObservedObject var model: AppModel
    var body: some View {
        let md = model.engine.month(model.viewY, model.viewM)
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Button { model.overlay = .picker } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(md?.title ?? "").font(T.serif(26, .bold)).tracking(0.5)
                            Text(String(model.viewY)).font(.system(size: 15)).monospacedDigit().foregroundStyle(T.mute)
                        }
                        Text(md?.gz ?? "").font(.system(size: 11.5)).foregroundStyle(T.ink2).tracking(0.4)
                    }
                    .padding(.horizontal, 4).padding(.vertical, 2).contentShape(Rectangle())
                }
                .buttonStyle(.plain).hoverBG().help("选择年月")
                Spacer()
                HStack(spacing: 2) {
                    if !model.isAtToday {
                        Button { model.goToday() } label: {
                            Text("今").font(.system(size: 12)).foregroundStyle(T.ink2).frame(width: 28, height: 26)
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(T.line))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).hoverBG().help("回到今天 (T)")
                    }
                    IconButton(system: "chevron.left") { model.go(months: -1) }.help("上个月 (←)")
                    IconButton(system: "chevron.right") { model.go(months: 1) }.help("下个月 (→)")
                }
            }
            .padding(.bottom, 10)

            HStack(spacing: 0) {
                if model.weekNo { Color.clear.frame(width: 16, height: 1) }
                ForEach(Array(["一", "二", "三", "四", "五", "六", "日"].enumerated()), id: \.offset) { i, w in
                    Text(w).font(.system(size: 11)).tracking(1)
                        .foregroundStyle(i > 4 ? T.red.opacity(0.75) : T.mute)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 6)

            if let md {
                MonthGrid(model: model, cells: md.cells)
            }
        }
    }
}

struct MonthGrid: View {
    @ObservedObject var model: AppModel
    let cells: [Cell]
    var body: some View {
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let r0 = model.rangeEnd.map { min($0, model.selected) }
        let r1 = model.rangeEnd.map { max($0, model.selected) }
        VStack(spacing: 2) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    if model.weekNo {
                        Text("\(rows[r][0].week)").font(.system(size: 9)).monospacedDigit().foregroundStyle(T.mute.opacity(0.8)).frame(width: 16)
                    }
                    ForEach(rows[r]) { c in
                        let d = c.ymd
                        DayCell(cell: c,
                                isToday: d == model.today,
                                isSel: d == model.selected || d == model.rangeEnd,
                                inRange: r0 != nil && d >= r0! && d <= r1! && d != model.selected,
                                note: model.note(d))
                            .onTapGesture { model.select(d, shift: NSEvent.modifierFlags.contains(.shift)) }
                            .help(c.tip)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(c.m)月\(c.d)日 \(c.tip)\(model.note(d).map { $0.t.isEmpty ? " · 已标记" : " · 记录：" + $0.t } ?? "")")
                            .accessibilityAddTraits(d == model.selected ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { model.select(d) }
                    }
                }
            }
        }
        .onHover { model.hoverGrid = $0 }
    }
}

struct DayCell: View {
    let cell: Cell
    let isToday: Bool, isSel: Bool, inRange: Bool
    let note: Note?
    @State private var hover = false

    var body: some View {
        let off = cell.hol == "off", work = cell.hol == "work"
        let numColor: Color = isToday ? T.onRed : (off || (cell.weekend && !work) ? T.red : T.ink)
        let subColor: Color = {
            switch cell.kind {
            case "fe": return T.red
            case "jq": return T.green
            case "lm": return T.ink2
            default: return T.mute
            }
        }()
        let bg: Color = inRange ? T.redMid : off ? (hover ? T.redMid : T.redSoft) : (work || hover) ? T.work : .clear

        ZStack(alignment: .topTrailing) {
            VStack(spacing: 2) {
                Text("\(cell.d)")
                    .font(.system(size: isToday ? 14.5 : 17, weight: isToday ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(numColor)
                    .frame(minWidth: isToday ? 26 : nil, minHeight: isToday ? 21 : nil)
                    .background(Capsule().fill(isToday ? T.red : .clear))
                Text(cell.sub)
                    .font(.system(size: 9.5, weight: cell.kind == "lm" ? .semibold : .regular))
                    .foregroundStyle(subColor).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if off || work {
                Text(off ? "休" : "班").font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(off ? T.red : T.ink2).padding(.top, 3).padding(.trailing, 4)
            }
        }
        .overlay(alignment: .bottom) {
            if let note {
                Circle().fill(note.c > 0 ? T.marks[note.c] : T.mute).frame(width: 4.5, height: 4.5).padding(.bottom, 3)
            }
        }
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(T.ink, lineWidth: isSel ? 1.4 : 0))
        .opacity(cell.inMonth ? 1 : 0.32)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

// MARK: - Detail

struct DetailCard: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ScrollView(showsIndicators: false) {
            Group {
                if let end = model.rangeEnd { RangeView(model: model, end: end) }
                else { DayView(model: model, day: model.selected) }
            }
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id("\(model.selected.key)|\(model.rangeEnd?.key ?? "")")
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.card).shadow(color: .black.opacity(0.07), radius: 12, y: 6))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(T.line, lineWidth: 0.5))
    }
}

struct DayView: View {
    @ObservedObject var model: AppModel
    let day: YMD
    var body: some View {
        if let dd = model.engine.day(day) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(dd.header).font(.system(size: 11.5)).foregroundStyle(T.ink2)
                    Spacer()
                    Text(dd.rel).font(.system(size: 11.5, weight: .medium)).foregroundStyle(T.red)
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(dd.lunar).font(T.serif(28, .bold)).tracking(2)
                    Text(dd.size).font(.system(size: 11)).foregroundStyle(T.mute)
                }
                .padding(.top, 6)
                Text(dd.gz).font(.system(size: 11.5)).foregroundStyle(T.ink2).tracking(0.3).padding(.top, 2)

                if !dd.chips.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(dd.chips, id: \.self) { c in
                            Text(c.t).font(.system(size: 11)).padding(.horizontal, 9).padding(.vertical, 3)
                                .foregroundStyle(c.k == "r" ? T.red : c.k == "g" ? T.green : T.ink2)
                                .background(Capsule().fill(c.k == "r" ? T.redSoft : c.k == "g" ? T.greenSoft : T.work))
                        }
                    }
                    .padding(.top, 10)
                }

                VStack(alignment: .leading, spacing: 5) {
                    InfoRow(k: "节气", v: segText(dd.jq))
                    InfoRow(k: "假期", v: segText(dd.hol))
                }
                .padding(.top, 10)

                Rectangle().fill(T.line).frame(height: 0.5).padding(.vertical, 12)

                HStack {
                    Text("记录").font(.system(size: 11.5)).foregroundStyle(T.mute)
                    Spacer()
                    MarkPicker(model: model, day: day)
                }
                .padding(.bottom, 8)
                NoteEditor(model: model, day: day)

                if model.huangli {
                    DashedLine().padding(.top, 12).padding(.bottom, 10)
                    YiJiRow(label: "宜", items: dd.yi, color: T.green)
                    YiJiRow(label: "忌", items: dd.ji, color: T.ink2).padding(.top, 4)
                    Text(dd.extra).font(.system(size: 10.5)).foregroundStyle(T.mute).padding(.top, 6)
                }
            }
        }
    }
}

struct InfoRow: View {
    let k: String
    let v: Text
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(k).foregroundStyle(T.mute).frame(width: 26, alignment: .leading)
            v.foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
    }
}

struct DashedLine: View {
    var body: some View {
        GeometryReader { g in
            Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: g.size.width, y: 0)) }
                .stroke(T.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }.frame(height: 1)
    }
}

struct YiJiRow: View {
    let label: String, items: [String], color: Color
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(T.onRed)
                .frame(width: 17, height: 17).background(RoundedRectangle(cornerRadius: 4.5).fill(color))
            Text(items.joined(separator: " ")).font(.system(size: 11.5)).foregroundStyle(T.ink2)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 1)
        }
    }
}

struct MarkPicker: View {
    @ObservedObject var model: AppModel
    let day: YMD
    var body: some View {
        let cur = model.note(day)?.c ?? 0
        HStack(spacing: 7) {
            ForEach(0..<T.marks.count, id: \.self) { i in
                Button { model.setNote(day, color: i) } label: {
                    ZStack {
                        if i == 0 { Circle().strokeBorder(T.mute, style: StrokeStyle(lineWidth: 1, dash: [2, 2])) }
                        else { Circle().fill(T.marks[i]) }
                    }
                    .frame(width: 14, height: 14)
                    .padding(2.5)
                    .overlay(Circle().strokeBorder(T.ink, lineWidth: cur == i ? 1.3 : 0))
                    .contentShape(Circle())
                }
                .buttonStyle(.plain).help(T.markNames[i])
                .accessibilityLabel(i == 0 ? "取消标记" : "标记为\(T.markNames[i])")
            }
        }
    }
}

struct NoteEditor: View {
    @ObservedObject var model: AppModel
    let day: YMD
    @State private var text = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6).padding(.vertical, 7)
                .focused($focused)
            if text.isEmpty {
                Text("写点什么…  ⏎ 开始编辑，自动保存")
                    .font(.system(size: 13)).foregroundStyle(T.mute)
                    .padding(.horizontal, 11).padding(.vertical, 7).allowsHitTesting(false)
            }
        }
        .frame(height: 84)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.work))
        .onAppear { text = model.note(day)?.t ?? ""; loaded = true }
        .onChange(of: text) { _, v in
            if loaded && v != (model.note(day)?.t ?? "") { model.setNote(day, text: v) }
        }
        .onReceive(model.$focusTick.dropFirst()) { _ in focused = true }
    }
}

struct RangeView: View {
    @ObservedObject var model: AppModel
    let end: YMD
    var body: some View {
        if let r = model.engine.range(model.selected, end) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("间隔计算").font(.system(size: 11.5)).foregroundStyle(T.ink2)
                    Spacer()
                    TextButton(title: "完成", color: T.red) { model.rangeEnd = nil }
                }
                Text("\(r.a) → \(r.b)").font(T.serif(21, .bold)).padding(.top, 4)
                Text(r.years).font(.system(size: 11.5)).foregroundStyle(T.ink2).padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text("相隔 ") + big(r.span) + Text(" 天")
                    Text("首尾都算共 ") + big(r.total) + Text(" 天，其中工作日 ") + big(r.work) + Text(" 天")
                }
                .font(.system(size: 13)).padding(.top, 12)
                Text("工作日已按法定节假日与调休计算；尚未公布安排的年份按普通周末计算。")
                    .font(.system(size: 11)).foregroundStyle(T.mute).padding(.top, 12).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    func big(_ n: Int) -> Text { Text("\(n)").font(T.serif(22, .bold)).foregroundColor(T.red) }
}

struct FooterBar: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack {
            TextButton(title: "全部记录") { model.overlay = .notes }
            Spacer()
            Text("⇧ 点击另一天，计算间隔").font(.system(size: 10.5)).foregroundStyle(T.mute.opacity(0.85))
            Spacer()
            TextButton(title: "设置") { model.overlay = .settings }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

// MARK: - Overlays

struct OverlayContainer: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(T.serif(20, .bold)).tracking(1)
                Spacer()
                IconButton(system: "xmark") { model.overlay = .none }.help("关闭 (esc)")
            }
            .padding(.bottom, 12)
            switch model.overlay {
            case .picker: PickerOverlay(model: model)
            case .notes: NotesOverlay(model: model)
            case .settings: SettingsOverlay(model: model)
            case .none: EmptyView()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(T.paper)
    }
    var title: String {
        switch model.overlay {
        case .picker: return "跳转"
        case .notes: return "全部记录"
        case .settings: return "设置"
        case .none: return ""
        }
    }
}

struct PickerOverlay: View {
    @ObservedObject var model: AppModel
    @State private var y = 0
    let names = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                stepper("chevron.left") { y = max(1901, y - 1) }
                VStack(spacing: 3) {
                    Text(String(y)).font(.system(size: 24, weight: .semibold)).monospacedDigit()
                    Text(model.engine.ganzhiYear(y)).font(.system(size: 11.5)).foregroundStyle(T.ink2)
                }.frame(width: 110)
                stepper("chevron.right") { y = min(2099, y + 1) }
            }
            .frame(maxWidth: .infinity)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(1...12, id: \.self) { m in
                    let cur = y == model.viewY && m == model.viewM
                    Button { model.viewY = y; model.viewM = m; model.overlay = .none } label: {
                        Text(names[m - 1] + "月").font(T.serif(15))
                            .foregroundStyle(cur ? T.paper : T.ink)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(cur ? T.ink : T.card))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(T.line))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                ForEach([-10, -1, 1, 10], id: \.self) { n in
                    TextButton(title: n > 0 ? "+\(n) 年" : "\(n) 年", color: T.ink2) { y = min(2099, max(1901, y + n)) }
                }
            }.frame(maxWidth: .infinity)
        }
        .onAppear { y = model.viewY }
    }
    func stepper(_ s: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: 13, weight: .medium)).frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.work)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct NotesOverlay: View {
    @ObservedObject var model: AppModel
    @State private var q = ""
    var body: some View {
        let today = model.today.key
        let items = model.notes.filter { q.isEmpty || $0.value.t.localizedCaseInsensitiveContains(q) }.sorted { $0.key < $1.key }
        let up = items.filter { $0.key >= today }
        let past = items.filter { $0.key < today }.reversed()
        VStack(spacing: 10) {
            TextField("搜索记录…", text: $q)
                .textFieldStyle(.plain).font(.system(size: 13))
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.work))
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if items.isEmpty {
                        Text(q.isEmpty ? "还没有记录。选中某天，在下方写点什么。" : "没有匹配的记录")
                            .font(.system(size: 12)).foregroundStyle(T.mute).frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    if !up.isEmpty { section("即将到来"); ForEach(up, id: \.key) { row($0.key, $0.value) } }
                    if !past.isEmpty { section("过去"); ForEach(Array(past), id: \.key) { row($0.key, $0.value) } }
                }
            }
        }
    }
    func section(_ t: String) -> some View {
        Text(t).font(.system(size: 11)).foregroundStyle(T.mute).padding(.top, 4)
    }
    func row(_ k: String, _ n: Note) -> some View {
        let d = YMD(key: k)!
        let meta = model.engine.noteMeta(d)
        return Button { model.overlay = .none; model.select(d) } label: {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(n.c > 0 ? T.marks[n.c] : T.line).frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(d.m)月\(d.d)日").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Text("\(String(d.y)) · \(meta?.rel ?? "")").font(.system(size: 10.5)).foregroundStyle(T.mute)
                    Text(meta?.lunar ?? "").font(.system(size: 10.5)).foregroundStyle(T.mute)
                }
                .frame(width: 84, alignment: .leading)
                Text(n.t.isEmpty ? "（仅标记 · \(T.markNames[n.c])）" : n.t)
                    .font(.system(size: 12.5)).foregroundStyle(n.t.isEmpty ? T.mute : T.ink)
                    .lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(T.line))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct SettingsOverlay: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                group {
                    row("菜单栏显示") {
                        Picker("", selection: $model.menuStyle) {
                            ForEach(MenuBarStyle.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                    sep
                    row("外观") {
                        Picker("", selection: $model.theme) {
                            Text("跟随系统").tag("auto"); Text("浅色").tag("light"); Text("深色").tag("dark")
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                    sep
                    toggle("显示周数", "ISO 周，日历左侧一列", $model.weekNo)
                    sep
                    toggle("显示黄历宜忌", "宜、忌、冲煞、星宿", $model.huangli)
                    sep
                    toggle("显示洋节", "情人节、母亲节、圣诞节等", $model.intl)
                    sep
                    row("小年") {
                        Picker("", selection: $model.xiaonian) {
                            Text("北方 廿三").tag("north"); Text("南方 廿四").tag("south")
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                }
                group {
                    toggle("全局快捷键 ⌃⌥C", "在任何地方呼出 / 收起岁时", $model.hotkey)
                    sep
                    toggle("登录时自动打开", "", Binding(get: { model.launchAtLogin }, set: { model.toggleLaunchAtLogin($0) }))
                    sep
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("法定节假日数据").font(.system(size: 13))
                            Text(model.holidayStatus + "，每天自动同步国务院通知").font(.system(size: 10.5)).foregroundStyle(T.mute)
                        }
                        Spacer()
                        if model.holidaySyncing { ProgressView().controlSize(.small) }
                        else { TextButton(title: "立即检查", color: T.red, size: 12) { model.holidaySync.check(force: true) } }
                    }.padding(.vertical, 9)
                }
                HStack(spacing: 8) {
                    wide("导出记录") { AppDelegate.shared?.exportNotes() }
                    wide("导入记录") { AppDelegate.shared?.importNotes() }
                    wide("数据文件夹") { NSWorkspace.shared.open(AppModel.dataDir) }
                }
                Text("""
                记录保存在本机（\(model.notes.count) 条）：~/Library/Application Support/Suishi/notes.json
                ← → 切换月份　⇧← → 切换年份　↑ ↓ 前后一周
                ⌥← → 前后一天　T 回到今天　⏎ 写记录　esc 收起
                ⇧+点击 计算间隔　触控板上下滑动翻月
                农历 / 节气 / 黄历：lunar-javascript (MIT)　假期数据：国务院通知 via holiday-cn
                """)
                .font(.system(size: 10.5)).foregroundStyle(T.mute).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("岁时 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.system(size: 10.5)).foregroundStyle(T.mute)
                    Spacer()
                    TextButton(title: "退出岁时", color: T.red) { NSApp.terminate(nil) }
                }
            }
        }
    }
    var sep: some View { Rectangle().fill(T.line).frame(height: 0.5) }
    func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 12).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(T.line))
    }
    func row<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack { Text(t).font(.system(size: 13)); Spacer(); c() }.padding(.vertical, 9)
    }
    func toggle(_ t: String, _ sub: String, _ b: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.system(size: 13))
                if !sub.isEmpty { Text(sub).font(.system(size: 10.5)).foregroundStyle(T.mute) }
            }
            Spacer()
            Toggle(t, isOn: b).labelsHidden().toggleStyle(SealToggle())
        }.padding(.vertical, 9)
    }
    func wide(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 12)).frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.card))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(T.line))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
