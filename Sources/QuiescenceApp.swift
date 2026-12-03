import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct QuiescenceApp: App {
    private static let defaultWindowWidth: CGFloat = 520
    private static let defaultWindowHeight: CGFloat = 600

    @State private var store = RuleStore()

    var body: some Scene {
        MenuBarExtra("Quiescence", systemImage: store.paused ? "moon.zzz" : "moon.zzz.fill") {
            MenuContent(store: store)
        }

        Window("Quiescence", id: SettingsView.windowID) {
            SettingsView(store: store)
        }
        .defaultSize(width: Self.defaultWindowWidth, height: Self.defaultWindowHeight)
        .defaultPosition(.center)
        .windowToolbarStyle(.unified)
    }
}

// MARK: - Menu bar menu

struct MenuContent: View {
    @Bindable var store: RuleStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Toggle("Pause", isOn: $store.paused)
        Button("Settings…") {
            openWindow(id: SettingsView.windowID)
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit Quiescence") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

// MARK: - Settings window

struct SettingsView: View {
    static let windowID = "settings"
    private static let minWidth: CGFloat = 460
    private static let minHeight: CGFloat = 420

    @Bindable var store: RuleStore

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { store.setLaunchAtLogin($0) }
                ))
                Toggle("Pause all timers", isOn: $store.paused)
            } footer: {
                Text("Quiescence never hides or quits the app you\u{2019}re using.")
                    .foregroundStyle(.secondary)
            }

            if store.rules.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("No apps yet", systemImage: "moon.zzz")
                    } description: {
                        Text("Add an app to hide or quit it when you stop using it.")
                    } actions: {
                        AddMenu(store: store, title: "Add App")
                    }
                }
            } else {
                ForEach($store.rules) { $rule in
                    RuleSection(rule: $rule, status: store.status(for: rule)) {
                        withAnimation { store.remove(rule.bundleID) }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: Self.minWidth, minHeight: Self.minHeight)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                AddMenu(store: store, title: "Add App")
            }
        }
        .onAppear { store.refreshLaunchAtLogin() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshLaunchAtLogin()
        }
    }
}

/// One card per app: a header with the app and its state, then its two timers.
struct RuleSection: View {
    private static let iconSize: CGFloat = 36

    @Binding var rule: AppRule
    let status: String
    let onRemove: () -> Void

    var body: some View {
        Section {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: rule.path))
                    .resizable()
                    .frame(width: Self.iconSize, height: Self.iconSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.name).font(.headline)
                    Text(status).font(.subheadline).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer()
                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Remove \(rule.name)")
            }

            DurationPicker(title: "Hide after", timer: $rule.hide)
            DurationPicker(title: "Quit after", timer: $rule.quit)
        }
    }
}

/// A menu of idle durations, with Never to turn the timer off.
struct DurationPicker: View {
    private static let minutesPerHour = 60
    /// Choices offered, in minutes.
    private static let presets = [1, 2, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 360, 480, 720]

    let title: String
    @Binding var timer: IdleTimer

    var body: some View {
        Picker(title, selection: selection) {
            Text("Never").tag(Int?.none)
            Divider()
            ForEach(choices, id: \.self) { minutes in
                Text(Self.describe(minutes)).tag(Int?.some(minutes))
            }
        }
        .pickerStyle(.menu)
    }

    /// nil means the timer is off. The minutes are kept while it is off.
    private var selection: Binding<Int?> {
        Binding(
            get: { timer.enabled ? timer.minutes : nil },
            set: { value in
                if let value {
                    timer.minutes = value
                    timer.enabled = true
                } else {
                    timer.enabled = false
                }
            }
        )
    }

    /// The presets, plus the saved value if it is not one of them.
    private var choices: [Int] {
        Self.presets.contains(timer.minutes) ? Self.presets : (Self.presets + [timer.minutes]).sorted()
    }

    private static func describe(_ minutes: Int) -> String {
        let hours = minutes / minutesPerHour
        let rest = minutes % minutesPerHour
        func unit(_ n: Int, _ name: String) -> String { "\(n) \(name)\(n == 1 ? "" : "s")" }
        switch (hours, rest) {
        case (0, _): return unit(rest, "minute")
        case (_, 0): return unit(hours, "hour")
        default: return "\(unit(hours, "hour")) \(unit(rest, "minute"))"
        }
    }
}

struct AddMenu: View {
    private static let menuIconSize: CGFloat = 16

    let store: RuleStore
    let title: String

    var body: some View {
        Menu {
            let running = store.addableRunningApps
            if running.isEmpty {
                Text("No other running apps")
            } else {
                Section("Running apps") {
                    ForEach(running, id: \.processIdentifier) { app in
                        Button {
                            if let url = app.bundleURL { withAnimation { store.add(appAt: url) } }
                        } label: {
                            Label {
                                Text(app.localizedName ?? app.bundleIdentifier ?? "App")
                            } icon: {
                                Image(nsImage: menuIcon(app.icon))
                            }
                        }
                    }
                }
            }
            Divider()
            Button("Choose from Applications…", action: choose)
        } label: {
            Label(title, systemImage: "plus")
        }
        .help("Add an app")
        .fixedSize()
    }

    private func menuIcon(_ image: NSImage?) -> NSImage {
        let icon = (image?.copy() as? NSImage) ?? NSImage()
        icon.size = NSSize(width: Self.menuIconSize, height: Self.menuIconSize)
        return icon
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        NSApp.activate()
        if panel.runModal() == .OK {
            withAnimation { panel.urls.forEach(store.add(appAt:)) }
        }
    }
}
