import Cocoa

/// The entry point. Deliberately not a SwiftUI `App`.
///
/// `App` must vend at least one scene, and every scene it vends is a window the
/// system can open on its own — on macOS 26 and later a scene's window can
/// appear at launch. The settings window this app shows comes from the
/// status-item menu instead, via `JorvikSettingsView.showWindow`, and the menu
/// bar item is an `NSStatusItem`. Removing the `App` removes the windows the
/// scenes could open. This is the estate-wide shape (see ScreenLock, QuitProtect
/// and the 2026-09-21 conversion notes).
///
/// `@main` on a type rather than top-level code in a `main.swift`, because
/// `AppDelegate` is `@MainActor` and top-level code is not isolated to it, so
/// constructing the delegate there does not compile.
@main
enum QuiescenceMain {

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
