import SwiftUI
import SwiftData

/// The career tab: your master profile. Resumes are generated from it.
struct CareerView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [CareerProfile]
    @Query private var items: [CareerItem]
    @Query private var achievements: [Achievement]
    @Query private var skills: [CareerSkill]
    @Query(sort: \Resume.updatedAt, order: .reverse) private var resumes: [Resume]

    @State private var path: [CareerItem] = []
    @State private var showTailor = false
    @State private var importMessage: String?
    @State private var confirmClear = false

    private var profile: CareerProfile? { profiles.first }
    private var isEmpty: Bool { items.isEmpty && achievements.isEmpty && skills.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let profile {
                    if isEmpty { introSection }
                    profileSection(profile)
                    tailorSection
                    ForEach(CareerItemKind.allCases) { kind in itemSection(kind) }
                    collectionsSection
                }
            }
            .syncRefreshable()
            .navigationTitle("Career")
            .navigationDestination(for: CareerItem.self) { CareerItemEditor(item: $0) }
            .toolbar {
                SyncToolbar(placement: .topBarLeading)
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        importMenu
                        Divider()
                        Button(role: .destructive) { confirmClear = true } label: {
                            Label("Clear career profile…", systemImage: "trash")
                        }
                        .disabled(isEmpty)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Career options")
                }
            }
            .sheet(isPresented: $showTailor) { TailorSheet() }
            .alert("Career profile", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(importMessage ?? "") }
            .confirmationDialog("Clear your career profile?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear everything", role: .destructive, action: clearAll)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes your saved jobs, education, skills and achievements from the profile. Your resumes, cover letters and applications aren't touched. You can import a resume to rebuild it.")
            }
            .onAppear { _ = CareerStore.profile(in: context) }
        }
    }

    // MARK: Sections

    private var introSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label("One profile, every resume", systemImage: "person.text.rectangle")
                    .font(.headline)
                Text("Keep your whole work history here once. Then make a resume for any job by choosing the achievements that fit it. Nothing is ever invented: a tailored resume only uses what you saved.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !resumes.isEmpty {
                    Menu { importMenu } label: { Label("Import from a resume", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                        .buttonStyle(.soft)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func profileSection(_ profile: CareerProfile) -> some View {
        let steps = completeness(profile)
        let done = steps.filter(\.done).count
        return Section("Your profile") {
            NavigationLink {
                ProfileEditorView(profile: profile)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.person.fullName.isEmpty ? "Add your details" : profile.person.fullName).font(.headline)
                    Text(profile.person.headline.isEmpty ? "Name, headline, contact and summary" : profile.person.headline)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Profile strength").font(.subheadline)
                    Spacer()
                    Text("\(done) of \(steps.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(done), total: Double(steps.count)).tint(Color.appAccent)
                if let next = steps.first(where: { !$0.done }) {
                    Text("Next: \(next.title)").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Your profile is ready to tailor.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var tailorSection: some View {
        Section {
            Button { showTailor = true } label: {
                Label("Tailor a resume to a job", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(isEmpty)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)
        } footer: {
            if isEmpty { Text("Import a resume or add a job first.") }
        }
    }

    private func itemSection(_ kind: CareerItemKind) -> some View {
        let list = sorted(kind)
        return Section(kind.sectionTitle) {
            ForEach(list) { item in
                NavigationLink(value: item) { itemRow(item) }
            }
            .onDelete { offsets in delete(offsets.map { list[$0] }) }
            Button { add(kind) } label: { Label("Add \(kind.singular)", systemImage: "plus") }
        }
    }

    private func itemRow(_ item: CareerItem) -> some View {
        let count = achievements.filter { $0.itemID == item.id }.count
        return VStack(alignment: .leading, spacing: 2) {
            Text(item.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(dateText(item) + (count > 0 ? "  •  \(count) \(count == 1 ? "achievement" : "achievements")" : ""))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var collectionsSection: some View {
        Section("Skills and achievements") {
            NavigationLink { SkillsEditorView() } label: {
                HStack { Label("Skills", systemImage: "square.grid.2x2"); Spacer(); Text("\(skills.count)").foregroundStyle(.secondary) }
            }
            NavigationLink { CareerJournalView() } label: {
                Label("Career journal", systemImage: "mic")
            }
            NavigationLink { AchievementsListView() } label: {
                HStack { Label("All achievements", systemImage: "star"); Spacer(); Text("\(achievements.count)").foregroundStyle(.secondary) }
            }
        }
    }

    @ViewBuilder
    private var importMenu: some View {
        if resumes.isEmpty {
            Text("Create a resume first")
        } else {
            Menu {
                ForEach(resumes) { resume in
                    Button(resume.title) {
                        importMessage = CareerImporter.importResume(resume, into: context).message
                    }
                }
            } label: {
                Label("Import from a resume", systemImage: "square.and.arrow.down")
            }
        }
    }

    // MARK: Logic

    private struct Step { let title: String; let done: Bool }

    private func completeness(_ profile: CareerProfile) -> [Step] {
        let p = profile.person
        func has(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return [
            Step(title: "add your name and headline", done: has(p.fullName) && has(p.headline)),
            Step(title: "add an email or phone number", done: has(p.email) || has(p.phone)),
            Step(title: "write a short summary", done: has(profile.summary)),
            Step(title: "add a job", done: items.contains { $0.kind == .job }),
            Step(title: "add your education", done: items.contains { $0.kind == .education }),
            Step(title: "add at least 5 achievements", done: achievements.count >= 5),
            Step(title: "add at least 5 skills", done: skills.count >= 5)
        ]
    }

    private func sorted(_ kind: CareerItemKind) -> [CareerItem] {
        items.filter { $0.kind == kind }.sorted { a, b in
            switch (a.startDate, b.startDate) {
            case let (x?, y?): return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.createdAt > b.createdAt
            }
        }
    }

    private func dateText(_ item: CareerItem) -> String {
        guard let start = item.startDate else { return "No dates" }
        let f = DateFormatter()
        f.dateFormat = "MMM yyyy"
        let end = item.endDate.map { f.string(from: $0) } ?? "Present"
        return "\(f.string(from: start)) to \(end)"
    }

    private func add(_ kind: CareerItemKind) {
        let item = CareerItem(kind: kind)
        context.insert(item)
        try? context.save()
        path.append(item)
    }

    private func delete(_ doomed: [CareerItem]) {
        for item in doomed {
            for a in achievements where a.itemID == item.id { context.delete(a) }
            context.delete(item)
        }
        try? context.save()
    }

    private func clearAll() {
        items.forEach(context.delete)
        achievements.forEach(context.delete)
        skills.forEach(context.delete)
        if let profile {
            profile.person = Person()
            profile.summary = ""
        }
        try? context.save()
    }
}
