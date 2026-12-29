import Foundation
import SwiftUI // for Array.move(fromOffsets:toOffset:)

/// SwiftData does not guarantee the order of a to-many relationship, so sections and items
/// carry an explicit `sortIndex`. Always read through `orderedSections` / `orderedItems`.
/// Ties (older data where every index is 0) fall back to the stored array position.

extension Resume {
    var orderedSections: [SectionModel] {
        sections.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.sortIndex != rhs.element.sortIndex {
                    return lhs.element.sortIndex < rhs.element.sortIndex
                }
                return lhs.offset < rhs.offset
            }
            .map { $0.element }
    }

    /// Rewrites every sort index from the current order. Call after building or importing a resume.
    func renumber() {
        for (index, section) in orderedSections.enumerated() {
            section.sortIndex = index
            section.renumberItems()
        }
    }

    func moveSection(_ section: SectionModel, by delta: Int) {
        var list = orderedSections
        guard let index = list.firstIndex(where: { $0.id == section.id }) else { return }
        let target = index + delta
        guard list.indices.contains(target) else { return }
        list.swapAt(index, target)
        for (n, s) in list.enumerated() { s.sortIndex = n }
    }

    /// Drag-and-drop move, as used by `List.onMove`.
    func moveSections(from source: IndexSet, to destination: Int) {
        var list = orderedSections
        list.move(fromOffsets: source, toOffset: destination)
        for (n, s) in list.enumerated() { s.sortIndex = n }
    }

    func appendSection(_ section: SectionModel) {
        sections.append(section)
        var list = orderedSections.filter { $0.id != section.id }
        list.append(section)
        for (n, s) in list.enumerated() { s.sortIndex = n }
    }

    func touch() { updatedAt = Date() }
}

extension SectionModel {
    var orderedItems: [ItemModel] {
        items.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.sortIndex != rhs.element.sortIndex {
                    return lhs.element.sortIndex < rhs.element.sortIndex
                }
                return lhs.offset < rhs.offset
            }
            .map { $0.element }
    }

    func renumberItems() {
        for (index, item) in orderedItems.enumerated() { item.sortIndex = index }
    }

    func moveItems(from source: IndexSet, to destination: Int) {
        var list = orderedItems
        list.move(fromOffsets: source, toOffset: destination)
        for (n, it) in list.enumerated() { it.sortIndex = n }
    }

    func moveItem(_ item: ItemModel, by delta: Int) {
        var list = orderedItems
        guard let index = list.firstIndex(where: { $0.id == item.id }) else { return }
        let target = index + delta
        guard list.indices.contains(target) else { return }
        list.swapAt(index, target)
        for (n, it) in list.enumerated() { it.sortIndex = n }
    }

    /// Places `new` right after `anchor` (or at the end). `new` must already be in `items`.
    func insertItem(_ new: ItemModel, after anchor: ItemModel?) {
        var list = orderedItems.filter { $0.id != new.id }
        let position = anchor.flatMap { a in list.firstIndex(where: { $0.id == a.id }) }.map { $0 + 1 } ?? list.count
        list.insert(new, at: position)
        for (n, it) in list.enumerated() { it.sortIndex = n }
    }
}
