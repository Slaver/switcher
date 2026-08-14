import Testing
@testable import SwitcherEventTap
import SwitcherCore
import CoreGraphics

@Test func ringBufferPreservesOrderAndDrainsFully() {
    let ring = EventRingBuffer(capacity: 4)
    let base = ContinuousClock().now
    let e0 = KeyEvent(kind: .keyDown, keyCode: PhysicalKeyCode(rawValue: 0), timestamp: base)
    let e1 = KeyEvent(kind: .keyUp, keyCode: PhysicalKeyCode(rawValue: 1), timestamp: base)

    ring.enqueue(e0)
    ring.enqueue(e1)

    #expect(ring.drain() == [e0, e1])
    #expect(ring.drain() == [])
}

@Test func ringBufferDropsNewestWhenFull() {
    let ring = EventRingBuffer(capacity: 2)
    let base = ContinuousClock().now
    let e0 = KeyEvent(kind: .keyDown, keyCode: PhysicalKeyCode(rawValue: 0), timestamp: base)
    let e1 = KeyEvent(kind: .keyDown, keyCode: PhysicalKeyCode(rawValue: 1), timestamp: base)
    let e2 = KeyEvent(kind: .keyDown, keyCode: PhysicalKeyCode(rawValue: 2), timestamp: base)

    ring.enqueue(e0)
    ring.enqueue(e1)
    ring.enqueue(e2) // dropped: buffer is full

    #expect(ring.drain() == [e0, e1])
}

@Test func mapsCGEventFlagsToDomainModifiers() {
    #expect(keyboardModifiers(from: []) == [])
    #expect(keyboardModifiers(from: .maskControl) == .control)
    #expect(keyboardModifiers(from: .maskShift) == .shift)
    #expect(keyboardModifiers(from: .maskAlternate) == .option)
    #expect(keyboardModifiers(from: .maskCommand) == .command)
    #expect(keyboardModifiers(from: .maskSecondaryFn) == .function)
    #expect(keyboardModifiers(from: [.maskControl, .maskShift]) == [.control, .shift])
}

@Test func syntheticEventTagIsNonzeroSentinel() {
    #expect(SyntheticEventTag.value != 0)
}
