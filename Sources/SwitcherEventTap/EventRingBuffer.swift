import Foundation
import SwitcherCore
import os

/// A fixed-capacity, single-producer/single-consumer ring buffer used to hand
/// minimal event records out of the event-tap callback without allocating.
/// When full, new records are dropped rather than blocking the producer.
final class EventRingBuffer: @unchecked Sendable {
    private let capacity: Int
    private let storage: UnsafeMutablePointer<KeyEvent?>
    private let lock = OSAllocatedUnfairLock()
    private var head = 0
    private var tail = 0
    private var count = 0

    init(capacity: Int) {
        self.capacity = max(1, capacity)
        self.storage = .allocate(capacity: self.capacity)
        self.storage.initialize(repeating: nil, count: self.capacity)
    }

    deinit {
        storage.deinitialize(count: capacity)
        storage.deallocate()
    }

    func enqueue(_ event: KeyEvent) {
        lock.withLock {
            guard count < capacity else { return }
            storage[head] = event
            head = (head + 1) % capacity
            count += 1
        }
    }

    func drain() -> [KeyEvent] {
        lock.withLock {
            var result: [KeyEvent] = []
            result.reserveCapacity(count)
            while count > 0 {
                if let event = storage[tail] {
                    result.append(event)
                    storage[tail] = nil
                }
                tail = (tail + 1) % capacity
                count -= 1
            }
            return result
        }
    }
}
