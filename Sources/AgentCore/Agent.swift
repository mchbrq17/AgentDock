import Foundation

public enum AgentState: Equatable {
    case waiting, working, idle
    case other(String)

    init(_ status: String?) {
        switch status {
        case "waiting": self = .waiting
        case "busy": self = .working
        case "idle": self = .idle
        default: self = .other(status ?? "unknown")
        }
    }

    public var label: String {
        switch self {
        case .waiting: return "waiting"
        case .working: return "working"
        case .idle: return "idle"
        case .other(let s): return s
        }
    }

    var rank: Int {
        switch self {
        case .waiting: return 0
        case .working: return 1
        case .other: return 2
        case .idle: return 3
        }
    }
}

public struct Agent: Identifiable, Decodable {
    public let pid: Int
    let sessionId: String?
    let name: String?
    public let cwd: String?
    let status: String?
    let startedAt: Double?
    public let waitingFor: String?

    public var id: Int { pid }
    public var key: String { sessionId ?? "pid \(pid)" }
    public var title: String { name.flatMap { $0.isEmpty ? nil : $0 } ?? "pid \(pid)" }
    public var folder: String { cwd.map { ($0 as NSString).lastPathComponent } ?? "" }
    public var state: AgentState { AgentState(status) }
    public var started: Date? { startedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }

    /// Hidden keys that stay hidden: the session is still listed and still idle.
    public static func stillHidden(_ hidden: Set<String>, in agents: [Agent]) -> Set<String> {
        hidden.intersection(agents.filter { $0.state == .idle }.map(\.key))
    }

    /// Parses `claude agents --json`, agents needing attention first.
    public static func parse(_ data: Data) throws -> [Agent] {
        try JSONDecoder().decode([Agent].self, from: data)
            .sorted { ($0.state.rank, $0.title) < ($1.state.rank, $1.title) }
    }
}
