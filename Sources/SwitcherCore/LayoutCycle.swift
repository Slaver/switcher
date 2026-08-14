public struct LayoutCycle<Element: Equatable & Sendable>: Sendable {
    public private(set) var elements: [Element]

    public init(_ elements: [Element]) {
        self.elements = elements
    }

    public func next(after current: Element) -> Element? {
        guard !elements.isEmpty else { return nil }
        guard let index = elements.firstIndex(of: current) else {
            return elements.first
        }
        return elements[(index + 1) % elements.count]
    }

    public mutating func replaceElements(with elements: [Element]) {
        self.elements = elements
    }
}
