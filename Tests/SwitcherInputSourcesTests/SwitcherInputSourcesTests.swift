import Testing
@testable import SwitcherInputSources
import SwitcherCore

/// The tests here touch the Text Input Source Services and Carbon layout APIs,
/// which are not thread-safe. They run serialized so Swift Testing's parallel
/// runner never invokes them concurrently.
@Suite(.serialized)
struct SwitcherInputSourcesTests {
    @Test func mapsDomainModifiersToUCKeyTranslateBits() {
        #expect(KeyboardLayoutTranslator.ucModifierState([], capsLock: false) == 0)
        #expect(KeyboardLayoutTranslator.ucModifierState(.command, capsLock: false) == 1)
        #expect(KeyboardLayoutTranslator.ucModifierState(.shift, capsLock: false) == 2)
        #expect(KeyboardLayoutTranslator.ucModifierState(.option, capsLock: false) == 8)
        #expect(KeyboardLayoutTranslator.ucModifierState(.control, capsLock: false) == 16)
        #expect(KeyboardLayoutTranslator.ucModifierState([.shift, .option], capsLock: false) == 10)
        #expect(KeyboardLayoutTranslator.ucModifierState([], capsLock: true) == 4)
    }

    @Test func currentLayoutIsInEnumeratedList() {
        let controller = InputSourceController()
        guard let current = controller.current else { return }
        #expect(controller.sources.contains(current))
    }

    @Test func cycleReturnsNextLayoutInUserOrder() {
        let controller = InputSourceController()
        guard controller.sources.count >= 2 else { return }

        let first = controller.sources[0]
        let second = controller.sources[1]
        #expect(controller.next(after: first) == second)

        let last = controller.sources[controller.sources.count - 1]
        #expect(controller.next(after: last) == first, "the cycle must wrap around, never bounce back")
    }

    @Test func selectingUnknownSourceThrows() {
        let controller = InputSourceController()
        let bogus = InputSource(id: "com.example.switcher.nonexistent", localizedName: "Bogus")

        #expect(throws: InputSourceError.self) {
            try controller.select(bogus)
        }
    }

    @Test func translatorForUnknownSourceThrows() {
        let controller = InputSourceController()
        let bogus = InputSource(id: "com.example.switcher.nonexistent", localizedName: "Bogus")

        #expect(throws: InputSourceError.self) {
            _ = try controller.translator(for: bogus)
        }
    }

    @Test func translatesKeysForCurrentLayout() throws {
        let controller = InputSourceController()
        guard let current = controller.current else {
            // The current source is an input method, or no layout is enabled here.
            return
        }
        let translator = try controller.translator(for: current)

        var dead: UInt32 = 0
        let text = translator.translate(
            keyCode: PhysicalKeyCode(rawValue: 0),
            modifiers: [],
            deadKeyState: &dead
        )
        #expect(!text.isEmpty, "the ANSI 'a' key should produce a character in every layout")

        let keyLayout = translator.makeKeyLayout()
        #expect(!keyLayout.isEmpty)
    }
}
