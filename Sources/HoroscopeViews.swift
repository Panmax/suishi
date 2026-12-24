import SwiftUI

/// One line under 节气 / 假期, expanded in place. Shown only after a sign is chosen in settings.
struct HoroscopeRow: View {
    @ObservedObject var model: AppModel
    let day: YMD

    var body: some View {
        if !model.sign.isEmpty, let h = model.engine.horoscope(model.sign, day) {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.easeOut(duration: 0.15)) { model.horoscopeOpen.toggle() } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        InfoRow(k: "运势", v: Text(model.sign + "座 · " + h.title))
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(T.mute)
                            .rotationEffect(.degrees(model.horoscopeOpen ? 180 : 0))
                    }.contentShape(Rectangle())
                }
                .buttonStyle(PaperButtonStyle(outset: CGSize(width: 6, height: 4))).help(model.horoscopeOpen ? "收起运势" : "展开运势")
                .accessibilityLabel("\(model.sign)座运势，\(h.title)")
                .accessibilityValue(model.horoscopeOpen ? "已展开" : "已收起")
                if model.horoscopeOpen { detail(h).padding(.leading, 34) }
            }
        }
    }

    private func detail(_ h: Horoscope) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(h.text).font(.system(size: 12)).foregroundStyle(T.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                ForEach(h.scores, id: \.n) { s in
                    HStack(spacing: 5) {
                        Text(s.n).font(.system(size: 11)).foregroundStyle(T.ink2)
                        HStack(spacing: 2.5) {
                            ForEach(0..<5, id: \.self) { i in
                                Circle().fill(i < s.v ? T.red : T.line).frame(width: 5, height: 5)
                            }
                        }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(s.n) \(s.v) 分，满分 5 分")
                }
            }
        }
        .contentShape(Rectangle()).help(h.basis + "。仅供娱乐")
    }
}
