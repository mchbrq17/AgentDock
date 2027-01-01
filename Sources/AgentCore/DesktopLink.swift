import Foundation

/// Deep link that opens one Claude Code session in the Claude desktop app.
public func desktopLink(hostSessionId: String?) -> URL? {
    guard let id = hostSessionId,
          id.range(of: "^local_[A-Za-z0-9-]{1,64}$", options: .regularExpression) != nil
    else { return nil }
    return URL(string: "claude://code/continue?session=\(id)")
}
