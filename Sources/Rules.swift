import AppKit
import Observation

/// One timer: whether it is on, and after how many idle minutes it fires.
struct IdleTimer: Codable, Hashable {
    var enabled: Bool
    var minutes: Int
}

/// Each app has its own Hide timer and Quit timer. Either, both or neither can be on.
struct AppRule: Codable, Identifiable, Hashable {
    static let defaultHideMinutes = 10
    static let defaultQuitMinutes = 60

    var bundleID: String
    var name: String
    var path: String
    var hide = IdleTimer(enabled: true, minutes: defaultHideMinutes)
    var quit = IdleTimer(enabled: false, minutes: defaultQuitMinutes)

    var id: String { bundleID }
    var isActive: Bool { hide.enabled || quit.enabled }

    init(bundleID: String, name: String, path: String) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }

    private enum CodingKeys: String, CodingKey {
        case bundleID, name, path, hide, quit
        // Version 1 stored one action per app.
        case action, minutes, enabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        if let hide = try c.decodeIfPresent(IdleTimer.self, forKey: .hide),
           let quit = try c.decodeIfPresent(IdleTimer.self, forKey: .quit) {
            self.hide = hide
            self.quit = quit
            return
        }
        let action = try c.decodeIfPresent(String.self, forKey: .action) ?? "hide"
        let minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? Self.defaultHideMinutes
        let enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hide = IdleTimer(enabled: enabled && action == "hide", minutes: action == "hide" ? minutes : Self.defaultHideMinutes)
        quit = IdleTimer(enabled: enabled && action == "quit", minutes: action == "quit" ? minutes : Self.defaultQuitMinutes)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(bundleID, forKey: .bundleID)
        try c.encode(name, forKey: .name)
        try c.encode(path, forKey: .path)
        try c.encode(hide, forKey: .hide)
        try c.encode(quit, forKey: .quit)
    }
}

/// Holds the rules and applies them. An app's idle time starts when it stops
/// being the frontmost app. The frontmost app is never hidden or quit.
@MainActor
@Observable
final class RuleStore {
    static let minuteRange = 1...1440

    private static let rulesKey = "rules"
    private static let pausedKey = "paused"
    private static let tickSeconds: TimeInterval = 10
    private static let secondsPerMinute: TimeInterval = 60

    var rules: [AppRule] = [] { didSet { save() } }
    var paused = false {
        didSet {
            UserDefaults.standard.set(paused, forKey: Self.pausedKey)
            // The shell (AppDelegate) watches this to flip the menu-bar icon,
            // wherever the pause is toggled from.
            pausedDidChange?()
        }
    }
    /// Set by the shell so the menu-bar icon follows the pause state.
    @ObservationIgnored var pausedDidChange: (() -> Void)?
    private(set) var now = Date()
    /// Observed, so the Add menu updates as apps launch and quit.
    private(set) var runningApps = NSWorkspace.shared.runningApplications

    @ObservationIgnored private var idleSince: [String: Date] = [:]
    @ObservationIgnored private var quitRetryAfter: [String: Date] = [:]
    @ObservationIgnored private var frontBundleID: String?
    @ObservationIgnored private var timer: Timer?

    init() {
        Self.migrateFromLegacyDomain()
        if let data = UserDefaults.standard.data(forKey: Self.rulesKey),
           let saved = try? JSONDecoder().decode([AppRule].self, from: data) {
            rules = saved
        }
        paused = UserDefaults.standard.bool(forKey: Self.pausedKey)

        let workspace = NSWorkspace.shared
        frontBundleID = workspace.frontmostApplication?.bundleIdentifier
        // Apps already running when we start get a full timeout from now.
        for app in workspace.runningApplications {
            if let id = app.bundleIdentifier { idleSince[id] = now }
        }
        observe(workspace)

        timer = Timer.scheduledTimer(withTimeInterval: Self.tickSeconds, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
    }

    /// One-time migration from the pre-release bundle id (`local.quiescence`),
    /// which held the same `rules` JSON and the same `paused` flag. Copies the
    /// bytes across as-is; the old domain is left untouched, so the pre-release
    /// build keeps working until it is replaced. Runs only when the new domain
    /// has no rules yet, so a migrated install is never overwritten.
    private static func migrateFromLegacyDomain() {
        guard UserDefaults.standard.data(forKey: rulesKey) == nil,
              let legacy = UserDefaults(suiteName: "local.quiescence"),
              let data = legacy.data(forKey: rulesKey) else { return }
        UserDefaults.standard.set(data, forKey: rulesKey)
        if legacy.bool(forKey: pausedKey) {
            UserDefaults.standard.set(true, forKey: pausedKey)
        }
        quLog("migrated \(data.count) bytes of rules from local.quiescence")
    }

    // MARK: Rules

    func contains(_ bundleID: String) -> Bool {
        rules.contains { $0.bundleID == bundleID }
    }

    func add(appAt url: URL) {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !contains(id) else { return }
        if id == Bundle.main.bundleIdentifier { return }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        rules.append(AppRule(bundleID: id, name: name, path: url.path))
        rules.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        quLog("added rule: \(name) (\(id)) at \(url.path)")
    }

    func remove(_ bundleID: String) {
        if let rule = rules.first(where: { $0.bundleID == bundleID }) {
            quLog("removed rule: \(rule.name) (\(bundleID))")
        }
        rules.removeAll { $0.bundleID == bundleID }
    }

    /// Running, regular apps that have no rule yet, for the Add menu.
    var addableRunningApps: [NSRunningApplication] {
        runningApps
            .filter { $0.activationPolicy == .regular && $0.bundleURL != nil }
            .filter { app in
                guard let id = app.bundleIdentifier else { return false }
                return id != Bundle.main.bundleIdentifier && !contains(id)
            }
            .sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }
    }

    /// Short status for a rule, for the settings list.
    func status(for rule: AppRule) -> String {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: rule.bundleID)
        guard let app = running.first else { return "Not running" }
        if app.isActive { return "In use" }
        let since = idleSince[rule.bundleID] ?? now
        let idleMinutes = Int(now.timeIntervalSince(since) / Self.secondsPerMinute)
        let idle = idleMinutes < 1 ? "under a minute" : "\(idleMinutes) min"
        return app.isHidden ? "Hidden, idle \(idle)" : "Idle \(idle)"
    }

    // MARK: Tracking

    private func observe(_ workspace: NSWorkspace) {
        let centre = workspace.notificationCenter
        func on(_ name: Notification.Name, _ handler: @escaping @MainActor (NSRunningApplication) -> Void) {
            centre.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                MainActor.assumeIsolated { handler(app) }
            }
        }

        on(NSWorkspace.didActivateApplicationNotification) { [weak self] app in
            guard let self else { return }
            if let previous = self.frontBundleID { self.idleSince[previous] = Date() }
            self.frontBundleID = app.bundleIdentifier
        }
        on(NSWorkspace.didLaunchApplicationNotification) { [weak self] app in
            if let id = app.bundleIdentifier { self?.idleSince[id] = Date() }
            self?.runningApps = NSWorkspace.shared.runningApplications
        }
        on(NSWorkspace.didUnhideApplicationNotification) { [weak self] app in
            if let id = app.bundleIdentifier { self?.idleSince[id] = Date() }
        }
        on(NSWorkspace.didTerminateApplicationNotification) { [weak self] app in
            if let id = app.bundleIdentifier {
                self?.idleSince[id] = nil
                self?.quitRetryAfter[id] = nil
            }
            self?.runningApps = NSWorkspace.shared.runningApplications
        }
    }

    private func tick() {
        now = Date()
        guard !paused else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication

        for rule in rules where rule.isActive {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: rule.bundleID) {
                // Never touch the app the user is working in, however long the timeout.
                if app.isActive || app == frontmost { continue }

                if idleSince[rule.bundleID] == nil { idleSince[rule.bundleID] = now }
                let idle = now.timeIntervalSince(idleSince[rule.bundleID] ?? now)
                func due(_ timer: IdleTimer) -> Bool {
                    timer.enabled && idle >= Double(timer.minutes) * Self.secondsPerMinute
                }

                if due(rule.quit), (quitRetryAfter[rule.bundleID] ?? .distantPast) <= now {
                    quLog("quit timer fired: \(rule.name)")
                    app.terminate()
                    // If the app refuses (for example, an unsaved document), wait a full timeout before asking again.
                    quitRetryAfter[rule.bundleID] = now.addingTimeInterval(Double(rule.quit.minutes) * Self.secondsPerMinute)
                } else if due(rule.hide), !app.isHidden {
                    // Hiding does not reset idle time, so a later Quit timer still runs.
                    quLog("hide timer fired: \(rule.name)")
                    app.hide()
                }
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: Self.rulesKey)
        }
    }
}
