import Foundation

/// The lifetime of one uninterrupted event tap. The main actor cancels the
/// session and performs quit requests. The detector queue pairs mouse events.
final class CloseSession<Candidate: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true
    private var pending: (eventNumber: Int64, candidate: Candidate)?

    var isActive: Bool { lock.withLock { active } }

    func recordMouseDown(_ candidate: Candidate?, eventNumber: Int64, bypassQuit: Bool = false) {
        lock.withLock {
            if active {
                pending = bypassQuit ? nil : candidate.map { (eventNumber, $0) }
            }
        }
    }

    func takeMouseDown(matching eventNumber: Int64, bypassQuit: Bool = false) -> Candidate? {
        lock.withLock {
            defer { pending = nil }
            guard !bypassQuit, let pending, pending.eventNumber == eventNumber else { return nil }
            return pending.candidate
        }
    }

    @MainActor
    func cancel() {
        lock.withLock {
            active = false
            pending = nil
        }
    }

    @MainActor
    func performIfActive(while allowed: () -> Bool, _ action: () -> Void) {
        guard isActive, allowed() else { return }
        action()
    }
}

/// A PID alone can refer to a different app by the time a click is confirmed.
struct AppInstance: Sendable {
    let pid: Int32
    let launchDate: Date

    func matches(pid: Int32, launchDate: Date?) -> Bool {
        self.pid == pid && self.launchDate == launchDate
    }
}
