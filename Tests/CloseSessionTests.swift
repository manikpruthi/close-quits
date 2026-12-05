import Foundation

@main
struct CloseSessionTests {
    @MainActor
    static func main() async {
        let session = CloseSession<String>()
        precondition(session.takeMouseDown(matching: 1) == nil)
        session.recordMouseDown("original", eventNumber: 1)
        precondition(session.takeMouseDown(matching: 1) == "original")
        precondition(session.takeMouseDown(matching: 1) == nil)

        session.recordMouseDown("stale", eventNumber: 2)
        precondition(session.takeMouseDown(matching: 3) == nil)
        precondition(session.takeMouseDown(matching: 2) == nil)
        session.recordMouseDown("old target", eventNumber: 4)
        session.recordMouseDown(nil, eventNumber: 5)
        precondition(session.takeMouseDown(matching: 5) == nil)
        print("PASS matching mouse pairs and discarded stale candidates")

        var quitRequests: [String] = []
        session.recordMouseDown("old session", eventNumber: 6)
        let queuedQuit = Task { @MainActor in
            session.performIfActive(while: { true }) {
                quitRequests.append("old session")
            }
        }
        session.cancel()
        let restarted = CloseSession<String>()
        await queuedQuit.value
        await Task.detached {
            // An AX query that began before cancellation reports a late result.
            session.recordMouseDown("late candidate", eventNumber: 7)
        }.value
        precondition(!session.isActive)
        precondition(session.takeMouseDown(matching: 6) == nil)
        precondition(session.takeMouseDown(matching: 7) == nil)
        precondition(restarted.takeMouseDown(matching: 6) == nil)
        precondition(quitRequests.isEmpty)
        print("PASS stopping the session cancels pending and queued work across restart")

        var trusted = true
        let permissionCheck = Task { @MainActor in
            restarted.performIfActive(while: { trusted }) {
                quitRequests.append("revoked")
            }
        }
        trusted = false
        await permissionCheck.value
        precondition(quitRequests.isEmpty)
        print("PASS permission checked at the effect boundary")

        let start = Date(timeIntervalSince1970: 100)
        let original = AppInstance(pid: 123, launchDate: start)
        let otherProcesses: [(Int32, Date?)] = [(123, nil), (123, start.addingTimeInterval(1)), (124, start)]
        for (pid, date) in otherProcesses {
            restarted.performIfActive(while: { original.matches(pid: pid, launchDate: date) }) {
                quitRequests.append("other process")
            }
        }
        precondition(quitRequests.isEmpty)
        restarted.performIfActive(while: { original.matches(pid: 123, launchDate: start) }) {
            quitRequests.append("original")
        }
        precondition(quitRequests == ["original"])
        print("PASS graceful request targets only the known original launch")
    }
}
