import SwiftUI

extension View {
    func paperCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return background(shape.fill(T.card)).overlay(shape.strokeBorder(T.line, lineWidth: 0.8))
    }

    func paperFooter() -> some View {
        padding(.top, 10).overlay(alignment: .top) { PaperLine() }
    }
}

/// macOS ignores the colour of a TextField prompt and draws it at 1.8:1, so draw our own.
/// `text` stays empty until an input method commits: watch the field editor to clear the way for pinyin.
struct PaperPrompt: ViewModifier {
    let prompt: String, text: String
    @State private var composing = false
    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) {
            if text.isEmpty && !composing {
                Text(prompt).foregroundStyle(T.mute).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSText.didChangeNotification)) { note in
            if let field = note.object as? NSTextView, field.isFieldEditor { composing = field.hasMarkedText() }
        }
    }
}

/// A scrolling page fades out at the bottom instead of being cut mid-line.
struct SoftBottom: ViewModifier {
    func body(content: Content) -> some View {
        content.mask(VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
        })
    }
}

struct PaperLine: View {
    var body: some View { Rectangle().fill(T.line).frame(height: 0.75) }
}

struct SectionTitle: View {
    let title: String
    var hint = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(T.serif(16, .bold)).tracking(0.6)
            Spacer(minLength: 4)
            if !hint.isEmpty { Text(hint).foregroundStyle(T.ink2).font(.system(size: 11)) }
        }
    }
}

struct SealButton: PrimitiveButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button(c).buttonStyle(SealLook())
            .keyTarget(radius: 10) { _ in c.trigger() }
    }
}

private struct SealLook: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).fixedSize()
            .padding(.horizontal, 16).frame(minWidth: 76, minHeight: 33)
            .foregroundStyle(T.onRed)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(T.red))
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.43)
            .contentShape(Rectangle())
    }
}

struct PaperSegments<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var height: CGFloat = 26

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let on = selection == value
                Button { selection = value } label: {
                    Text(title).font(.system(size: 12.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? T.ink : T.ink2)
                        .lineLimit(1).frame(maxWidth: .infinity, minHeight: height)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(on ? T.dyn(0xffffff, 0xffffff, 0.7, 0.14) : .clear)
                            .shadow(color: .black.opacity(on ? 0.11 : 0), radius: 1.2, y: 0.6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }.padding(2).background(RoundedRectangle(cornerRadius: 9).fill(T.work))
            .keyChoices(options.map(\.0), selection: selection) { selection = $0 }
    }
}

struct FormRow<Content: View>: View {
    let title: String
    let symbol: String
    var height: CGFloat = 44
    var disclosure = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 7) {
            if !symbol.isEmpty {
                Image(systemName: symbol).font(.system(size: 13, weight: .light))
                    .frame(width: 16).foregroundStyle(T.ink2).accessibilityHidden(true)
            }
            Text(title).fixedSize()
            Spacer(minLength: 0)
            content()
            if disclosure {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .medium))
                    .foregroundStyle(T.mute).accessibilityHidden(true)
            }
        }.font(.system(size: 13)).frame(minHeight: height).contentShape(Rectangle())
    }
}

/// Keep a full-width click target while letting AppKit handle menu tracking and keyboard selection.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    var symbol = ""
    var height: CGFloat = 44
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        let value = options.first { $0.0 == selection }?.1 ?? ""
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.0) { key, label in Text(label).tag(key) }
            }.pickerStyle(.inline)
        } label: {
            FormRow(title: title, symbol: symbol, height: height, disclosure: true) {
                Text(value).foregroundStyle(T.ink2)
            }.accessibilityElement(children: .combine)
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .keyMenu(options, selection: $selection, outset: CGSize(width: 6, height: -3))
            .accessibilityLabel(title).accessibilityValue(value)
    }
}

/// Draw with theme colours rather than embedding a light-only bitmap.
struct PlumSprig: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 106, y: size.height / 79)
            ctx.fill(Path(ellipseIn: CGRect(x: 36, y: 11, width: 56, height: 56)), with: .color(T.redSoft))
            var stem = Path()
            stem.move(to: CGPoint(x: 103, y: 64))
            stem.addQuadCurve(to: CGPoint(x: 63, y: 43), control: CGPoint(x: 81, y: 44))
            stem.addQuadCurve(to: CGPoint(x: 34, y: 26), control: CGPoint(x: 45, y: 42))
            stem.addLine(to: CGPoint(x: 15, y: 22))
            stem.move(to: CGPoint(x: 79, y: 47))
            stem.addQuadCurve(to: CGPoint(x: 60, y: 26), control: CGPoint(x: 66, y: 41))
            stem.addLine(to: CGPoint(x: 61, y: 14))
            stem.move(to: CGPoint(x: 60, y: 43))
            stem.addCurve(to: CGPoint(x: 14, y: 56), control1: CGPoint(x: 42, y: 40), control2: CGPoint(x: 33, y: 60))
            stem.move(to: CGPoint(x: 96, y: 58))
            stem.addQuadCurve(to: CGPoint(x: 78, y: 19), control: CGPoint(x: 75, y: 34))
            ctx.stroke(stem, with: .color(T.ink2.opacity(0.66)), lineWidth: 1.05)
            let leaves: [(CGFloat, CGFloat, CGFloat)] = [(33,26,35), (33,52,3), (75,49,-39), (82,44,66), (56,24,43)]
            for (x, y, angle) in leaves {
                var leaf = ctx
                leaf.translateBy(x: x, y: y)
                leaf.rotate(by: .degrees(angle))
                leaf.fill(Path(ellipseIn: CGRect(x: -22, y: -2.5, width: 22, height: 5)), with: .color(T.ink2.opacity(0.33)))
            }
            let flowers: [(CGFloat, CGFloat, CGFloat)] = [(38,29,1), (29,20,0.65), (61,24,0.82), (36,49,0.8), (78,21,0.48), (16,23,0.4)]
            for (x, y, scale) in flowers {
                var flower = ctx
                flower.translateBy(x: x, y: y)
                flower.scaleBy(x: scale, y: scale)
                for _ in 0..<5 {
                    flower.rotate(by: .degrees(72))
                    flower.fill(Path(ellipseIn: CGRect(x: -2.3, y: -6.3, width: 4.6, height: 7)), with: .color(T.red.opacity(0.78)))
                }
                flower.fill(Path(ellipseIn: CGRect(x: -1.4, y: -1.4, width: 2.8, height: 2.8)), with: .color(T.paper))
            }
        }.aspectRatio(106 / 79, contentMode: .fit).allowsHitTesting(false).accessibilityHidden(true)
    }
}
