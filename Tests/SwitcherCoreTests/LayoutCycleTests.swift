import Testing
@testable import SwitcherCore

@Test func cyclesThroughThreeLayoutsInOrder() {
    let cycle = LayoutCycle(["pl", "en", "ru"])

    #expect(cycle.next(after: "pl") == "en")
    #expect(cycle.next(after: "en") == "ru")
    #expect(cycle.next(after: "ru") == "pl")
}

@Test func startsAtFirstLayoutWhenCurrentLayoutIsUnknown() {
    let cycle = LayoutCycle(["en", "ru"])
    #expect(cycle.next(after: "de") == "en")
}

@Test func emptyCycleHasNoNextLayout() {
    let cycle = LayoutCycle<String>([])
    #expect(cycle.next(after: "en") == nil)
}
