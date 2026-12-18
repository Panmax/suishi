import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// One colour theme = a light and a dark variant. `red` is the "rest day / emphasis" colour.
struct Palette: Identifiable {
    struct Set { let paper, card, ink, ink2, mute, red, green: UInt32 }
    let id: String, name: String
    let light: Set, dark: Set
    var system = false

    static let all: [Palette] = [
        Palette(id: "xuan", name: "宣纸",
                light: Set(paper: 0xF6F2EA, card: 0xFBF9F4, ink: 0x22201C, ink2: 0x5E584F, mute: 0x9C958A, red: 0xB9442F, green: 0x3E7560),
                dark: Set(paper: 0x17171A, card: 0x1F1F23, ink: 0xECE6DA, ink2: 0xB5AEA2, mute: 0x77716A, red: 0xE06A52, green: 0x83B89F)),
        Palette(id: "celadon", name: "青瓷",
                light: Set(paper: 0xEDF2EE, card: 0xF7FAF7, ink: 0x1E2A26, ink2: 0x4F5F58, mute: 0x8A9A92, red: 0xB5495B, green: 0x2F7A68),
                dark: Set(paper: 0x131917, card: 0x1A2320, ink: 0xE3ECE7, ink2: 0xA9B8B1, mute: 0x6D7C75, red: 0xE07A8A, green: 0x7CC3AE)),
        Palette(id: "indigo", name: "黛蓝",
                light: Set(paper: 0xEDF0F5, card: 0xF8FAFC, ink: 0x1C2430, ink2: 0x4E5A6A, mute: 0x8C96A3, red: 0xC24A3A, green: 0x2E6E9E),
                dark: Set(paper: 0x11151E, card: 0x19202D, ink: 0xE4E9F2, ink2: 0xA7B1C2, mute: 0x6B7588, red: 0xE5735F, green: 0x7FB2E0)),
        Palette(id: "sakura", name: "樱粉",
                light: Set(paper: 0xFAF0F1, card: 0xFFF8F8, ink: 0x2B1F22, ink2: 0x6A5458, mute: 0xA8939A, red: 0xC8485F, green: 0x5E8C6A),
                dark: Set(paper: 0x1B1416, card: 0x251C1F, ink: 0xF3E6E9, ink2: 0xC3ADB3, mute: 0x85707A, red: 0xF07C93, green: 0x8DBF9A)),
        Palette(id: "ink", name: "墨白",
                light: Set(paper: 0xF3F3F1, card: 0xFFFFFF, ink: 0x111111, ink2: 0x4A4A4A, mute: 0x9A9A9A, red: 0x9E3B2E, green: 0x5C5C5C),
                dark: Set(paper: 0x0E0E0F, card: 0x19191B, ink: 0xF2F2F2, ink2: 0xB0B0B0, mute: 0x6E6E6E, red: 0xD9705E, green: 0xA8A8A8)),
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
        // alpha 1 keeps the system colour as is: secondary / tertiary label colours carry their own transparency
        if p.system, let system { return Color(nsColor: alpha == 1 ? system : system.withAlphaComponent(alpha)) }
        return Color(nsColor: NSColor(name: nil) { ap in NSColor(hex: (isDark(ap) ? p.dark : p.light)[keyPath: k], alpha: alpha) })
    }
    static func dyn(_ l: UInt32, _ d: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in isDark(ap) ? NSColor(hex: d, alpha: da) : NSColor(hex: l, alpha: la) })
    }

    static var paper: Color { pick(\.paper, system: .windowBackgroundColor) }
    static var card: Color { pick(\.card, system: .controlBackgroundColor) }
    static var ink: Color { pick(\.ink, system: .labelColor) }
    static var ink2: Color { pick(\.ink2, system: .secondaryLabelColor) }
    static var mute: Color { pick(\.mute, system: .tertiaryLabelColor) }
    static var line: Color { pick(\.ink, 0.09, system: .labelColor) }
    static var work: Color { pick(\.ink, 0.06, system: .labelColor) }
    static var red: Color { pick(\.red, system: .controlAccentColor) }
    static var redSoft: Color { pick(\.red, 0.09, system: .controlAccentColor) }
    static var redMid: Color { pick(\.red, 0.19, system: .controlAccentColor) }
    static var green: Color { pick(\.green, system: .systemGreen) }
    static var greenSoft: Color { pick(\.green, 0.13, system: .systemGreen) }
    static var onRed: Color { palette.system ? .white : pick(\.paper) }
    static let marks: [Color] = [.clear, dyn(0xB9442F, 0xE06A52), dyn(0xD49A3A, 0xE2B05A), dyn(0x5E8C6A, 0x7FB08A),
                                 dyn(0x3E5C76, 0x7EA3C4), dyn(0x7B4F72, 0xB48AAE)]
    static let markNames = ["无", "朱砂", "藤黄", "竹青", "黛蓝", "紫檀"]

    static func serif(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .custom("Songti SC", size: size).weight(w) }
}
