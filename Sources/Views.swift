import SwiftUI
import AppKit

let PANEL_W: CGFloat = 360          // default size
let PANEL_H: CGFloat = 720
let PANEL_MIN = CGSize(width: 330, height: 620)
let PANEL_MAX = CGSize(width: 640, height: 1000)
let PANEL_PRESETS: [(String, CGSize)] = [("紧凑", CGSize(width: 330, height: 640)), ("标准", CGSize(width: 360, height: 720)), ("宽大", CGSize(width: 440, height: 800))]
/// Preset sizes before 1.3.1 were too short for the note box; someone who picked one gets the new one.
let PANEL_OLD_PRESETS: [(old: CGSize, new: CGSize)] = [(CGSize(width: 330, height: 600), CGSize(width: 330, height: 640)),
                                                       (CGSize(width: 360, height: 648), CGSize(width: 360, height: 720))]

// MARK: - Root

struct RootView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                CalendarSection(model: model).padding(.horizontal, 12).padding(.top, 14)
                DetailCard(model: model).padding(.horizontal, 10).padding(.top, 8)
                FooterBar(reminders: model.reminders, model: model)
            }
            .accessibilityHidden(model.overlay != .none)
            .allowsHitTesting(model.overlay == .none)
            .environment(\.keyReach, model.overlay == .none)
            if model.overlay != .none {
                OverlayContainer(model: model).transition(.opacity)
            }
        }
        .animation(model.panelSettled ? .easeOut(duration: 0.12) : nil, value: model.overlay)
        .overlay(alignment: .bottomTrailing) { ResizeGrip(model: model) }
        .frame(width: model.shownW, height: model.shownH)
        .background(T.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(T.line, lineWidth: 0.5))
        .foregroundStyle(T.ink)
    }
}

// MARK: - Small controls

/// A tiny preview of a colour theme: paper, a "today" seal, a rest-day number and a solar-term line.
struct ThemeSwatch: View {
    let p: Palette
    let on: Bool
    let action: () -> Void
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let s = scheme == .dark ? p.dark : p.light
        let c = { (h: UInt32) in Color(nsColor: NSColor(hex: h)) }
        let accent = p.system ? Color(nsColor: .controlAccentColor) : c(s.red)
        Button(action: action) {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(c(s.paper))
                    .frame(width: 40, height: 40)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 3) {
                                Circle().fill(accent).frame(width: 9, height: 9)
                                Text("6").font(.system(size: 9, weight: .semibold)).foregroundStyle(accent)
                            }
                            RoundedRectangle(cornerRadius: 1).fill(c(s.ink)).frame(width: 20, height: 2.5)
                            RoundedRectangle(cornerRadius: 1).fill(p.system ? Color(nsColor: .systemGreen) : c(s.green)).frame(width: 13, height: 2.5)
                        }.padding(6)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.08)))
                    .padding(2.5)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(T.ink, lineWidth: on ? 1.5 : 0))
                Text(p.name).font(.system(size: 10.5, weight: on ? .semibold : .regular)).foregroundStyle(on ? T.ink : T.ink2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("主题：\(p.name)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// Drag the bottom-right corner to resize the panel (size is remembered).
struct ResizeGrip: View {
    @ObservedObject var model: AppModel
    @State private var start: (mouse: NSPoint, size: CGSize)?
    @State private var hover = false
    var body: some View {
        Canvas { ctx, size in
            for i in 0..<3 {
                let o = CGFloat(i) * 3.5
                var p = Path()
                p.move(to: CGPoint(x: size.width - 3, y: 5 + o)); p.addLine(to: CGPoint(x: 5 + o, y: size.height - 3))
                ctx.stroke(p, with: .color(hover || start != nil ? T.ink2 : T.mute.opacity(0.6)), lineWidth: 1)
            }
        }
        .frame(width: 16, height: 16)
        .padding(3)
        .contentShape(Rectangle())
        .onHover { h in
            hover = h
            if h {
                if #available(macOS 15.0, *) { NSCursor.frameResize(position: .bottomRight, directions: .all).push() } else { NSCursor.crosshair.push() }
            } else { NSCursor.pop() }
        }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                let m = NSEvent.mouseLocation
                if start == nil { start = (m, CGSize(width: model.shownW, height: model.shownH)) }
                guard let s = start else { return }
                model.resizePanel(to: CGSize(width: s.size.width + (m.x - s.mouse.x), height: s.size.height + (s.mouse.y - m.y)))
            }
            .onEnded { _ in start = nil; model.savePanelSize() })
        .help("拖动调整面板大小")
        .accessibilityLabel("调整面板大小")
    }
}


/// Vermilion switch that looks the same whether or not the panel is key.
struct SealToggle: ToggleStyle {
    var start = false          // keyboard focus begins here when the page opens
    func makeBody(configuration c: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { c.isOn.toggle() }
        } label: {
            Capsule()
                .fill(c.isOn ? T.red : T.line)
                .frame(width: 34, height: 20)
                .overlay(alignment: c.isOn ? .trailing : .leading) {
                    Circle().fill(Color.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5).padding(2)
                }
                .contentShape(Capsule())
        }.buttonStyle(.plain)
            .keyTarget(radius: 12, start: start, outset: CGSize(width: 3, height: 3), keys: [.space]) { _ in withAnimation(.easeOut(duration: 0.15)) { c.isOn.toggle() } }
            .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label }.labelsHidden().toggleStyle(.switch) }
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
        }.buttonStyle(.paper).hoverBG()
    }
}

struct TextButton: View {
    let title: String
    var color: Color = T.mute
    var size: CGFloat = 11.5
    var start = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: size)).foregroundStyle(color).padding(.horizontal, 7).padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(PaperButtonStyle(radius: 6, start: start)).hoverBG(6)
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
    @State private var shift: CGFloat = 0
    @State private var fade: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                    .offset(x: shift * 0.4).opacity(fade)
                    .padding(.horizontal, 4).padding(.vertical, 2).contentShape(Rectangle())
                }
                .buttonStyle(.paper).hoverBG().help("选择年月，或跳到日期、节日与节气 (⇧⌘T)")
                Spacer()
                HStack(spacing: 2) {
                    if !model.isAtToday {
                        Button { model.goToday() } label: {
                            Text("今").font(.system(size: 12)).foregroundStyle(T.ink2).frame(width: 28, height: 26)
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(T.line))
                                .contentShape(Rectangle())
                        }.buttonStyle(.paper).hoverBG().help("回到今天 (T)")
                    }
                    IconButton(system: "chevron.left") { model.go(months: -1) }.help("上个月 (⌘←)")
                    IconButton(system: "chevron.right") { model.go(months: 1) }.help("下个月 (⌘→)")
                }
            }
            .padding(.bottom, 10)

            HStack(spacing: 0) {
                if model.weekNo { Color.clear.frame(width: 16, height: 1) }
                ForEach(Array(["一", "二", "三", "四", "五", "六", "日"].enumerated()), id: \.offset) { i, w in
                    Text(w).font(.system(size: 11)).tracking(1)
                        .foregroundStyle(i > 4 ? T.red : T.mute)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 6)

            if let md {
                MonthGrid(model: model, cells: md.displayedCells)
                    .frame(height: model.monthHeight)
                    .offset(x: shift).opacity(fade)
            }
        }
        .onChange(of: model.viewY * 12 + model.viewM) { old, new in flip(forward: new > old) }
    }

    func flip(forward: Bool) {
        guard model.panelSettled else { return }      // reopening resets to today: no motion while the panel appears
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { shift = reduceMotion ? 0 : (forward ? 14 : -14); fade = 0.3 }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) { shift = 0; fade = 1 }
        }
    }
}

struct MonthGrid: View {
    @ObservedObject var model: AppModel
    let cells: ArraySlice<Cell>
    var body: some View {
        let marked = model.anniversaries.marks(from: cells.first?.ymd ?? model.selected, through: cells.last?.ymd ?? model.selected)
        let rows = stride(from: 0, to: cells.count, by: 7).map { cells[$0..<min($0 + 7, cells.count)] }
        let height = (model.monthHeight - 2 * CGFloat(rows.count - 1)) / CGFloat(max(1, rows.count))
        let r0 = model.rangeEnd.map { min($0, model.selected) }
        let r1 = model.rangeEnd.map { max($0, model.selected) }
        VStack(spacing: 2) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    if model.weekNo {
                        Text("\(rows[r].first!.week)").font(.system(size: 9)).monospacedDigit().foregroundStyle(T.mute).frame(width: 16)
                    }
                    // Keep the seven view slots in each row when the month changes.
                    ForEach(0..<rows[r].count, id: \.self) { column in
                        let c = rows[r][rows[r].startIndex + column]
                        let d = c.ymd
                        let note = model.note(forKey: c.k)
                        DayCell(cell: c, height: height,
                                isToday: d == model.today,
                                isSel: d == model.selected || d == model.rangeEnd,
                                inRange: r0 != nil && d >= r0! && d <= r1! && d != model.selected,
                                note: note, anniversary: marked.contains(d))
                            .onTapGesture { model.select(d, shift: NSEvent.modifierFlags.contains(.shift)) }
                            .help(c.tip + (marked.contains(d) ? " · 有纪念日" : "") + " · ⇧ 点击另一天计算间隔")
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(c.m)月\(c.d)日 \(c.tip)\(marked.contains(d) ? " · 纪念日" : "")\(note.map { Checklist.cellAccessibilitySuffix($0.t) } ?? "")")
                            .accessibilityAddTraits(d == model.selected ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { model.select(d) }
                    }
                }
            }
        }
    }
}

struct DayCell: View {
    let cell: Cell
    var height: CGFloat = 46
    let isToday: Bool, isSel: Bool, inRange: Bool
    let note: Note?
    let anniversary: Bool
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
            VStack(spacing: height < 44 ? 0 : 2) {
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
            // Reserve the same dot space in every column, even for unmarked days.
            .offset(y: -min(2.5, max(0, (51 - height) / 2)))

            if off || work {
                Text(off ? "休" : "班").font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(off ? T.red : T.ink2).padding(.top, 3).padding(.trailing, 4)
            }
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 3) {
                let dot: CGFloat = height < 44 ? 4 : 5
                if anniversary { Circle().strokeBorder(T.red, lineWidth: 1).frame(width: dot, height: dot) }
                if let note {
                    Circle().fill(note.c > 0 ? T.marks[safe: note.c] ?? T.mute : T.mute).frame(width: dot - 0.5, height: dot - 0.5)
                }
            }.padding(.bottom, 2.5)
        }
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(T.ink, lineWidth: isSel ? 1.4 : 0))
        .opacity(cell.inMonth ? 1 : 0.42)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

// MARK: - Detail

struct DetailCard: View {
    @ObservedObject var model: AppModel
    var body: some View {
        GeometryReader { card in
            // The smallest panel gives up margins, so that an anniversary still shows above the note.
            let tight = card.size.height < 300
            VStack(spacing: 0) {
                // Sections, or Tab goes by position and passes over a row that is scrolled behind the note.
                DayInfo(model: model, tight: tight).focusSection()
                // The note stays at the foot of the card in every size. Only what is above it scrolls.
                if model.rangeEnd == nil {
                    Rectangle().fill(T.line).frame(height: 0.5).padding(.horizontal, 16)
                    NoteEditor(model: model, day: model.selected, height: NoteEditor.height(card: card.size.height))
                        .id(model.readTick)
                        .padding(EdgeInsets(top: tight ? 5 : 8, leading: 16, bottom: tight ? 9 : 12, trailing: 16))
                        .focusSection()
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.card).shadow(color: .black.opacity(0.07), radius: 12, y: 6))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(T.line, lineWidth: 0.5))
    }
}

/// The scrolling part of the card: the day, or the interval between two days.
private struct DayInfo: View {
    @ObservedObject var model: AppModel
    let tight: Bool
    /// Content continues below the visible part. A Bool, so scrolling only re-renders when it crosses the threshold.
    @State private var more = false
    var body: some View {
        GeometryReader { outer in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    Group {
                        if let end = model.rangeEnd { RangeView(model: model, end: end) }
                        else { DayView(model: model, day: model.selected, tight: tight) }
                    }
                    .padding(EdgeInsets(top: tight ? 9 : 14, leading: 16, bottom: 12, trailing: 16))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("detail-top")
                    .background(GeometryReader { g in
                        // compared against the visible height here, so resizing the panel re-evaluates it too
                        Color.clear.preference(key: MoreBelowKey.self, value: g.frame(in: .named("detail")).maxY - outer.size.height > 1)
                    })
                }
                .coordinateSpace(name: "detail")
                .onChange(of: model.selected) { _, day in
                    guard !(model.openedAnniversary && model.openedReminder == day) else { return }
                    top(proxy)
                }
                .onChange(of: model.rangeEnd != nil) { _, _ in top(proxy) }
                .onPreferenceChange(MoreBelowKey.self) { more = $0 }
                .onChange(of: model.readTick, initial: true) { _, tick in
                    guard let target = model.openedReminder, model.openedAnniversary else { return }
                    // The new date needs one layout pass. Ordinary panel opens schedule no work.
                    DispatchQueue.main.async {
                        guard model.readTick == tick, model.openedReminder == target else { return }
                        proxy.scrollTo("day-anniversaries", anchor: .top)
                    }
                }
                .onChange(of: model.horoscopeOpen) { _, open in
                    guard open else { return }
                    // Opened near the fold, the advice would unfold out of sight.
                    // Once the row has its full height (0.15 s), or the scroll stops short.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("horoscope-end", anchor: .bottom) }
                    }
                }
                // the scroll view has no visible scroller: a soft bottom edge says "there is more below"
                .mask(VStack(spacing: 0) {
                    Color.black
                    ZStack {
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                        Color.black.opacity(more ? 0 : 1)
                    }
                    .frame(height: tight ? 12 : 20)
                    .animation(.easeOut(duration: 0.15), value: more)
                })
            }
        }
    }

    private func top(_ proxy: ScrollViewProxy) {
        var tx = Transaction(); tx.disablesAnimations = true
        withTransaction(tx) { proxy.scrollTo("detail-top", anchor: .top) }
    }
}

struct MoreBelowKey: PreferenceKey {
    static var defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct DayView: View {
    @ObservedObject var model: AppModel
    let day: YMD
    var tight = false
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
                .padding(.top, tight ? 3 : 6)
                Text(dd.gz).font(.system(size: 11.5)).foregroundStyle(T.ink2).tracking(0.3).padding(.top, 2)

                VStack(spacing: 0) {
                    DayAnniversaries(model: model, day: day)
                }.padding(.top, tight ? -3 : 0).id("day-anniversaries")
                if !dd.chips.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(dd.chips, id: \.self) { c in
                            Text(c.t).font(.system(size: 11)).padding(.horizontal, 9).padding(.vertical, 3)
                                .foregroundStyle(c.k == "r" ? T.red : c.k == "g" ? T.green : T.ink2)
                                .background(Capsule().fill(c.k == "r" ? T.redSoft : c.k == "g" ? T.greenSoft : T.work))
                        }
                    }
                    .padding(.top, tight ? 5 : 10)
                }

                VStack(alignment: .leading, spacing: 5) {
                    InfoRow(k: "节气", v: segText(dd.jq)).help(dd.jqTip)
                    InfoRow(k: "假期", v: segText(dd.hol)).help(dd.holTip)
                    HoroscopeRow(model: model, day: day)
                    // Scrolled to when the row unfolds, which keeps it clear of the soft bottom edge. Takes no room.
                    Color.clear.frame(height: 14).id("horoscope-end").padding(.bottom, -19)
                }
                .padding(.top, 10)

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
        .font(.system(size: 11.5)).contentShape(Rectangle())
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
                .buttonStyle(.paper).help(T.markNames[i])
                .accessibilityLabel(i == 0 ? "取消标记" : "标记为\(T.markNames[i])")
            }
        }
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
                    TextButton(title: "完成", color: T.red) { model.finishRange() }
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
    @ObservedObject var reminders: Reminders
    @ObservedObject var model: AppModel
    @ObservedObject var updates = Updates.shared
    var body: some View {
        VStack(spacing: 1) {
            if model.welcome && model.localIssue == nil && reminders.issue == nil {
                HStack(spacing: 4) {
                    Text(welcomeText).font(.system(size: 11.5)).foregroundStyle(T.ink2)
                        .lineLimit(1).minimumScaleFactor(0.87)
                    Spacer(minLength: 0)
                    TextButton(title: "找不到图标？", color: T.red) {
                        model.dismissWelcome()
                        model.overlay = .settings
                    }
                    IconButton(system: "xmark") { model.dismissWelcome() }.accessibilityLabel("关闭提示")
                }
            }
            if let issue = model.localIssue {
                TextButton(title: model.pendingReminder == nil ? issue.rawValue + " · 重试" :
                           (model.needsSave ? "重试保存并查看备忘" : "重试读取并查看备忘"), color: T.red, size: 10.5) { model.retryNotes() }
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if model.anniversaries.localIssue != nil {
                TextButton(title: "纪念日读取异常 · 重试", color: T.red) { model.anniversaries.reload() }
            } else if let issue = reminders.issue {
                TextButton(title: issue + " · 重试", color: T.red, size: 10.5) { reminders.retry() }
                    .lineLimit(1).minimumScaleFactor(0.8)
            } else if let v = updates.available {
                TextButton(title: "新版本 \(v) 可更新", color: T.red, size: 11) { updates.checkNow() }
            }
            HStack {
                TextButton(title: "全部记录") { model.overlay = .notes }.disabled(!model.notesAvailable).help("查看与搜索全部记录 (⌘F)")
                Spacer()
                TextButton(title: "纪念日") { model.overlay = .anniversaries }
                    .help("查看全部纪念日，或为所选日期新建纪念日 (⌘N)")
                Spacer()
                TextButton(title: "设置") { model.overlay = .settings }.help("设置 (⌘,)")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
    private var welcomeText: String {
        if model.hotkey && !model.hotkeyFailed { return "按 ⌃⌥C 随时打开日历" }
        return model.showInDock ? "点程序坞里的岁时打开" : "在聚焦搜索中输入「岁时」打开"
    }
}

// MARK: - Overlays

struct OverlayHeader: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack {
            Text(title).font(T.serif(20, .bold)).tracking(1)
            Spacer()
            IconButton(system: "xmark") { model.closeOverlay() }.help("关闭 (esc)").accessibilityLabel("关闭")
        }.padding(.bottom, 12)
    }

    private var title: String {
        switch model.overlay {
        case .picker: return "跳转"
        case .notes: return "全部记录"
        case .anniversaries: return "全部纪念日"
        case .anniversaryEditor: return model.anniversaryDraft?.original == nil ? "新建纪念日" : "编辑纪念日"
        case .settings: return "设置"
        case .none: return ""
        }
    }
}

struct OverlayContainer: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Group {
            if model.overlay == .anniversaryEditor, let draft = model.anniversaryDraft {
                AnniversaryEditor(model: model, draft: draft, reminders: model.reminders)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    OverlayHeader(model: model)
                    switch model.overlay {
                    case .picker: PickerOverlay(model: model)
                    case .notes: NotesOverlay(model: model)
                    case .anniversaries: AnniversaryList(model: model, reminders: model.reminders)
                    case .settings: SettingsOverlay(model: model)
                    case .none, .anniversaryEditor: EmptyView()
                    }
                }.padding(.horizontal, 16).padding(.top, 16)
                    // Pages with a pinned footer keep its margin. The rest scroll to the edge and fade there.
                    .padding(.bottom, model.overlay == .anniversaries ? 16 : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(T.paper)
    }
}

struct PickerOverlay: View {
    @ObservedObject var model: AppModel
    @State private var y = 0
    @State private var dateText = ""
    @State private var dateError = false
    @FocusState private var typing: Bool
    @State private var showAllFest = false
    @State private var showYears = false
    static var startWithYears = false   // snapshot only
    @State private var decade = 0
    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _y = State(initialValue: model.viewY)       // never evaluate year 0 on first render
    }
    let names = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]

    var body: some View {
        let ev = model.engine.yearEvents(y)
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // 年份：下拉 + 前后 + 今年
                HStack(spacing: 8) {
                    stepper("chevron.left") { y = max(1901, y - 1) }
                    Button { decade = y / 10 * 10; withAnimation(.easeOut(duration: 0.15)) { showYears.toggle() } } label: {
                        HStack(spacing: 6) {
                            Text(String(y)).font(.system(size: 20, weight: .semibold)).monospacedDigit()
                            Text(ev?.gz ?? "").font(T.serif(14)).foregroundStyle(T.ink2)
                            Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(T.mute)
                                .rotationEffect(.degrees(showYears ? 180 : 0))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3).contentShape(Rectangle())
                    }
                    .buttonStyle(.paper).hoverBG().help("选择年份")
                    stepper("chevron.right") { y = min(2099, y + 1) }
                    Spacer()
                    if y != model.today.y { TextButton(title: "今年", color: T.red, size: 12) { y = model.today.y; showYears = false }.padding(.trailing, -7) }
                }

                if showYears { yearGrid } else { monthGrid(ev) }

                // 输入日期
                HStack(spacing: 8) {
                    Image(systemName: "calendar").font(.system(size: 12)).foregroundStyle(T.mute)
                    TextField("跳到日期", text: $dateText, prompt: Text(""))
                        .modifier(PaperPrompt(prompt: "日期或节气，如 2027-2-5、2/5、冬至", text: dateText))
                        .help("输入 2027-2-5、20270205、2/5，或下方任一节日、节气的名字后按回车")
                        .textFieldStyle(.plain).font(.system(size: 12.5)).focused($typing)
                        .onSubmit(jumpToTyped)
                        .onChange(of: dateText) { _, _ in dateError = false }
                    if dateError { Text("没有这个日期").font(.system(size: 11)).foregroundStyle(T.red) }
                }
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.work))

                // 节日
                if let ev {
                    let main = ev.fest.filter { $0.main == true || $0.off == true }
                    let list = showAllFest ? ev.fest : main
                    section("节日", trailing: showAllFest ? "只看主要节日" : "全部 \(ev.fest.count) 个") { showAllFest.toggle() }
                    FlowLayout(spacing: 6) {
                        ForEach(list, id: \.self) { f in
                            eventChip(f, highlight: f.off == true)
                        }
                    }
                    section("二十四节气", trailing: nil, action: nil)
                    let next = nextTerm()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(ev.terms, id: \.self) { t in
                            let d = YMD(y, t.m, t.d)
                            Button { model.jump(to: d) } label: {
                                VStack(spacing: 1) {
                                    Text(t.n).font(.system(size: 12, weight: .medium)).foregroundStyle(T.green)
                                    Text("\(t.m)/\(t.d)").font(.system(size: 10)).monospacedDigit().foregroundStyle(T.mute)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 8).fill(d == next ? T.greenSoft : .clear))
                                .contentShape(Rectangle())
                            }.buttonStyle(.paper).hoverBG(8).help("\(y)年\(t.m)月\(t.d)日 \(t.w)")
                        }
                    }
                }
            }
            .padding(.bottom, 22)
        }
        .modifier(SoftBottom())
        .onAppear { DispatchQueue.main.async { typing = true }; y = model.viewY; if Self.startWithYears { decade = y / 10 * 10; showYears = true } }
    }

    func monthGrid(_ ev: YearEvents?) -> some View {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(1...12, id: \.self) { m in
                        let cur = y == model.viewY && m == model.viewM
                        let isNow = y == model.today.y && m == model.today.m
                        Button {
                            let d = min(model.selected.d, YMD.daysIn(y, m))
                            model.jump(to: YMD(y, m, d))
                        } label: {
                            let tag = ev?.months[safe: m - 1]
                            VStack(spacing: 1) {
                                Text(names[m - 1] + "月").font(T.serif(14)).foregroundStyle(cur ? T.paper : T.ink)
                                Text(tag?.t.isEmpty == false ? tag!.t : " ").font(.system(size: 9.5))
                                    .foregroundStyle(cur ? T.paper.opacity(0.8) : tag?.off == true ? T.red : T.mute)
                            }
                                .frame(maxWidth: .infinity).frame(height: 42)
                                .background(RoundedRectangle(cornerRadius: 9).fill(cur ? T.ink : T.card))
                                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(isNow && !cur ? T.red : T.line, lineWidth: isNow && !cur ? 1.2 : 1))
                                .contentShape(Rectangle())
                        }.buttonStyle(.paper).hoverBG(9)
                    }
                }
    }

    static let stems = Array("甲乙丙丁戊己庚辛壬癸"), branches = Array("子丑寅卯辰巳午未申酉戌亥"), animals = Array("鼠牛虎兔龙蛇马羊猴鸡狗猪")
    static func ganzhi(_ y: Int) -> String {
        let i = ((y - 4) % 60 + 60) % 60
        return "\(stems[i % 10])\(branches[i % 12])·\(animals[i % 12])"
    }

    var yearGrid: some View {
        VStack(spacing: 8) {
            HStack {
                stepper("chevron.left") { decade = max(1900, decade - 10) }
                Spacer()
                Text("\(String(max(1901, decade))) – \(String(min(2099, decade + 9)))").font(T.serif(15)).foregroundStyle(T.ink2)
                Spacer()
                stepper("chevron.right") { decade = min(2090, decade + 10) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach((decade - 1)...(decade + 10), id: \.self) { yr in
                    let inDecade = yr >= decade && yr <= decade + 9
                    let valid = (1901...2099).contains(yr)
                    let cur = yr == y, isNow = yr == model.today.y
                    Button { guard valid else { return }; y = yr; withAnimation(.easeOut(duration: 0.15)) { showYears = false } } label: {
                        VStack(spacing: 1) {
                            Text(String(yr)).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(cur ? T.paper : isNow ? T.red : T.ink)
                            Text(Self.ganzhi(yr)).font(.system(size: 9.5)).foregroundStyle(cur ? T.paper.opacity(0.75) : T.mute)
                        }
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 9).fill(cur ? T.ink : T.card))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(isNow && !cur ? T.red : T.line, lineWidth: isNow && !cur ? 1.2 : 1))
                        .opacity(!valid ? 0 : inDecade ? 1 : 0.45)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.paper).disabled(!valid)
                }
            }
        }
        .transition(.opacity)
    }

    /// The upcoming solar term (today's, if today is one) — only that one is highlighted.
    func nextTerm() -> YMD? {
        let t = model.today
        for yr in [t.y, t.y + 1] {
            if let d = model.engine.yearEvents(yr)?.terms.map({ YMD(yr, $0.m, $0.d) }).first(where: { $0 >= t }) { return d }
        }
        return nil
    }

    func eventChip(_ f: YearEvent, highlight: Bool) -> some View {
        let d = YMD(y, f.m, f.d)
        let past = d < model.today
        return Button { model.jump(to: d) } label: {
            HStack(spacing: 5) {
                Text(f.n).font(.system(size: 12, weight: .medium)).foregroundStyle(highlight ? T.red : past ? T.ink2 : T.ink)
                Text("\(f.m)/\(f.d) \(f.w)").font(.system(size: 10.5)).monospacedDigit().foregroundStyle(T.mute)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            // Past days lose their fill, not their legibility: late in the year they are most of the list.
            .background(Capsule().fill(past ? .clear : highlight ? T.redSoft : T.card))
            .overlay(Capsule().strokeBorder(highlight && !past ? .clear : T.line))
            .contentShape(Capsule())
        }.buttonStyle(.paper).help("\(y)年\(f.m)月\(f.d)日 \(f.w)\(f.off == true ? " · 放假" : "")")
    }

    func section(_ t: String, trailing: String?, action: (() -> Void)?) -> some View {
        HStack {
            Text(t).font(T.serif(16, .bold)).tracking(0.6)
            Spacer()
            if let trailing, let action { TextButton(title: trailing, color: T.ink2, size: 11) { action() }.padding(.trailing, -7) }
        }
        .padding(.bottom, -6)
    }

    func jumpToTyped() {
        if let d = Self.parse(dateText, defaultYear: y) ?? named(dateText) { dateText = ""; model.jump(to: d) } else { dateError = true }
    }

    /// A festival or solar term listed on this page, by name.
    func named(_ s: String) -> YMD? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let ev = model.engine.yearEvents(y) else { return nil }
        if let e = ev.terms.first(where: { $0.n == t }) { return YMD(y, e.m, e.d) }
        return (ev.fest.first { $0.n == t } ?? ev.fest.first { $0.n.hasPrefix(t) }).map { YMD(y, $0.m, $0.d) }
    }

    static func parse(_ s: String, defaultYear: Int) -> YMD? {
        // a Chinese input method in full-width mode types ２０２７／２／５
        let t = (s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s).trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = t.filter(\.isNumber)
        var y = defaultYear, m = 0, d = 0
        let parts = t.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if parts.count == 3 { (y, m, d) = (parts[0], parts[1], parts[2]) }
        else if parts.count == 2 { (m, d) = (parts[0], parts[1]) }
        else if digits.count == 8, let v = Int(digits) { (y, m, d) = (v / 10000, v / 100 % 100, v % 100) }
        else if digits.count == 4, let v = Int(digits) { (m, d) = (v / 100, v % 100) }
        else { return nil }
        guard (1901...2099).contains(y), (1...12).contains(m) else { return nil }
        let max = Calendar(identifier: .gregorian).range(of: .day, in: .month, for: YMD(y, m, 1).date)?.count ?? 31
        guard (1...max).contains(d) else { return nil }
        return YMD(y, m, d)
    }

    func stepper(_ s: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: s).font(.system(size: 11, weight: .medium)).foregroundStyle(T.ink2).frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8).fill(T.work)).contentShape(Rectangle())
        }.buttonStyle(.paper)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct NotesOverlay: View {
    @ObservedObject var model: AppModel
    @State private var q = ""
    @FocusState private var typing: Bool
    var body: some View {
        let today = model.today.key
        let all = model.sortedVisibleNotes
        let items = q.isEmpty ? all : all.filter { $0.note.t.localizedCaseInsensitiveContains(q) }
        let split = items.firstIndex { $0.key >= today } ?? items.endIndex
        let up = items[split...]
        let past = items[..<split].reversed()
        VStack(spacing: 10) {
            TextField("搜索记录", text: $q, prompt: Text(""))
                .modifier(PaperPrompt(prompt: "搜索记录…", text: q))
                .textFieldStyle(.plain).font(.system(size: 13)).focused($typing)
                .onSubmit { if !q.isEmpty, let first = up.first ?? past.first { open(first.day) } }
                .onReceive(model.focusSearch) { typing = true }
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.work))
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if items.isEmpty {
                        Text(q.isEmpty ? "还没有记录。选中某天，在下方写点什么。" : "没有匹配的记录")
                            .font(.system(size: 12)).foregroundStyle(T.mute).frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    if !up.isEmpty { section("即将到来"); ForEach(up) { row($0) } }
                    if !past.isEmpty { section("过去"); ForEach(past) { row($0) } }
                }.padding(.bottom, 20)
            }.modifier(SoftBottom())
        }.onAppear { DispatchQueue.main.async { typing = true } }
    }
    private func open(_ day: YMD) { model.overlay = .none; model.select(day) }
    func section(_ t: String) -> some View {
        SectionTitle(title: t).padding(.top, 4)
    }
    func row(_ item: AppModel.IndexedNote) -> some View {
        let d = item.day, n = item.note
        let meta = model.engine.noteMeta(d)
        return Button { open(d) } label: {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(n.c > 0 ? T.marks[safe: n.c] ?? T.line : T.line).frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(d.m)月\(d.d)日").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Text("\(String(d.y)) · \(meta?.rel ?? "")").font(.system(size: 10.5)).foregroundStyle(T.mute)
                    Text(meta?.lunar ?? "").font(.system(size: 10.5)).foregroundStyle(T.mute)
                }
                .frame(width: 84, alignment: .leading)
                Text(n.t.isEmpty ? "（仅标记 · \(T.markNames[safe: n.c] ?? "")）" : model.notePreview(for: item))
                    .font(.system(size: 12.5)).foregroundStyle(n.t.isEmpty ? T.mute : T.ink)
                    .lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12).paperCard()
            .contentShape(Rectangle())
        }.buttonStyle(PaperButtonStyle(radius: 13))
    }
}

struct SettingsOverlay: View {
    @ObservedObject var model: AppModel
    @ObservedObject var updates = Updates.shared
    var body: some View {
        ScrollViewReader { proxy in
            settings.onAppear {
                model.refreshLoginItem()
                model.reminders.refresh()
                if model.reminderSettings { proxy.scrollTo(ReminderSettings.anchor, anchor: .center) }
            }
        }
    }

    private var loginHint: String {
        switch model.loginStatus {
        case nil: return "请将岁时移到「应用程序」文件夹后重新打开"
        case .requiresApproval: return "请在「系统设置 → 通用 → 登录项」中允许岁时"
        default: return ""
        }
    }

    private var settings: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "打开岁时")
                access
                SectionTitle(title: "外观与日历").padding(.top, 3)
                group {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("主题").font(.system(size: 13))
                        HStack(spacing: 0) {
                            ForEach(Palette.all) { p in ThemeSwatch(p: p, on: model.paletteID == p.id) { model.paletteID = p.id }.frame(maxWidth: .infinity) }
                        }.keyChoices(Palette.all.map(\.id), selection: model.paletteID, radius: 11) { model.paletteID = $0 }
                    }
                    .padding(.vertical, 10)
                    sep
                    row("明暗") {
                        PaperSegments(options: [("auto", "跟随系统"), ("light", "浅色"), ("dark", "深色")],
                                      selection: $model.theme).frame(width: 199)
                    }
                    sep
                    row("面板尺寸") {
                        PaperSegments(options: PANEL_PRESETS.map { ($0.0, $0.0) }, selection: Binding(get: {
                            PANEL_PRESETS.first { $0.1 == CGSize(width: model.panelW, height: model.panelH) }?.0 ?? ""
                        }, set: { name in
                            if let size = PANEL_PRESETS.first(where: { $0.0 == name })?.1 {
                                model.resizePanel(to: size)
                                model.savePanelSize()
                            }
                        })).frame(width: 172)
                    }
                    Text("也可以拖动面板右下角自由调整（当前 \(String(Int(model.panelW))) × \(String(Int(model.panelH)))）")
                        .font(.system(size: 10.5)).foregroundStyle(T.mute).frame(maxWidth: .infinity, alignment: .leading).padding(.top, -6).padding(.bottom, 8)
                    sep
                    toggle("显示周数", "ISO 周，日历左侧一列", $model.weekNo)
                    sep
                    toggle("显示黄历宜忌", "宜、忌、冲煞、星宿", $model.huangli)
                    sep
                    ChoiceRow(title: "星座运势", options: [("", "不显示")] + model.engine.signs.map { ($0.n, "\($0.n)座　\($0.span)") },
                              selection: $model.sign)
                    Text("每天一句，按月亮的位置在本机推算，仅供娱乐")
                        .font(.system(size: 10.5)).foregroundStyle(T.mute).frame(maxWidth: .infinity, alignment: .leading).padding(.top, -8).padding(.bottom, 9)
                    sep
                    toggle("显示洋节", "情人节、母亲节、圣诞节等", $model.intl)
                    sep
                    row("小年") {
                        PaperSegments(options: [("north", "北方 廿三"), ("south", "南方 廿四")],
                                      selection: $model.xiaonian).frame(width: 172)
                    }
                }
                SectionTitle(title: "同步与提醒").padding(.top, 3)
                group {
                    toggle("同步到 iCloud 云盘", model.syncStatus.isEmpty ? "多台 Mac 共用记录，按天合并，较新的修改优先" : model.syncStatus,
                           Binding(get: { model.icloud }, set: { model.setICloud($0) }))
                    if let issue = model.anniversaries.cloudIssue {
                        Text(issue).font(.system(size: 11)).foregroundStyle(T.red)
                    }
                    sep
                    ReminderSettings(reminders: model.reminders, unavailable: !model.notesAvailable, start: model.reminderSettings)
                        .id(ReminderSettings.anchor)
                    sep
                    toggle("登录时自动打开", loginHint,
                           Binding(get: { model.launchAtLogin }, set: { model.toggleLaunchAtLogin($0) }))
                        .disabled(!model.canToggleLogin)
                    if model.loginFailed {
                        hint("无法更改登录自动打开设置，请确认岁时位于「应用程序」文件夹后重试。", error: true)
                    }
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
                    if let issue = model.holidayIssue {
                        hint(issue, error: true)
                    }
                }
                if updates.started {
                    group {
                        toggle("自动检查更新", "每天检查一次 GitHub 上的新版本", Binding(get: { updates.autoCheck }, set: { updates.autoCheck = $0 }))
                        sep
                        toggle("自动安装更新", "后台下载，面板收起时安装并重启岁时，记录不受影响",
                               Binding(get: { updates.autoInstall }, set: { updates.autoInstall = $0 }))
                            .disabled(!updates.autoCheck).opacity(updates.autoCheck ? 1 : 0.5)
                        sep
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("当前版本 \(appVersion)").font(.system(size: 13))
                                Text(updateStatus).font(.system(size: 10.5)).foregroundStyle(updates.available == nil ? T.mute : T.red)
                            }
                            Spacer()
                            TextButton(title: "检查更新", color: T.red, size: 12) { updates.checkNow() }
                                .disabled(!updates.canCheck)
                        }.padding(.vertical, 9)
                    }
                }
                HStack(spacing: 8) {
                    wide("导出记录") { AppDelegate.shared?.backup(.notes, export: true) }.disabled(!model.notesAvailable)
                    wide("导入记录") { AppDelegate.shared?.backup(.notes, export: false) }.disabled(!model.notesAvailable)
                    wide("数据文件夹") { NSWorkspace.shared.open(model.icloud ? AppModel.cloudDir : AppModel.dataDir) }
                }
                if let issue = model.localIssue {
                    TextButton(title: issue.rawValue + " · 重试", color: T.red) { model.retryNotes() }
                }
                Text("""
                \(model.localIssue == nil ? (model.icloud ? "记录同步于 iCloud 云盘 / 岁时" : "记录保存在本机") + "（\(model.visibleNoteCount) 条）" : "本机记录异常，同步已暂停")
                ← → 前后一天　↑ ↓ 前后一周　T 回到今天
                ⌘← → 切换月份　⇧← → 切换年份　⏎ 写记录　esc 收起
                ⇧⌘L 切换待办　⇧⌘U 勾选待办　⌘Z 撤销
                ⇧⌘T 跳转　⌘F 搜记录　⌘N 新建纪念日　⌘, 设置
                tab 逐项移动　空格 按下　⇧+点击 计算间隔
                农历 / 节气 / 黄历：lunar-javascript (MIT)　假期数据：国务院通知 via holiday-cn
                """)
                .font(.system(size: 10.5)).foregroundStyle(T.mute).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("岁时 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.system(size: 10.5)).foregroundStyle(T.mute)
                    Spacer()
                    TextButton(title: "退出岁时", color: T.red) { NSApp.terminate(nil) }.padding(.trailing, -7)
                }
            }.padding(.bottom, 20)
        }.modifier(SoftBottom())
    }
    private var access: some View {
        group {
            ChoiceRow(title: "菜单栏显示", symbol: "menubar.rectangle",
                      options: MenuBarStyle.allCases.map { ($0, $0.title) }, selection: $model.menuStyle)
            sep
            FormRow(title: "全局快捷键", symbol: "keyboard", height: 38) {
                Toggle("全局快捷键", isOn: Binding(get: { model.hotkey && !model.hotkeyFailed },
                                             set: { model.hotkey = $0 })).toggleStyle(SealToggle())
            }
            if model.hotkeyFailed {
                hint("快捷键注册失败，请检查其他应用的快捷键后重新开启。", error: true)
            } else {
                hint(model.hotkey ? "按 ⌃⌥C 打开或收起日历" : "快捷键已关闭，可在聚焦搜索中输入「岁时」打开")
            }
            sep
            FormRow(title: "同时在程序坞显示", symbol: "dock.rectangle", height: 43) {
                Toggle("同时在程序坞显示", isOn: Binding(get: { model.showInDock },
                                                  set: model.setDockVisible)).toggleStyle(SealToggle())
            }
            if model.dockFailed { hint("无法切换程序坞图标，请重试。", error: true) }
            hint(model.showInDock ? "点程序坞里的岁时也能打开日历。" : "菜单栏放不下时，可开启程序坞入口。图标可见时，按住 ⌘ 将它拖到菜单栏右侧。")
        }
    }

    private func hint(_ text: String, error: Bool = false) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(error ? T.red : T.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
    }

    var sep: some View { PaperLine() }
    var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    var updateStatus: String {
        if let v = updates.available { return "新版本 \(v) 可更新" }
        guard let d = updates.lastCheck else { return "尚未检查" }
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "今天 HH:mm" : "M月d日 HH:mm"
        return "已是最新 · 上次检查 \(f.string(from: d))"
    }
    func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }
            .padding(.horizontal, 13).paperCard()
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
            Toggle(t, isOn: b).toggleStyle(SealToggle())
        }.padding(.vertical, 9)
    }
    func wide(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 12)).frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.card))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(T.line))
                .contentShape(Rectangle())
        }.buttonStyle(.paper)
    }
}
