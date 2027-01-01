import AgentCore
import AppKit

private func run(_ path: String, _ arguments: [String]) -> String {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return "" }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

private func ps(_ field: String, _ pid: pid_t) -> String {
    run("/bin/ps", ["-o", "\(field)=", "-p", String(pid)])
}

/// The nearest ancestor of the session process that is a regular app (iTerm, IntelliJ, Claude…).
private func hostApp(of pid: pid_t) -> NSRunningApplication? {
    var current = pid
    while current > 1 {
        if let app = NSRunningApplication(processIdentifier: current), app.activationPolicy == .regular {
            return app
        }
        guard let parent = pid_t(ps("ppid", current)) else { return nil }
        current = parent
    }
    return nil
}

/// Desktop sessions record their app-side id in ~/.claude/sessions/<pid>.json.
private func desktopSessionId(of pid: Int) -> String? {
    let path = NSHomeDirectory() + "/.claude/sessions/\(pid).json"
    guard let data = FileManager.default.contents(atPath: path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    return json["hostSessionId"] as? String
}

private let selectITermTab = """
on run argv
    tell application "iTerm2"
        repeat with w in windows
            repeat with t in tabs of w
                repeat with s in sessions of t
                    if tty of s is (item 1 of argv) then
                        select w
                        select t
                        select s
                        return
                    end if
                end repeat
            end repeat
        end repeat
    end tell
end run
"""

/// Brings the session to the front as precisely as its host app allows.
func openSession(_ agent: Agent) {
    if let link = desktopLink(hostSessionId: desktopSessionId(of: agent.pid)) {
        NSWorkspace.shared.open(link)
        return
    }
    guard let app = hostApp(of: pid_t(agent.pid)), let bundle = app.bundleURL else {
        NSSound.beep() // e.g. a background session with no window
        return
    }
    if app.bundleIdentifier == "com.googlecode.iterm2" {
        _ = run("/usr/bin/osascript", ["-e", selectITermTab, "/dev/" + ps("tty", pid_t(agent.pid))])
    }
    // Opening the project folder focuses that JetBrains project window.
    // Only for real projects, so a click never creates a new one.
    var files: [URL] = []
    if app.bundleIdentifier?.hasPrefix("com.jetbrains.") == true, let cwd = agent.cwd,
       FileManager.default.fileExists(atPath: cwd + "/.idea") {
        files = [URL(fileURLWithPath: cwd)]
    }
    let configuration = NSWorkspace.OpenConfiguration()
    if files.isEmpty {
        NSWorkspace.shared.openApplication(at: bundle, configuration: configuration)
    } else {
        NSWorkspace.shared.open(files, withApplicationAt: bundle, configuration: configuration)
    }
}
