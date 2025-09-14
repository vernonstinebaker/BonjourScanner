import Foundation

/// Async polling utility for tests to replace fixed sleeps.
/// Evaluates the predicate periodically until it returns true or timeout elapses.
/// Returns true on success, false if the timeout expired.
func waitFor(timeout: TimeInterval = 1.0,
             pollInterval: TimeInterval = 0.05,
             _ predicate: @escaping () async -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await predicate() { return true }
        try? await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
    }
    // One final check after timeout
    return await predicate()
}

/// Synchronous convenience wrapper for non-async predicates.
@MainActor
func waitForSync(timeout: TimeInterval = 1.0,
                 pollInterval: TimeInterval = 0.05,
                 _ predicate: @escaping () -> Bool) async -> Bool {
    await waitFor(timeout: timeout, pollInterval: pollInterval) { predicate() }
}
