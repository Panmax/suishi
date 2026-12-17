import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

enum T {
    static func dyn(_ l: UInt32, _ d: UInt32, _ la: CGFloat = 1, _ da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: d, alpha: da) : NSColor(hex: l, alpha: la)
        })
    }
    static let paper = dyn(0xF6F2EA, 0x17171A)
    static let card = dyn(0xFBF9F4, 0x1F1F23)
    static let ink = dyn(0x22201C, 0xECE6DA)
    static let ink2 = dyn(0x5E584F, 0xB5AEA2)
    static let mute = dyn(0x9C958A, 0x77716A)
    static let line = dyn(0x22201C, 0xECE6DA, 0.09, 0.09)
    static let work = dyn(0x22201C, 0xECE6DA, 0.055, 0.065)
    static let red = dyn(0xB9442F, 0xE06A52)
    static let redSoft = dyn(0xB9442F, 0xE06A52, 0.08, 0.11)
    static let redMid = dyn(0xB9442F, 0xE06A52, 0.17, 0.22)
    static let green = dyn(0x3E7560, 0x83B89F)
    static let greenSoft = dyn(0x3E7560, 0x83B89F, 0.12, 0.14)
    static let onRed = dyn(0xFBF9F4, 0x17171A)
    static let marks: [Color] = [.clear, dyn(0xB9442F, 0xE06A52), dyn(0xD49A3A, 0xE2B05A), dyn(0x5E8C6A, 0x7FB08A),
                                 dyn(0x3E5C76, 0x7EA3C4), dyn(0x7B4F72, 0xB48AAE)]
    static let markNames = ["无", "朱砂", "藤黄", "竹青", "黛蓝", "紫檀"]

    static func serif(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .custom("Songti SC", size: size).weight(w) }
}
