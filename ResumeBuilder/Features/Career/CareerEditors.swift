import SwiftUI
import SwiftData

// MARK: - Profile details

struct ProfileEditorView: View {
    @Bindable var profile: CareerProfile
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Section("About you") {
                TextField("Full name", text: $profile.person.fullName)
                TextField("Headline, for example Senior Nurse", text: $profile.person.headline)
                TextField("Email", text: $profile.person.email)
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Phone", text: $profile.person.phone).keyboardType(.phonePad)
                TextField("Location", text: $profile.person.location)
            }
            Section {
                TextEditor(text: $profile.summary).frame(minHeight: 140)
            } header: {
                Text("Summary")
            } footer: {
                Text("Two to four sentences. Tailored resumes use this as written.")
            }
        }
        .navigationTitle("Your details")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            profile.updatedAt = Date()
            try? context.save()
        }
    }
}

// MARK: - A job, school, certification or project

struct CareerItemEditor: View {
    @Bindable var item: CareerItem
    @Environment(\.modelContext) private var context
    @Query private var allAchievements: [Achievement]

    private var mine: [Achievement] {
        allAchievements.filter { $0.itemID == item.id }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        Form {
            Section(item.kind.singular.capitalized) {
                TextField(item.kind.organizationLabel, text: $item.organization)
                TextField(item.kind.titleLabel, text: $item.title)
                if item.kind == .job || item.kind == .education {
                    TextField("Location", text: $item.location)
                }
            }

            Section("Dates") {
                DateRangeFields(start: $item.startDate, end: $item.endDate)
            }

            if item.kind.supportsAchievements {
                Section {
                    ForEach(mine) { achievement in
                        AchievementField(achievement: achievement)
                    }
                    .onDelete { offsets in
                        let list = mine
                        offsets.forEach { context.delete(list[$0]) }
                        try? context.save()
                    }
                    Button {
                        context.insert(Achievement(text: "", itemID: item.id))
                    } label: {
                        Label("Add achievement", systemImage: "plus")
                    }
                } header: {
                    Text("Achievements")
                } footer: {
                    Text("One result per line, starting with a verb. Pin the ones you always want to show. Tags help match them to jobs, for example GraphQL or leadership.")
                }
            }
        }
        .navigationTitle(item.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            // Blank achievements add nothing, so drop them.
            for a in mine where a.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { context.delete(a) }
            item.updatedAt = Date()
            try? context.save()
        }
    }
}

/// One achievement: its text, a pin and comma-separated tags.
struct AchievementField: View {
    @Bindable var achievement: Achievement

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                TextField("What did you achieve?", text: $achievement.text, axis: .vertical)
                    .lineLimit(1...8)
                Button {
                    achievement.isPinned.toggle()
                } label: {
                    Image(systemName: achievement.isPinned ? "pin.fill" : "pin")
                        .foregroundStyle(achievement.isPinned ? Color.appAccent : Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(achievement.isPinned ? "Unpin" : "Pin")
            }
            TextField("Tags, comma separated", text: tagsText)
                .font(.footnote).foregroundStyle(.secondary)
                .textInputAutocapitalization(.never)
        }
    }

    private var tagsText: Binding<String> {
        Binding(
            get: { achievement.tags.joined(separator: ", ") },
            set: { text in
                achievement.tags = text.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            })
    }
}

struct DateRangeFields: View {
    @Binding var start: Date?
    @Binding var end: Date?

    var body: some View {
        Toggle("Show dates", isOn: Binding(
            get: { start != nil },
            set: { on in
                if on { start = start ?? Date() } else { start = nil; end = nil }
            }))

        if let s = start {
            DatePicker("Start", selection: Binding(
                get: { s },
                set: { new in
                    start = new
                    if let e = end, e < new { end = new }
                }), displayedComponents: .date)

            Toggle("Present", isOn: Binding(
                get: { end == nil },
                set: { present in end = present ? nil : max(Date(), s) }))

            if let e = end {
                DatePicker("End", selection: Binding(get: { e }, set: { end = $0 }), in: s..., displayedComponents: .date)
            }
        }
    }
}

// MARK: - Skills

struct SkillsEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CareerSkill.name) private var skills: [CareerSkill]
    @State private var newSkills = ""
    @State private var newGroup = "Skills"

    private var groups: [String] {
        var seen: [String] = []
        for s in skills where !seen.contains(s.group) { seen.append(s.group) }
        return seen
    }

    var body: some View {
        List {
            Section {
                TextField("Group, for example Mobile", text: $newGroup)
                TextField("Skills, comma separated", text: $newSkills)
                Button("Add") { add() }
                    .disabled(CareerImporter.splitSkills(newSkills).isEmpty)
            } header: {
                Text("Add skills")
            }

            ForEach(groups, id: \.self) { group in
                Section(group) {
                    ForEach(skills.filter { $0.group == group }) { skill in
                        Text(skill.name)
                    }
                    .onDelete { offsets in
                        let list = skills.filter { $0.group == group }
                        offsets.forEach { context.delete(list[$0]) }
                        try? context.save()
                    }
                }
            }
        }
        .navigationTitle("Skills")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func add() {
        let group = newGroup.trimmingCharacters(in: .whitespacesAndNewlines)
        let known = Set(skills.map { CareerImporter.key($0.name) })
        var seen = known
        for name in CareerImporter.splitSkills(newSkills) where seen.insert(CareerImporter.key(name)).inserted {
            context.insert(CareerSkill(name: name, group: group.isEmpty ? "Skills" : group))
        }
        try? context.save()
        newSkills = ""
    }
}

// MARK: - All achievements

struct AchievementsListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Achievement.createdAt, order: .reverse) private var achievements: [Achievement]
    @Query private var items: [CareerItem]
    @State private var search = ""

    private var filtered: [Achievement] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return achievements }
        return achievements.filter {
            $0.text.localizedCaseInsensitiveContains(term) || $0.tags.contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }

    var body: some View {
        List {
            ForEach(filtered) { a in
                VStack(alignment: .leading, spacing: 4) {
                    AchievementField(achievement: a)
                    Text(label(for: a)).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .onDelete { offsets in
                let list = filtered
                offsets.forEach { context.delete(list[$0]) }
                try? context.save()
            }
        }
        .searchable(text: $search, prompt: "Search achievements and tags")
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    context.insert(Achievement(text: ""))
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add achievement")
            }
        }
        .onDisappear {
            for a in achievements where a.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { context.delete(a) }
            try? context.save()
        }
        .overlay {
            if achievements.isEmpty {
                ContentUnavailableView("No achievements yet", systemImage: "star",
                                       description: Text("Add them to a job, or tap plus to add a general one."))
            }
        }
    }

    private func label(for a: Achievement) -> String {
        let place = items.first { $0.id == a.itemID }?.displayTitle ?? "General"
        let source: String
        switch a.source {
        case .manual: source = "Added by you"
        case .imported: source = "From a resume"
        case .journal: source = "From your journal"
        }
        return "\(place)  •  \(source)"
    }
}
