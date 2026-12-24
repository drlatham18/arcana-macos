import Foundation

/// What Arcana should do after the bundled Python engine exits unexpectedly.
enum EngineRestartDecision: Equatable {
    case restart(delay: TimeInterval)
    case giveUp
}

/// Bounded crash-recovery policy for the companion engine.
///
/// Consecutive unexpected exits schedule exponential backoff. A run that stays
/// up for `healthyUptime` clears the failure count, so a later isolated crash
/// starts the budget over. After `maxRestarts` automatic attempts the policy
/// stops, which prevents a missing or permanently broken runtime from spinning.
struct EngineRestartPolicy: Equatable {
    let maxRestarts: Int
    let initialDelay: TimeInterval
    let maxDelay: TimeInterval
    let healthyUptime: TimeInterval

    private(set) var consecutiveCrashes = 0
    private(set) var startedAt: Date?

    init(
        maxRestarts: Int = 5,
        initialDelay: TimeInterval = 0.5,
        maxDelay: TimeInterval = 8,
        healthyUptime: TimeInterval = 30
    ) {
        self.maxRestarts = max(0, maxRestarts)
        self.initialDelay = max(0, initialDelay)
        self.maxDelay = max(self.initialDelay, maxDelay)
        self.healthyUptime = max(0, healthyUptime)
    }

    var remainingRestarts: Int { max(0, maxRestarts - consecutiveCrashes) }

    mutating func markStarted(at date: Date = Date()) {
        startedAt = date
    }

    /// Record an unexpected engine exit and decide whether to start it again.
    mutating func noteUnexpectedExit(at date: Date = Date()) -> EngineRestartDecision {
        if let startedAt, date.timeIntervalSince(startedAt) >= healthyUptime {
            consecutiveCrashes = 0
        }
        consecutiveCrashes += 1
        startedAt = nil
        if consecutiveCrashes > maxRestarts {
            return .giveUp
        }
        let exponent = Double(consecutiveCrashes - 1)
        let delay = min(maxDelay, initialDelay * pow(2.0, exponent))
        return .restart(delay: delay)
    }

    /// Manual restart restores the full crash budget.
    mutating func reset() {
        consecutiveCrashes = 0
        startedAt = nil
    }
}

/// Keeps only the newest stderr bytes so crash diagnostics stay bounded.
struct EngineStderrBuffer: Equatable {
    let capacity: Int
    private(set) var data = Data()

    init(capacity: Int = 8192) {
        self.capacity = max(0, capacity)
    }

    var isEmpty: Bool { data.isEmpty }

    var text: String { String(decoding: data, as: UTF8.self) }

    mutating func append(_ chunk: Data) {
        guard capacity > 0, !chunk.isEmpty else { return }
        if chunk.count >= capacity {
            data = Data(chunk.suffix(capacity))
            return
        }
        data.append(chunk)
        if data.count > capacity {
            data.removeFirst(data.count - capacity)
        }
    }

    mutating func reset() {
        data.removeAll(keepingCapacity: true)
    }
}
