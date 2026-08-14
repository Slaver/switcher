import AppKit

/// Captures the general pasteboard so a paste-based replacement can restore the
/// user's clipboard afterwards.
///
/// The snapshot copies each item's raw data per type instead of holding the
/// `NSPasteboardItem` objects themselves. Re-writing captured `NSPasteboardItem`s
/// with `NSPasteboard.writeObjects(_:)` can raise an Objective-C exception (and
/// crash) when an item lazily resolves data that is no longer available, so the
/// restore path writes freshly-built items from the copied data instead.
public struct PasteboardSnapshot: @unchecked Sendable {
    private struct Item: Sendable {
        let types: [NSPasteboard.PasteboardType]
        let dataByType: [NSPasteboard.PasteboardType: Data]
    }

    private let items: [Item]

    public init(pasteboard: NSPasteboard = .general) {
        let items = pasteboard.pasteboardItems ?? []
        self.items = items.compactMap { item in
            var dataByType: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dataByType[type] = data
                }
            }
            guard !dataByType.isEmpty else { return nil }
            return Item(types: item.types, dataByType: dataByType)
        }
    }

    public func restore(to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }

        let restored = items.map { item -> NSPasteboardItem in
            let pasteboardItem = NSPasteboardItem()
            for type in item.types {
                if let data = item.dataByType[type] {
                    pasteboardItem.setData(data, forType: type)
                }
            }
            return pasteboardItem
        }
        pasteboard.writeObjects(restored)
    }
}
