import AppKit
import SwiftUI

/// Off-screen renderer used for self-tests and README screenshots.
/// Never touches the user's data: notes and settings go to a throw-away directory / defaults suite.
///   Suishi --snapshot out.png [--date 2027-02-05] [--range 2027-01-29] [--overlay settings|notes|picker|years] [--update-preview 1.3.1|none]
///          [--dark] [--weekno] [--no-huangli] [--sign 水瓶 [--horoscope-open]] [--demo-notes] [--note 文字 [--color 1-5]] [--size 360x720] [--palette xuan]
enum Snapshot {
    static func run(_ args: [String]) -> Never {
        func val(_ k: String) -> String? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
        let out = val("--snapshot")!
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("suishi-snapshot-\(UUID().uuidString)")
        AppModel.dataDirOverride = tmp
        AppModel.cloudRootOverride = tmp.appendingPathComponent("cloud")
        let suite = tmp.appendingPathComponent("defaults").path     // plist lives in the temp folder, removed below
        AppModel.defaults = UserDefaults(suiteName: suite)!

        HolidaySync.enabled = false
        NSApplication.shared.setActivationPolicy(.prohibited)
        let dark = args.contains("--dark")
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        let model = AppModel()
        model.welcome = false          // screenshots show the normal footer
        model.theme = dark ? "dark" : "light"
        if args.contains("--weekno") { model.weekNo = true }
        if let p = val("--palette") { model.paletteID = p }
        if args.contains("--no-huangli") { model.huangli = false }
        if let s = val("--sign") { model.sign = s }
        if args.contains("--horoscope-open") { model.horoscopeOpen = true }
        if args.contains("--demo-notes") {
            let t = YMD.today
            model.setNote(t.adding(days: 7), text: "平安夜聚餐 · 订位 18:30\n记得带礼物", color: 1)
            model.setNote(t.adding(days: 3), text: "周会：Q1 规划评审", color: 4)
            model.setNote(t.adding(days: 12), text: "妈妈生日 🎂", color: 2)
            model.setNote(t.adding(days: -4), text: "体检报告已出，复查血脂", color: 3)
            model.setNote(t.adding(days: 19), text: "", color: 5)
        }
        if args.contains("--demo-carryover") {
            let t = YMD.today
            model.setNote(t.adding(days: -1), text: "冬至备忘\n- [x] 确认晚饭人数\n- [ ] 寄出年底发票\n- [ ] 给家里回电话", color: 1)
        }
        if let w = val("--size")?.split(separator: "x").compactMap({ Double($0) }), w.count == 2 { model.resizePanel(to: CGSize(width: w[0], height: w[1])) }
        if let d = val("--date").flatMap(YMD.init(key:)) { model.select(d) }
        if let r = val("--range").flatMap(YMD.init(key:)) { model.select(r, shift: true) }
        if let o = val("--note") { model.setNote(model.selected, text: o, color: Int(val("--color") ?? "1") ?? 1) }
        if let v = val("--update-preview") { Updates.shared.preview = true; Updates.shared.available = v.isEmpty || v == "none" ? nil : v }
        if args.contains("--demo-anniversaries") {
            let birthday = Anniversary(start: YMD(1969, 8, 6), name: "妈妈生日", kind: .birthday, lunar: true, showCount: true)
            do {
                try model.anniversaries.save(birthday, replacing: nil, lead: 1)
                try model.anniversaries.save(Anniversary(start: YMD(2016, 9, 22), name: "结婚纪念日", showCount: true), replacing: nil, lead: -1)
            } catch { fatalError("demo anniversary: \(error)") }
        }
        switch val("--overlay") {
        case "anniversaries": model.overlay = .anniversaries
        case "anniversaryEditor": model.editAnniversary(model.anniversaries.entries.first)
        case "settings": model.overlay = .settings
        case "notes": model.overlay = .notes
        case "picker": model.overlay = .picker
        case "years": model.overlay = .picker; PickerOverlay.startWithYears = true
        default: break
        }

        let host = NSHostingView(rootView: RootView(model: model))
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let W = model.panelW, H = model.panelH
        host.frame = NSRect(x: 0, y: 0, width: W, height: H)
        let win = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = host.appearance
        win.isOpaque = false
        win.backgroundColor = .clear
        win.contentView = host
        win.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        win.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        host.layoutSubtreeIfNeeded()
        host.display()

        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = host.bounds.size
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            host.cacheDisplay(in: host.bounds, to: rep)
        }
        let png = rep.representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: out))
        print("wrote \(out)")
        UserDefaults().removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: tmp)           // exit() skips defers — clean up explicitly
        exit(0)
    }
}
