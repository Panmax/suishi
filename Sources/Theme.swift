import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// One colour theme = a light and a dark variant. `red` is the "rest day / emphasis" colour.
/// `mute`, `red` and `green` all carry small text: keep them at 4.5:1 or better on `paper` and `card`.
struct Palette: Identifiable {
    struct Set { let paper, card, ink, ink2, mute, red, green: UInt32 }
    let id: String, name: String
    let light: Set, dark: Set
    var system = false

    static let all: [Palette] = [
        Palette(id: "xuan", name: "宣纸",
                light: Set(paper: 0xF6F2EA, card: 0xFBF9F4, ink: 0x22201C, ink2: 0x5E584F, mute: 0x746D63, red: 0xB8442F, green: 0x3C715D),
                dark: Set(paper: 0x17171A, card: 0x1F1F23, ink: 0xECE6DA, ink2: 0xB5AEA2, mute: 0x8F8981, red: 0xE16D55, green: 0x83B89F)),
        Palette(id: "celadon", name: "青瓷",
                light: Set(paper: 0xEDF2EE, card: 0xF7FAF7, ink: 0x1E2A26, ink2: 0x4F5F58, mute: 0x617169, red: 0xB04759, green: 0x2C7261),
                dark: Set(paper: 0x131917, card: 0x1A2320, ink: 0xE3ECE7, ink2: 0xA9B8B1, mute: 0x7F8F88, red: 0xE07A8A, green: 0x7CC3AE)),
        Palette(id: "indigo", name: "黛蓝",
                light: Set(paper: 0xEDF0F5, card: 0xF8FAFC, ink: 0x1C2430, ink2: 0x4E5A6A, mute: 0x636E7C, red: 0xB64636, green: 0x2D6C9B),
                dark: Set(paper: 0x11151E, card: 0x19202D, ink: 0xE4E9F2, ink2: 0xA7B1C2, mute: 0x828B9D, red: 0xE5735F, green: 0x7FB2E0)),
        Palette(id: "sakura", name: "樱粉",
                light: Set(paper: 0xFAF0F1, card: 0xFFF8F8, ink: 0x2B1F22, ink2: 0x6A5458, mute: 0x80676F, red: 0xBE3951, green: 0x4B6F54),
                dark: Set(paper: 0x1B1416, card: 0x251C1F, ink: 0xF3E6E9, ink2: 0xC3ADB3, mute: 0x97848D, red: 0xF07C93, green: 0x8DBF9A)),
        Palette(id: "ink", name: "墨白",
                light: Set(paper: 0xF3F3F1, card: 0xFFFFFF, ink: 0x111111, ink2: 0x4A4A4A, mute: 0x6D6D6D, red: 0x9E3B2E, green: 0x5C5C5C),
                dark: Set(paper: 0x0E0E0F, card: 0x19191B, ink: 0xF2F2F2, ink2: 0xB0B0B0, mute: 0x858585, red: 0xD9705E, green: 0xA8A8A8)),
        Palette(id: "system", name: "系统",
                light: Set(paper: 0xECECEC, card: 0xFFFFFF, ink: 0x000000, ink2: 0x555555, mute: 0x999999, red: 0x0A84FF, green: 0x30A46C),
                dark: Set(paper: 0x1E1E1E, card: 0x2A2A2A, ink: 0xFFFFFF, ink2: 0xBBBBBB, mute: 0x777777, red: 0x0A84FF, green: 0x30D158),
                system: true),
    ]
    static func named(_ id: String) -> Palette { all.first { $0.id == id } ?? all[0] }
}

enum T {
    static var palette = Palette.all[0]

    private static func isDark(_ ap: NSAppearance) -> Bool { ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    private static func pick(_ k: KeyPath<Palette.Set, UInt32>, _ alpha: CGFloat = 1, system: NSColor? = nil) -> Color {
        let p = palette
        if p.system, let system { return Color(nsColor: alpha == 1 ? system : system.withAlphaComponent(alpha)) }
        return Color(nsColor: NSColor(name: nil) { ap in NSColor(hex: (isDark(ap) ? p.dark : p.light)[keyPath: k], alpha: alpha) })
    }
    static func dyn(_ l: UInt32, _ d: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in isDark(ap) ? NSColor(hex: d, alpha: da) : NSColor(hex: l, alpha: la) })
    }

    /// System colours are tuned for fills. Shade them towards the label colour so 11 pt text stays readable.
    private static func shaded(_ c: NSColor, light: CGFloat, dark: CGFloat) -> NSColor {
        NSColor(name: nil) { ap in
            let d = isDark(ap)
            var out = c
            ap.performAsCurrentDrawingAppearance {
                let base = c.usingColorSpace(.sRGB) ?? c
                out = base.blended(withFraction: d ? dark : light, of: d ? .white : .black) ?? base
            }
            return out
        }
    }
    private static let accent = shaded(.controlAccentColor, light: 0.22, dark: 0.22)
    private static let systemGreen = shaded(.systemGreen, light: 0.45, dark: 0)

    static var paper: Color { pick(\.paper, system: .windowBackgroundColor) }
    static var card: Color { pick(\.card, system: .controlBackgroundColor) }
    static var ink: Color { pick(\.ink, system: .labelColor) }
    static var ink2: Color { pick(\.ink2, system: .labelColor.withAlphaComponent(0.74)) }
    static var mute: Color { pick(\.mute, system: .labelColor.withAlphaComponent(0.58)) }
    static var line: Color { pick(\.ink, 0.09, system: .labelColor) }
    static var work: Color { pick(\.ink, 0.06, system: .labelColor) }
    static var red: Color { pick(\.red, system: accent) }
    static var redSoft: Color { pick(\.red, 0.09, system: accent) }
    static var redMid: Color { pick(\.red, 0.19, system: accent) }
    static var green: Color { pick(\.green, system: systemGreen) }
    static var greenSoft: Color { pick(\.green, 0.13, system: systemGreen) }
    static var onRed: Color { palette.system ? .white : pick(\.paper) }
    static let marks: [Color] = [.clear, dyn(0xB9442F, 0xE06A52), dyn(0xD49A3A, 0xE2B05A), dyn(0x5E8C6A, 0x7FB08A),
                                 dyn(0x3E5C76, 0x7EA3C4), dyn(0x7B4F72, 0xB48AAE)]
    static let markNames = ["无", "朱砂", "藤黄", "竹青", "黛蓝", "紫檀"]

    static func serif(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .custom("Songti SC", size: size).weight(w) }
}
