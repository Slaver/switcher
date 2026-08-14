import Foundation
import Testing
@testable import SwitcherCore

@Test func togglesCaseWithoutChangingNonLetters() {
    let transformer = LetterCaseTransformer()
    let locale = Locale(identifier: "en_US_POSIX")

    #expect(transformer.transform("Pizza 42!", using: .toggled, locale: locale) == "pIZZA 42!")
}

@Test func supportsCyrillicCase() {
    let transformer = LetterCaseTransformer()
    let locale = Locale(identifier: "ru_RU")

    #expect(transformer.transform("ПрИвЕт", using: .toggled, locale: locale) == "пРиВеТ")
}
