import AppKit
import Sparkle

/// App updates via Sparkle 2.
///
/// Feed: `appcast.xml` attached to the latest GitHub release (`SUFeedURL` in Info.plist). Both the feed and the
/// update archive are EdDSA-signed by the release workflow, so a tampered download or feed is rejected.
///
/// Default is fully automatic: check daily, download in the background, and install the moment the panel is closed
/// (the app relaunches in about a second; notes are written on hide and on quit). With automatic install turned
/// off, nothing pops up on its own — the footer shows "新版本 x 可更新" and a click opens Sparkle's update window.
///
/// Only the running app starts the updater; `--snapshot` / `--selftest-sync` never touch it.
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    private var controller: SPUStandardUpdaterController?
    private var updater: SPUUpdater? { controller?.updater }
    private var canCheckObservation: NSKeyValueObservation?

    /// A newer version found by a scheduled check that the user hasn't opened yet.
    @Published var available: String?
    @Published var canCheck = false
    /// Set by AppDelegate: updates are installed only while the panel is closed.
    var isPanelVisible: () -> Bool = { false }
    private var pendingInstall: (() -> Void)?

    func start() {
        guard controller == nil else { return }
        let c = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        controller = c
        canCheckObservation = c.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] u, _ in
            DispatchQueue.main.async { self?.canCheck = u.canCheckForUpdates }
        }
        c.startUpdater()
    }

    /// `--snapshot --update-preview <version>`: render the update UI without starting Sparkle.
    var preview = false
    var started: Bool { controller != nil || preview }
    var autoCheck: Bool {
        get { updater?.automaticallyChecksForUpdates ?? preview }
        set { objectWillChange.send(); updater?.automaticallyChecksForUpdates = newValue }
    }
    var autoInstall: Bool {
        get { updater?.automaticallyDownloadsUpdates ?? preview }
        set { objectWillChange.send(); updater?.automaticallyDownloadsUpdates = newValue }
    }
    var lastCheck: Date? { updater?.lastUpdateCheckDate }

    /// User-initiated check: Sparkle shows its window ("up to date" / release notes + install).
    func checkNow() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    /// Called when the panel closes: install a downloaded update now that nobody is looking at the panel.
    func installIfIdle() {
        guard let go = pendingInstall, !isPanelVisible() else { return }
        pendingInstall = nil
        go()
    }

    // MARK: SPUUpdaterDelegate

    /// Testing hook only: `defaults write app.suishi.calendar feedURL <url>`. Signatures are still required.
    func feedURLString(for updater: SPUUpdater) -> String? {
        UserDefaults.standard.string(forKey: "feedURL")
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        DispatchQueue.main.async { self.available = item.displayVersionString }
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        DispatchQueue.main.async { self.available = nil }
    }

    /// Automatic mode: the update is downloaded and would normally wait for the app to quit — which a menu-bar
    /// app rarely does. Install (and relaunch) as soon as the panel is closed instead.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        DispatchQueue.main.async {
            self.pendingInstall = immediateInstallHandler
            self.installIfIdle()
        }
        return true
    }

    // MARK: SPUStandardUserDriverDelegate (gentle reminders for a background app)

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Never pop a window from a scheduled check; the footer shows the new version instead.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated { DispatchQueue.main.async { self.available = update.displayVersionString } }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        DispatchQueue.main.async { self.available = nil }
    }
}
