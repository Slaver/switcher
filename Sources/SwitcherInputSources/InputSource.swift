import Foundation

/// A stable, value-type description of a selectable keyboard input source.
///
/// The `id` is the source's `kTISPropertyInputSourceID`. Persist and compare this
/// identifier, never the localized name, because names are not stable across
/// locales and system updates.
public struct InputSource: Equatable, Hashable, Sendable {
    public let id: String
    public let localizedName: String

    public init(id: String, localizedName: String) {
        self.id = id
        self.localizedName = localizedName
    }
}

/// Errors surfaced by the input-source adapter. All are non-destructive: the
/// adapter never selects a source or alters state when an operation fails.
public enum InputSourceError: Error, Equatable, Sendable {
    /// The source is not a plain keyboard layout (for example an input method),
    /// so text conversion through `UCKeyTranslate` is not claimed for it.
    case notAKeyboardLayout(id: String)
    /// The source is a keyboard layout but exposes no `uchr` layout data.
    case missingLayoutData(id: String)
    /// `TISSelectInputSource` refused the selection (the source was likely
    /// disabled or deselected in the meantime).
    case selectionFailed(id: String, status: OSStatus)
    /// The requested source is not part of the current snapshot.
    case unknownSource(id: String)
}
