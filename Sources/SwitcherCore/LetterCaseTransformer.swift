import Foundation

public enum LetterCaseTransformation: Sendable {
    case lowercased
    case uppercased
    case toggled
}

public struct LetterCaseTransformer: Sendable {
    public init() {}

    public func transform(
        _ text: String,
        using transformation: LetterCaseTransformation,
        locale: Locale = .current
    ) -> String {
        switch transformation {
        case .lowercased:
            text.lowercased(with: locale)
        case .uppercased:
            text.uppercased(with: locale)
        case .toggled:
            String(text.map { character in
                let value = String(character)
                let lower = value.lowercased(with: locale)
                let upper = value.uppercased(with: locale)
                return value == lower && value != upper ? upper : lower
            }.joined())
        }
    }
}
