import Foundation

@main
struct EngineLifecycleTests {
    static func main() {
        var passed = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            passed += 1
        }

        let t0 = Date(timeIntervalSince1970: 1_000)

        var policy = EngineRestartPolicy(maxRestarts: 5, initialDelay: 0.5, maxDelay: 8, healthyUptime: 30)
        policy.markStarted(at: t0)
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(1)) == .restart(delay: 0.5), "First crash uses the initial delay")
        check(policy.consecutiveCrashes == 1, "First crash increments the failure count")
        check(policy.remainingRestarts == 4, "Budget shrinks after a scheduled restart")

        policy.markStarted(at: t0.addingTimeInterval(2))
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(3)) == .restart(delay: 1.0), "Second crash doubles the delay")
        policy.markStarted(at: t0.addingTimeInterval(4))
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(5)) == .restart(delay: 2.0), "Third crash continues exponential backoff")
        policy.markStarted(at: t0.addingTimeInterval(6))
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(7)) == .restart(delay: 4.0), "Fourth crash continues exponential backoff")
        policy.markStarted(at: t0.addingTimeInterval(8))
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(9)) == .restart(delay: 8.0), "Fifth crash is capped at the maximum delay")
        policy.markStarted(at: t0.addingTimeInterval(10))
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(11)) == .giveUp, "Crash budget exhaustion stops auto-restart")
        check(policy.remainingRestarts == 0, "No automatic restarts remain after the budget is spent")
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(12)) == .giveUp, "Further crashes stay exhausted until reset")

        policy.reset()
        check(policy.consecutiveCrashes == 0 && policy.remainingRestarts == 5, "Manual reset restores the crash budget")
        policy.markStarted(at: t0)
        check(policy.noteUnexpectedExit(at: t0.addingTimeInterval(1)) == .restart(delay: 0.5), "Reset policy starts backoff over")

        var healthy = EngineRestartPolicy(maxRestarts: 5, initialDelay: 0.5, maxDelay: 8, healthyUptime: 30)
        healthy.markStarted(at: t0)
        _ = healthy.noteUnexpectedExit(at: t0.addingTimeInterval(1))
        healthy.markStarted(at: t0.addingTimeInterval(2))
        _ = healthy.noteUnexpectedExit(at: t0.addingTimeInterval(3))
        check(healthy.consecutiveCrashes == 2, "Short-lived crashes accumulate")
        healthy.markStarted(at: t0.addingTimeInterval(4))
        check(healthy.noteUnexpectedExit(at: t0.addingTimeInterval(40)) == .restart(delay: 0.5), "Healthy uptime resets the failure count")
        check(healthy.consecutiveCrashes == 1, "A crash after healthy uptime counts as the first failure")

        var capped = EngineRestartPolicy(maxRestarts: 3, initialDelay: 1, maxDelay: 2, healthyUptime: 10)
        capped.markStarted(at: t0)
        check(capped.noteUnexpectedExit(at: t0.addingTimeInterval(0.1)) == .restart(delay: 1), "Custom initial delay is honored")
        capped.markStarted(at: t0.addingTimeInterval(1))
        check(capped.noteUnexpectedExit(at: t0.addingTimeInterval(1.1)) == .restart(delay: 2), "Backoff respects the configured cap")
        capped.markStarted(at: t0.addingTimeInterval(2))
        check(capped.noteUnexpectedExit(at: t0.addingTimeInterval(2.1)) == .restart(delay: 2), "Third allowed restart stays at the cap")
        capped.markStarted(at: t0.addingTimeInterval(3))
        check(capped.noteUnexpectedExit(at: t0.addingTimeInterval(3.1)) == .giveUp, "Custom crash budget is enforced")

        var zero = EngineRestartPolicy(maxRestarts: 0, initialDelay: 0.5, maxDelay: 8, healthyUptime: 30)
        zero.markStarted(at: t0)
        check(zero.noteUnexpectedExit(at: t0.addingTimeInterval(1)) == .giveUp, "A zero restart budget never auto-restarts")

        var buffer = EngineStderrBuffer(capacity: 8)
        buffer.append(Data("abcd".utf8))
        check(buffer.text == "abcd", "Buffer stores the first chunk")
        buffer.append(Data("efghij".utf8))
        check(buffer.data.count == 8, "Buffer never grows past capacity")
        check(buffer.text == "cdefghij", "Buffer keeps the newest bytes")
        buffer.append(Data("0123456789".utf8))
        check(buffer.text == "23456789", "Oversized chunks keep only the trailing capacity")
        buffer.reset()
        check(buffer.isEmpty && buffer.text.isEmpty, "Reset clears captured stderr")

        var emptyCap = EngineStderrBuffer(capacity: 0)
        emptyCap.append(Data("ignored".utf8))
        check(emptyCap.isEmpty, "A zero-capacity buffer discards stderr")

        print("\(passed) engine lifecycle checks passed")
    }
}
