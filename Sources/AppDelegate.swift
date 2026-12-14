import AppKit
import Sparkle

/// Owns the status item and its menu, the settings window and the Sparkle
/// updater. The rules and the timers live in `RuleStore` (Rules.swift); this
/// class is only the shell around them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var statusItem: NSStatusItem!
    let store = RuleStore()

    // @ObservationIgnored — the @Observable macro can't transform `lazy`.
    @ObservationIgnored private let sparkleUserDriverDelegate = JorvikUserDriverDelegate()
    @ObservationIgnored private lazy var sparkleUpdater = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: sparkleUserDriverDelegate
    )

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // No SwiftUI App to build a menu bar for us, so build one. It is never
        // drawn — an accessory app has no menu bar — but AppKit routes key
        // equivalents (Command+Q, Command+C/V/X/A in text fields) through it.
        JorvikApplicationMenu.install()

        setupStatusItem()

        // The menu-bar icon follows the pause state, wherever the pause is
        // toggled from: the status menu or the settings window.
        store.pausedDidChange = { [weak self] in self?.updateIcon() }

        // REQUIRED: `sparkleUpdater` is lazy, so without this line Sparkle's
        // scheduled checks never start (the estate's standing lesson —
        // references/lazy-sparkle-updater-never-starts).
        _ = sparkleUpdater

        quLog("launched: \(store.rules.count) rules, paused=\(store.paused)")
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Persist the item's menu-bar slot across launches (and let a user
        // command-drag stick) — the estate pattern, as in Ballast and ScreenLock.
        statusItem.autosaveName = "QuiescenceStatusBarItem"
        updateIcon()
        // The menu is built here and kept live by the delegate's rebuild on
        // every open. Items must LEAVE the fresh menu before joining this one:
        // an NSMenuItem has a single parent, and stealing one mid-flight
        // cancels the open session — the menu snaps shut before it is drawn.
        let menu = buildStatusMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// The status menu, rebuilt from current state. Shared by setup and by
    /// `menuNeedsUpdate`, so the first-rendered menu is never empty.
    private func buildStatusMenu() -> NSMenu {
        JorvikMenuBuilder.buildMenu(
            appName: "Quiescence",
            aboutAction: #selector(openAbout),
            settingsAction: #selector(openSettings),
            target: self,
            actions: [
                JorvikMenuBuilder.ActionItem(
                    title: "Pause",
                    action: #selector(togglePause),
                    target: self,
                    state: store.paused ? .on : .off
                ),
                JorvikMenuBuilder.ActionItem(title: "-", action: #selector(togglePause), target: self),
                JorvikMenuBuilder.ActionItem(
                    title: "Check for Updates\u{2026}",
                    action: #selector(checkForUpdates(_:)),
                    target: self
                ),
            ]
        )
    }

    /// The moon sleeps while paused and dozes otherwise — the same two symbols
    /// the SwiftUI MenuBarExtra used before the App-shell conversion.
    private func updateIcon() {
        let name = store.paused ? "moon.zzz" : "moon.zzz.fill"
        statusItem?.button?.image = NSImage(systemSymbolName: name,
                                            accessibilityDescription: "Quiescence")
    }

    // MARK: - Menu

    /// Rebuilt every time the menu opens, so the Pause checkmark is never stale.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let fresh = buildStatusMenu()
        menu.removeAllItems()
        for item in fresh.items {
            // An NSMenuItem has a single parent: it must leave the fresh menu
            // before it joins the live one, or the live menu's open session is
            // cancelled and the menu snaps shut (the estate's recorded trap).
            fresh.removeItem(item)
            menu.addItem(item)
        }
        updateIcon()
    }



    @objc private func togglePause() {
        store.paused.toggle()
        quLog("pause toggled -> \(store.paused)")
    }

    @objc private func openSettings() {
        JorvikSettingsView.showWindow(appName: "Quiescence") {
            QuiescenceSettingsContent(store: self.store)
        }
    }

    @objc private func openAbout() {
        JorvikAboutView.showWindow(
            appName: "Quiescence",
            repoName: "quiescence",
            productPage: "utilities/quiescence"
        )
    }

    @objc private func checkForUpdates(_ sender: Any?) {
        sparkleUpdater.checkForUpdates(sender)
    }
}
