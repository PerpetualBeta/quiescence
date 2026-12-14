import Foundation

// Diagnostic logging — off by default, enabled per-machine via:
//   defaults write cc.jorviksoftware.Quiescence debugLogging -bool YES
//   defaults delete cc.jorviksoftware.Quiescence debugLogging   # turn off
// When on, timestamped lines are appended to
//   ~/Library/Logs/Quiescence/quiescence.log
// and the run before the last rotation is kept in quiescence.log.1.
//
// Never write to Console/stderr or /tmp. This mirrors the Jorvik logging convention: a
// symlink-safe append to a 0700 directory, gated behind a UserDefaults flag read on every
// call. The rules name the user's apps, so the log stays on this Mac, is private to this
// user, and is never written unless the user turns it on.

private let quLogDirectory: URL = FileManager.default
    .urls(for: .libraryDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Logs", isDirectory: true)
    .appendingPathComponent("Quiescence", isDirectory: true)
private let quLogPath = quLogDirectory.appendingPathComponent("quiescence.log").path
private let quPreviousLogPath = quLogDirectory.appendingPathComponent("quiescence.log.1").path

private let quLogQueue = DispatchQueue(label: "cc.jorviksoftware.Quiescence.log")
private let quLogFmt: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    return f
}()

/// Rotate once the live log passes this many bytes, keeping one previous generation, so
/// the logs can never occupy more than twice this figure.
///
/// 4 MB by default, as in the rest of the estate. A tick that fires hides or quits at most
/// one app, so 4 MB holds a very long time of use. A knob, for a long diagnostic session:
///
///     defaults write cc.jorviksoftware.Quiescence debugLogMaxBytes -int 20971520
private var quLogMaxBytes: Int {
    let stored = UserDefaults.standard.integer(forKey: "debugLogMaxBytes")
    return stored > 0 ? stored : 4 * 1024 * 1024
}

/// Takes its message as an autoclosure, so a disabled call builds no string.
func quLog(_ msg: @autoclosure () -> String) {
    guard UserDefaults.standard.bool(forKey: "debugLogging") else { return }
    let line = "\(quLogFmt.string(from: Date()))  \(msg())\n"
    let limit = quLogMaxBytes
    quLogQueue.async {
        quAppend(line)
        // One process and one serial queue write this file, so the size read here is
        // the file just written to, and nothing can rotate it in between.
        var info = stat()
        guard stat(quLogPath, &info) == 0, info.st_size >= limit else { return }
        unlink(quPreviousLogPath)
        guard rename(quLogPath, quPreviousLogPath) == 0 else { return }
        quAppend("\(quLogFmt.string(from: Date()))  log rotated at \(info.st_size) bytes; the run before this is in quiescence.log.1\n")
    }
}

/// Appends one line. Runs on `quLogQueue` only.
private func quAppend(_ line: String) {
    guard let data = line.data(using: .utf8) else { return }
    try? FileManager.default.createDirectory(at: quLogDirectory, withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o700])
    // O_NOFOLLOW + 0700 parent dir closes the symlink-attack vector.
    let fd = open(quLogPath, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { return }
    defer { close(fd) }
    data.withUnsafeBytes { _ = write(fd, $0.baseAddress, $0.count) }
}
