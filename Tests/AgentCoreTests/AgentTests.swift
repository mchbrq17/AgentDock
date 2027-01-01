import Foundation
import Testing
@testable import AgentCore

private func parse(_ json: String) throws -> [Agent] { try Agent.parse(Data(json.utf8)) }

@Test func parsesSession() throws {
    let a = try parse(#"[{"pid":1,"cwd":"/x/p3","kind":"interactive","startedAt":1000,"sessionId":"s","name":"N","status":"busy"}]"#)[0]
    #expect(a.title == "N")
    #expect(a.folder == "p3")
    #expect(a.state == .working)
    #expect(a.started == Date(timeIntervalSince1970: 1))
}

@Test func toleratesMissingAndUnknownFields() throws {
    let a = try parse(#"[{"pid":7},{"pid":8,"status":"paused","name":""}]"#)
    #expect(a[0].title == "pid 7")
    #expect(a[0].state == .other("unknown"))
    #expect(a[1].state == .other("paused"))
    #expect(a[1].title == "pid 8")
}

@Test func emptyListIsValid() throws { #expect(try parse("[]").isEmpty) }

@Test func invalidOutputThrows() {
    #expect(throws: (any Error).self) { try parse("not json") }
}

@Test func waitingSortsFirst() throws {
    let a = try parse(#"[{"pid":1,"status":"idle"},{"pid":2,"status":"busy"},{"pid":3,"status":"waiting"}]"#)
    #expect(a.map(\.pid) == [3, 2, 1])
}

@Test func hiddenStaysOnlyWhileIdleAndPresent() throws {
    let a = try parse(#"[{"pid":1,"sessionId":"a","status":"idle"},{"pid":2,"sessionId":"b","status":"busy"},{"pid":3,"status":"idle"}]"#)
    #expect(Agent.stillHidden(["a", "b", "gone", "pid 3"], in: a) == ["a", "pid 3"])
}

@Test func desktopLinkAcceptsOnlyLocalSessionIds() {
    #expect(desktopLink(hostSessionId: "local_4b03-a1")?.absoluteString == "claude://code/continue?session=local_4b03-a1")
    #expect(desktopLink(hostSessionId: "abc") == nil)
    #expect(desktopLink(hostSessionId: "local_a&b=1") == nil)
    #expect(desktopLink(hostSessionId: nil) == nil)
}
