import CoreGraphics
import Foundation
import SwitcherCore

/// Installs a passive (listen-only) keyboard event tap and forwards minimal
/// event records to a handler on a dedicated serial queue.
///
/// The tap callback performs no allocation, Accessibility messaging, or layout
/// conversion: it copies one fixed-size record into a preallocated ring buffer
/// and returns immediately. A short-interval timer drains the buffer onto the
/// handler queue.
public final class EventTap {
    public typealias Handler = @Sendable (KeyEvent) -> Void

    fileprivate final class TapContext {
        let ring: EventRingBuffer
        var port: CFMachPort?
        init(ring: EventRingBuffer) {
            self.ring = ring
        }
    }

    private let queue: DispatchQueue
    private let context: TapContext
    private let handler: Handler
    private var port: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var timer: DispatchSourceTimer?

    /// `true` once the tap port has been created and enabled. A listen-only tap
    /// returns `nil` from `CGEvent.tapCreate` until the user has granted Input
    /// Monitoring, so the command layer polls this to know when to retry.
    public var isActive: Bool { port != nil }

    public init?(handler: @escaping Handler) {
        self.handler = handler
        self.queue = DispatchQueue(label: "com.switcher.event-tap", qos: .userInteractive)
        let ring = EventRingBuffer(capacity: 1024)
        self.context = TapContext(ring: ring)

        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
            | CGEventMask(1) << CGEventType.keyUp.rawValue
            | CGEventMask(1) << CGEventType.flagsChanged.rawValue

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: switcherEventTapCallback,
            userInfo: Unmanaged.passUnretained(context).toOpaque()
        ) else {
            return nil
        }
        self.port = port
        self.context.port = port

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            return nil
        }
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        startTimer()
    }

    deinit {
        timer?.cancel()
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        if let port = port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
    }

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(4))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let events = self.context.ring.drain()
            for event in events {
                self.handler(event)
            }
        }
        timer.resume()
        self.timer = timer
    }
}

private let switcherEventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let context = Unmanaged<EventTap.TapContext>.fromOpaque(userInfo).takeUnretainedValue()

    // Re-enable the tap if the system disabled it after a timeout.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let port = context.port {
            CGEvent.tapEnable(tap: port, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    guard type == .keyDown || type == .keyUp || type == .flagsChanged else {
        return Unmanaged.passUnretained(event)
    }

    // Ignore events the app injected itself so replacement text never retriggers.
    if event.getIntegerValueField(.eventSourceUserData) == SyntheticEventTag.value {
        return Unmanaged.passUnretained(event)
    }

    let keyCode = PhysicalKeyCode(rawValue: UInt16(event.getIntegerValueField(.keyboardEventKeycode)))
    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

    let kind: KeyEventKind
    switch type {
    case .keyDown: kind = .keyDown
    case .keyUp: kind = .keyUp
    default: kind = .flagsChanged
    }

    context.ring.enqueue(KeyEvent(
        kind: kind,
        keyCode: keyCode,
        modifiers: keyboardModifiers(from: event.flags),
        isRepeat: isRepeat,
        timestamp: ContinuousClock().now
    ))

    return Unmanaged.passUnretained(event)
}
