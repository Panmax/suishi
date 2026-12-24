import SwiftUI
import AppKit

/// Keyboard access to every control, whether or not「键盘导航」is on in System Settings: SwiftUI skips
/// buttons in the Tab order when it is off, which left most of the panel unreachable without a mouse.
///
/// The ring follows the keyboard: Tab shows it, a click hides it. Focus that SwiftUI assigns by itself
/// (a page opening) stays invisible and inert, so Space or Return never trigger something unseen.
final class KeyFocus: ObservableObject {
    static let shared = KeyFocus()
    @Published private(set) var visible = false
    func show(_ on: Bool) { if visible != on { visible = on } }
    /// With「键盘导航」on, AppKit already visits every control. A second target behind each would double the Tab stops.
    static var native: Bool { NSApp?.isFullKeyboardAccessEnabled == true }
}

private struct KeyReachKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// False for the calendar while a page covers it.
    var keyReach: Bool {
        get { self[KeyReachKey.self] }
        set { self[KeyReachKey.self] = newValue }
    }
}

/// The focus target sits behind its control, so clicking a control never takes focus from the note being edited.
struct KeyTarget: ViewModifier {
    var radius: CGFloat = 8
    var start = false
    var outset = CGSize(width: 1, height: 1)
    var refocus = 0            // a new value brings focus back, e.g. after a dialog opened from here closes
    let keys: Set<KeyEquivalent>
    let press: (KeyEquivalent) -> Void
    @FocusState private var focused: Bool
    @State private var anchor = ViewAnchor()
    @ObservedObject private var ring = KeyFocus.shared
    @Environment(\.isEnabled) private var enabled
    @Environment(\.keyReach) private var reach

    func body(content: Content) -> some View {
        content
            .background(
                Color.clear.contentShape(Rectangle())
                    .focusable(enabled && reach && !KeyFocus.native).focused($focused).focusEffectDisabled()
                    .onKeyPress(keys: keys, phases: [.down, .repeat]) { key in
                        guard ring.visible, key.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                        press(key.key)
                        return .handled
                    }
                    .background(AnchorView(anchor: anchor))
                    .allowsHitTesting(false).accessibilityHidden(true)
            )
            .overlay {
                if focused && ring.visible {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(T.red, lineWidth: 1.5)
                        .padding(.horizontal, -outset.width).padding(.vertical, -outset.height).allowsHitTesting(false)
                }
            }
            // SwiftUI scrolls to focused fields, not to these. Keep a little of what comes next in sight.
            .onChange(of: focused && ring.visible) { _, on in
                if on, let v = anchor.view { v.scrollToVisible(v.bounds.insetBy(dx: 0, dy: -30)) }
            }
            .onAppear { if start { DispatchQueue.main.async { focused = true } } }
            .onChange(of: refocus) { _, n in if n > 0 { DispatchQueue.main.async { focused = true } } }
    }
}

extension View {
    func keyTarget(radius: CGFloat = 8, start: Bool = false, outset: CGSize = CGSize(width: 1, height: 1), refocus: Int = 0,
                   keys: Set<KeyEquivalent> = [.space, .return],
                   press: @escaping (KeyEquivalent) -> Void) -> some View {
        modifier(KeyTarget(radius: radius, start: start, outset: outset, refocus: refocus, keys: keys, press: press))
    }

    /// Return for the page's main button, from any field or row that has no use for it.
    /// Not `.keyboardShortcut(.defaultAction)`: that is skipped while a `keyTarget` has focus.
    func onReturn(perform action: @escaping () -> Void) -> some View {
        onSubmit(action).onKeyPress(.return) { action(); return .handled }
    }

    /// Left / right step through a row of choices, which is one Tab stop like a native segmented control.
    func keyChoices<V: Equatable>(_ values: [V], selection: V, radius: CGFloat = 9, pick: @escaping (V) -> Void) -> some View {
        keyTarget(radius: radius, keys: [.leftArrow, .rightArrow]) { key in
            let i = values.firstIndex(of: selection) ?? (key == .rightArrow ? -1 : values.count)
            let next = i + (key == .rightArrow ? 1 : -1)
            if values.indices.contains(next) { pick(values[next]) }
        }
    }

    /// SwiftUI menus cannot be opened from code, so the keyboard gets the same choices in a native menu.
    func keyMenu<V: Hashable>(_ options: [(V, String)], selection: Binding<V>, radius: CGFloat = 8, outset: CGSize = CGSize(width: 1, height: 1)) -> some View {
        modifier(KeyMenu(options: options, selection: selection, radius: radius, outset: outset))
    }
}

private struct KeyMenu<V: Hashable>: ViewModifier {
    let options: [(V, String)]
    @Binding var selection: V
    let radius: CGFloat, outset: CGSize
    @State private var anchor = ViewAnchor()

    func body(content: Content) -> some View {
        content.background(AnchorView(anchor: anchor))
            // Return is left to the page's default button, as with a native pop-up.
            .keyTarget(radius: radius, outset: outset, keys: [.space, .downArrow, .upArrow]) { _ in
                let current = options.firstIndex { $0.0 == selection }
                if let i = MenuChoice().choose(options.map(\.1), current: current, in: anchor.view) { selection = options[i].0 }
            }
    }
}

private final class ViewAnchor { weak var view: NSView? }

private struct AnchorView: NSViewRepresentable {
    let anchor: ViewAnchor
    func makeNSView(context: Context) -> NSView { let v = NSView(); anchor.view = v; return v }
    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }
}

private final class MenuChoice: NSObject {
    private var picked: Int?
    @objc private func pick(_ item: NSMenuItem) { picked = item.tag }

    func choose(_ titles: [String], current: Int?, in view: NSView?) -> Int? {
        guard let view else { return nil }
        let menu = NSMenu()
        for (i, title) in titles.enumerated() {
            let item = NSMenuItem(title: title, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = i == current ? .on : .off
            menu.addItem(item)
        }
        picked = nil
        menu.popUp(positioning: current.flatMap { menu.item(at: $0) }, at: .zero, in: view)
        return picked
    }
}

/// `.plain`, plus Tab, Space and Return.
struct PaperButtonStyle: PrimitiveButtonStyle {
    var radius: CGFloat = 8
    var start = false
    var outset = CGSize(width: 1, height: 1)
    var refocus = 0
    var keys: Set<KeyEquivalent> = [.space, .return]
    func makeBody(configuration c: Configuration) -> some View {
        Button(c).buttonStyle(.plain).keyTarget(radius: radius, start: start, outset: outset, refocus: refocus, keys: keys) { _ in c.trigger() }
    }
}
extension PrimitiveButtonStyle where Self == PaperButtonStyle {
    static var paper: PaperButtonStyle { PaperButtonStyle() }
}
