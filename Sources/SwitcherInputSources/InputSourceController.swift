import Carbon
import Foundation
import SwitcherCore

/// Adapter over the Text Input Source Services API.
///
/// Enumerates the enabled keyboard-layout input sources in the user's explicit
/// order, reports the currently selected source, selects a source, and vends
/// `KeyboardLayoutTranslator` instances for physical-key translation. Enabled
/// input methods are skipped and surfaced as `unsupportedSourceNames` so the UI
/// can warn the user non-destructively.
///
/// The underlying Carbon APIs (notably `LMGetKbdType` and the TIS functions) are
/// not thread-safe, so confine use of one controller to a single thread or a
/// serial dispatch queue.
public final class InputSourceController {
    private var referenceByID: [String: TISInputSource] = [:]
    public private(set) var sources: [InputSource] = []
    public private(set) var unsupportedSourceNames: [String] = []

    public init() {
        reload()
    }

    public func reload() {
        referenceByID.removeAll(keepingCapacity: true)
        sources.removeAll(keepingCapacity: true)
        unsupportedSourceNames.removeAll(keepingCapacity: true)

        guard let list = Self.enabledKeyboardSources() else { return }

        for index in 0..<CFArrayGetCount(list) {
            guard let source = Self.retainedSource(at: index, in: list) else { continue }
            guard let id = Self.stringProperty(kTISPropertyInputSourceID, from: source),
                  let name = Self.stringProperty(kTISPropertyLocalizedName, from: source) else {
                continue
            }

            let type = Self.stringProperty(kTISPropertyInputSourceType, from: source)
            if type == (kTISTypeKeyboardLayout as String) {
                referenceByID[id] = source
                sources.append(InputSource(id: id, localizedName: name))
            } else {
                unsupportedSourceNames.append(name)
            }
        }
    }

    /// The currently selected source, when it is one of the enumerated layouts.
    public var current: InputSource? {
        guard let ref = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let id = Self.stringProperty(kTISPropertyInputSourceID, from: ref) else {
            return nil
        }
        return sources.first { $0.id == id }
    }

    /// The next source in user order after `current`, wrapping around. Returns
    /// `nil` when fewer than two layouts are available.
    public func next(after current: InputSource) -> InputSource? {
        LayoutCycle(sources).next(after: current)
    }

    @discardableResult
    public func select(_ source: InputSource) throws -> InputSource {
        guard let ref = referenceByID[source.id] else {
            throw InputSourceError.unknownSource(id: source.id)
        }
        let status = TISSelectInputSource(ref)
        guard status == noErr else {
            throw InputSourceError.selectionFailed(id: source.id, status: status)
        }
        return source
    }

    public func translator(for source: InputSource) throws -> KeyboardLayoutTranslator {
        guard let ref = referenceByID[source.id] else {
            throw InputSourceError.unknownSource(id: source.id)
        }
        guard let uchrData = Self.uchrData(for: ref) else {
            throw InputSourceError.missingLayoutData(id: source.id)
        }
        return KeyboardLayoutTranslator(
            uchrData: uchrData,
            keyboardType: LMGetKbdType(),
            sourceID: source.id
        )
    }

    // MARK: - TIS helpers

    private static func enabledKeyboardSources() -> CFArray? {
        let properties: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as CFString,
            kTISPropertyInputSourceIsEnabled: kCFBooleanTrue as Any,
        ]
        return TISCreateInputSourceList(properties as CFDictionary, false)?.takeRetainedValue()
    }

    private static func retainedSource(at index: CFIndex, in list: CFArray) -> TISInputSource? {
        let raw = CFArrayGetValueAtIndex(list, index)
        guard let raw else { return nil }
        return Unmanaged<TISInputSource>.fromOpaque(raw).retain().takeRetainedValue()
    }

    private static func stringProperty(_ key: CFString, from source: TISInputSource) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    private static func uchrData(for source: TISInputSource) -> Data? {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        // Verify the property is actually CFData before reinterpreting it. The
        // type check avoids force-casting a value that may be NULL or a
        // different CF type (for example for input methods).
        guard CFGetTypeID(Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue()) == CFDataGetTypeID() else {
            return nil
        }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        let length = CFDataGetLength(data)
        guard length > 0, let bytes = CFDataGetBytePtr(data) else { return nil }
        return Data(bytes: bytes, count: length)
    }
}
