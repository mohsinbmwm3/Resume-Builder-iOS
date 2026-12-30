import SwiftUI
import SwiftData

/// Drag handles for sections and for the entries inside each section.
/// A List is used here because it gives proper drag-and-drop reordering.
struct ReorderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let resume: Resume

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(resume.orderedSections) { section in
                        Label(section.title.isEmpty ? section.kind.defaultTitle : section.title,
                              systemImage: section.kind.symbolName)
                            .opacity(section.isVisible ? 1 : 0.5)
                    }
                    .onMove { source, destination in
                        resume.moveSections(from: source, to: destination)
                        save()
                    }
                } header: {
                    Text("Sections")
                } footer: {
                    Text("Touch and hold the handle on the right, then drag.")
                }

                ForEach(resume.orderedSections.filter { $0.kind != .summary && $0.items.count > 1 }) { section in
                    Section(section.title.isEmpty ? section.kind.defaultTitle : section.title) {
                        ForEach(section.orderedItems) { item in
                            Text(label(for: item, in: section))
                                .lineLimit(1)
                        }
                        .onMove { source, destination in
                            section.moveItems(from: source, to: destination)
                            save()
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func label(for item: ItemModel, in section: SectionModel) -> String {
        let t = item.headline.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "New \(section.kind.itemNoun)" : t
    }

    private func save() {
        resume.touch()
        try? context.save()
    }
}
