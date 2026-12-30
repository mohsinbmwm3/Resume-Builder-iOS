import SwiftUI
import SwiftData

/// A quick place to log a win. Speak or type it, add tags, and it's saved to your career profile.
struct CareerJournalView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Achievement.createdAt, order: .reverse) private var all: [Achievement]
    @Query private var items: [CareerItem]

    @State private var text = ""
    @State private var tags = ""
    @State private var itemID: UUID?
    @State private var saved = false

    private var entries: [Achievement] { all.filter { $0.source == .journal } }
    private var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var places: [CareerItem] {
        items.filter { $0.kind == .job || $0.kind == .project }
            .sorted { ($0.startDate ?? .distantPast) > ($1.startDate ?? .distantPast) }
    }

    var body: some View {
        List {
            Section {
                TextField("What did you get done?", text: $text, axis: .vertical)
                    .lineLimit(2...8)
                TextField("Tags, comma separated", text: $tags)
                    .textInputAutocapitalization(.never)
                Picker("Belongs to", selection: $itemID) {
                    Text("General").tag(UUID?.none)
                    ForEach(places) { Text($0.displayTitle).tag(UUID?.some($0.id)) }
                }
                HStack {
                    VoiceButton(target: .bullets, style: .labeled("Speak"), context: { journalContext }) { lines in
                        let spoken = lines.joined(separator: "\n")
                        text = text.isEmpty ? spoken : text + "\n" + spoken
                    }
                    Spacer()
                    AIWriteMenu(kind: .bullet, text: $text, context: { journalContext })
                    Button("Save", action: save)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSave)
                }
            } header: {
                Text("Log a win")
            } footer: {
                Text("Short and specific works best: what you did and the result, with numbers if you have them. We tidy what you say but never add facts.")
            }

            Section("Recent entries") {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.text)
                        Text(caption(entry)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    let list = entries
                    offsets.forEach { context.delete(list[$0]) }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Career journal")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if saved {
                Text("Saved to your profile")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
    }

    private var journalContext: String {
        guard let itemID, let item = items.first(where: { $0.id == itemID }) else { return "" }
        return "Role: \(item.title) at \(item.organization)"
    }

    private func caption(_ entry: Achievement) -> String {
        let date = entry.createdAt.formatted(date: .abbreviated, time: .omitted)
        let place = items.first { $0.id == entry.itemID }?.displayTitle ?? "General"
        let tagText = entry.tags.isEmpty ? "" : "  •  " + entry.tags.joined(separator: ", ")
        return "\(date)  •  \(place)\(tagText)"
    }

    private func save() {
        let list = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let tagList = tags.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for line in list {
            context.insert(Achievement(text: line, tags: tagList, itemID: itemID, source: .journal))
        }
        try? context.save()
        text = ""; tags = ""
        withAnimation { saved = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { saved = false } }
    }
}
