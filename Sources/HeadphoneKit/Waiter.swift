import Foundation

/// Waits for one callback-delivered result, or fails after a timeout.
@MainActor
final class Waiter<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, any Error>?
    private var timeout: Task<Void, Never>?

    /// Waits for the next result. A second wait while one is pending fails
    /// at once rather than replacing the first.
    func wait(upTo duration: Duration, timeoutError: any Error) async throws -> Value {
        guard continuation == nil else { throw WaiterError.busy }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            timeout = Task { [weak self] in
                try? await Task.sleep(for: duration)
                guard !Task.isCancelled else { return }
                self?.resume(throwing: timeoutError)
            }
        }
    }

    func resume(returning value: Value) {
        take()?.resume(returning: value)
    }

    func resume(throwing error: any Error) {
        take()?.resume(throwing: error)
    }

    /// Hands over the pending wait, ending its timeout so that it can't
    /// fail a later wait.
    private func take() -> CheckedContinuation<Value, any Error>? {
        timeout?.cancel()
        timeout = nil
        defer { continuation = nil }
        return continuation
    }
}

enum WaiterError: Error {
    /// Something is already waiting.
    case busy
}

/// Runs `body` on the main actor: right away when called on the main thread,
/// as IOBluetooth's channel callbacks are, otherwise soon after, in order.
/// Some IOBluetooth notifications arrive on other threads.
func onMainActor(_ body: @escaping @MainActor @Sendable () -> Void) {
    if Thread.isMainThread {
        MainActor.assumeIsolated(body)
    } else {
        DispatchQueue.main.async(execute: body)
    }
}
