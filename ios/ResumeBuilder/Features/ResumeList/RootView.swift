import SwiftUI
import SwiftData

/// The resume library: a grid of live thumbnails.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Resume.updatedAt, order: .reverse) private var resumes: [Resume]

    @State private var path: [Resume] = []
    @State private var search = ""
    @State private var showNewSheet = false
    @State private var renaming: Resume?
    @State private var renameText = ""
    @State private var deleting: Resume?
    @State private var showImporter = false
    @State private var showAISettings = false
    @State private var showStorage = false
    @State private var showAccount = false
    @State private var support: SupportSheet?
    @State private var showTour = false
    @State private var backupURL: URL?
    @State private var backupMessage: String?

    private var filtered: [Resume] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return resumes }
        return resumes.filter {
            $0.title.localizedCaseInsensitiveContains(term) || $0.person.fullName.localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(Color.appBackground.ignoresSafeArea())
                .navigationTitle("Resumes")
                .searchable(text: $search, prompt: "Search resumes")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            AppearancePicker()
                        } label: {
                            Image(systemName: "circle.lefthalf.filled")
                        }
                        .accessibilityLabel("Appearance")
                    }
                    SyncToolbar(placement: .topBarLeading)
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button { exportBackup(resumes, name: "Resume Builder backup") } label: {
                                Label("Back up all resumes", systemImage: "square.and.arrow.up")
                            }
                            .disabled(resumes.isEmpty)
                            Button { showImporter = true } label: {
                                Label("Restore from backup", systemImage: "square.and.arrow.down")
                            }
                            Divider()
                            Button { showAccount = true } label: {
                                Label("Account", systemImage: "person.crop.circle")
                            }
                            Button { showAISettings = true } label: {
                                Label("AI settings", systemImage: "sparkles")
                            }
                            Button { showStorage = true } label: {
                                Label("Storage", systemImage: "internaldrive")
                            }
                            Divider()
                            Button { showTour = true } label: {
                                Label("Welcome tour", systemImage: "hand.wave")
                            }
                            Button { support = .feedback } label: {
                                Label("Send feedback", systemImage: "bubble.left.and.text.bubble.right")
                            }
                            Button { support = .rate } label: {
                                Label("Rate Resume Builder", systemImage: "star")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Backup")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showNewSheet = true } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New resume")
                        .accessibilityIdentifier("add-resume-menu")
                    }
                }
                .navigationDestination(for: Resume.self) { resume in
                    ModeSwitcherView(resume: resume)
                }
                .modifier(BackupPresentations(showImporter: $showImporter, shareURL: $backupURL,
                                              message: $backupMessage, onImport: importBackup))
                .sheet(isPresented: $showAISettings) { AISettingsView() }
                .sheet(isPresented: $showStorage) { StorageView() }
                .sheet(isPresented: $showAccount) { AccountSheet() }
                .modifier(SupportPresentations(support: $support, showTour: $showTour))
                .sheet(isPresented: $showNewSheet) {
                    NewResumeSheet(onCreate: { starter, template in
                        create(starter: starter, template: template)
                    }, onImport: { resume in
                        insert(resume)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            path.append(resume)
                        }
                    })
                }
                .alert("Rename resume", isPresented: Binding(
                    get: { renaming != nil },
                    set: { if !$0 { renaming = nil } }
                )) {
                    TextField("Title", text: $renameText)
                    Button("Save") { commitRename() }
                    Button("Cancel", role: .cancel) { renaming = nil }
                }
                .confirmationDialog(
                    "Delete this resume?",
                    isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                    titleVisibility: .visible,
                    presenting: deleting
                ) { resume in
                    Button("Delete", role: .destructive) { delete(resume) }
                } message: { resume in
                    Text(resume.isDeleted || resume.modelContext == nil
                         ? "This resume will be permanently removed."
                         : "\"\(resume.title)\" will be permanently removed.")
                }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if resumes.isEmpty {
            ContentUnavailableView {
                Label("No resumes yet", systemImage: "doc.text")
            } description: {
                Text("Create your first resume, or start from a sample to see how it looks.")
            } actions: {
                Button("New resume") { showNewSheet = true }
                    .buttonStyle(.primary)
                    .frame(width: 240)
            }
            .accessibilityIdentifier("resume-empty-state")
        } else if filtered.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 240), spacing: 16)], spacing: 22) {
                    ForEach(filtered) { resume in
                        NavigationLink(value: resume) {
                            ResumeCard(resume: resume)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { beginRename(resume) } label: { Label("Rename", systemImage: "pencil") }
                            Button { duplicate(resume) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                            Button { exportBackup([resume], name: resume.title) } label: { Label("Export as JSON", systemImage: "curlybraces") }
                            Divider()
                            Button(role: .destructive) { deleting = resume } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
                .padding(16)
            }
            .syncRefreshable()
            .accessibilityIdentifier("resume-list")
        }
    }

    // MARK: - Actions

    private func create(starter: ResumeStarter?, template: ResumeTemplate) {
        let resume = starter?.build() ?? SampleResume.blank()
        resume.theme.template = template
        insert(resume)
        // Let the sheet finish dismissing before pushing the editor.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            path.append(resume)
        }
    }

    /// Inserts a resume and everything it owns. Nested models go in first.
    private func insert(_ resume: Resume) {
        context.insert(resume.theme)
        for section in resume.sections {
            section.items.forEach { context.insert($0) }
            context.insert(section)
        }
        context.insert(resume)
        try? context.save()
    }

    private func duplicate(_ source: Resume) {
        let copy = Resume(
            title: source.title + " copy",
            person: source.person,
            sections: source.orderedSections.map { $0.duplicated() },
            theme: source.theme.duplicated(),
            layoutMode: source.layoutMode,
            blocks: source.blocks
        )
        copy.photoData = source.photoData
        copy.renumber()
        insert(copy)
    }

    private func exportBackup(_ list: [Resume], name: String) {
        do {
            backupURL = try BackupFiles.write(list, name: name)
        } catch {
            backupMessage = "I couldn't create the backup file."
        }
    }

    private func importBackup(_ url: URL) {
        do {
            let imported = try BackupFiles.read(url)
            for resume in imported { insert(resume) }
            backupMessage = imported.count == 1 ? "Restored 1 resume." : "Restored \(imported.count) resumes."
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func beginRename(_ resume: Resume) {
        renameText = resume.title
        renaming = resume
    }

    private func commitRename() {
        let title = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let resume = renaming, !title.isEmpty {
            resume.title = title
            resume.touch()
            try? context.save()
        }
        renaming = nil
    }

    private func delete(_ resume: Resume) {
        deleting = nil
        renaming = nil
        let theme = resume.theme
        for section in resume.sections {
            Array(section.items).forEach { context.delete($0) }
            context.delete(section)
        }
        context.delete(resume)
        context.delete(theme)
        try? context.save()
    }
}

// MARK: - Card

private struct ResumeCard: View {
    let resume: Resume

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        // A deleted model can still be rendered for one frame; reading its
        // properties then is a fatal SwiftData error.
        if resume.isDeleted || resume.modelContext == nil {
            Color.clear.frame(height: 1)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if resume.layoutMode == .freeform {
                    FreeformThumbnail(resume: resume)
                } else {
                    PageThumbnail(document: ResumeDocument(resume: resume), style: ResumeStyle(theme: resume.theme))
                }
            }
            .shadow(color: .black.opacity(0.14), radius: 6, y: 3)

            VStack(alignment: .leading, spacing: 2) {
                Text(resume.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Edited \(Self.relative.localizedString(for: min(resume.updatedAt, Date().addingTimeInterval(-1)), relativeTo: Date()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
