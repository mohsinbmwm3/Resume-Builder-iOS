import SwiftUI
import SwiftData

/// Cover letters list. Each letter matches a resume's style and color.
struct CoverLettersView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CoverLetter.updatedAt, order: .reverse) private var letters: [CoverLetter]

    @State private var path: [CoverLetter] = []
    @State private var showNew = false
    @State private var deleting: CoverLetter?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(Color.appBackground.ignoresSafeArea())
                .navigationTitle("Cover letters")
                .toolbar {
                    SyncToolbar(placement: .topBarLeading)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showNew = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("New cover letter")
                            .accessibilityIdentifier("add-cover-letter")
                    }
                }
                .navigationDestination(for: CoverLetter.self) { letter in
                    CoverLetterEditorView(letter: letter)
                }
                .sheet(isPresented: $showNew) {
                    NewCoverLetterSheet { letter in
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { path.append(letter) }
                    }
                }
                .confirmationDialog("Delete this cover letter?",
                                    isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                    titleVisibility: .visible, presenting: deleting) { letter in
                    Button("Delete", role: .destructive) {
                        deleting = nil
                        context.delete(letter)
                        try? context.save()
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if letters.isEmpty {
            ContentUnavailableView {
                Label("No cover letters yet", systemImage: "envelope")
            } description: {
                Text("Write a letter for a job. It takes its look from your resume.")
            } actions: {
                Button("New cover letter") { showNew = true }
                    .buttonStyle(.primary)
                    .frame(width: 240)
            }
        } else {
            List {
                ForEach(letters) { letter in
                    NavigationLink(value: letter) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(letter.displayTitle).font(.headline)
                            Text("\(letter.style.title) · edited \(letter.updatedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(Color.appCard)
                    .swipeActions {
                        Button(role: .destructive) { deleting = letter } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .syncRefreshable()
        }
    }
}

// MARK: - Drafting

enum CoverLetterDrafter {
    /// Uses the AI service when it can answer, otherwise a plain template draft.
    @MainActor
    static func draft(resume: Resume, company: String, role: String, hiringManager: String,
                      jobDescription: String, tone: CoverLetterTone) async -> (text: String, usedAI: Bool) {
        let snapshot = ResumeSnapshot(resume: resume)
        let service = AIServices.current
        if service.isAvailable {
            do {
                let text = try await service.generateCoverLetter(resume: snapshot, company: company, role: role,
                                                                 hiringManager: hiringManager,
                                                                 jobDescription: jobDescription, tone: tone)
                if !text.isEmpty { return (text, true) }
            } catch {
                // Fall through to the template draft.
            }
        }
        return (CoverLetterText.fallbackDraft(resume: snapshot, company: company, role: role, tone: tone), false)
    }
}

// MARK: - New letter

struct NewCoverLetterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Resume.updatedAt, order: .reverse) private var resumes: [Resume]
    @Query(sort: \JobApplication.updatedAt, order: .reverse) private var applications: [JobApplication]

    let onCreate: (CoverLetter) -> Void

    @State private var resumeID: UUID?
    @State private var company = ""
    @State private var role = ""
    @State private var manager = ""
    @State private var jobDescription = ""
    @State private var tone: CoverLetterTone = .professional
    @State private var working = false

    private var selectedResume: Resume? { resumes.first { $0.id == resumeID } ?? resumes.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppTheme.spacing) {
                    if resumes.isEmpty {
                        CardSection(title: "Create a resume first", symbol: "doc.text") {
                            Text("A cover letter uses your resume for your details, style and color. Make a resume, then come back.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        resumeCard
                        jobCard
                        toneCard
                        Text(AIServices.current.isAvailable
                             ? "The first draft is written on your device from your resume. Check it before sending."
                             : "AI isn't available here, so you'll start from a template. Fill in the highlighted line with your own experience.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle("New cover letter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button { Task { await create() } } label: {
                    if working { ProgressView().tint(.white) } else { Text("Create letter") }
                }
                .buttonStyle(.primary)
                .disabled(resumes.isEmpty || working)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(.bar)
            }
        }
        .presentationDetents([.large])
    }

    private var resumeCard: some View {
        CardSection(title: "Based on", symbol: "doc.text") {
            Menu {
                ForEach(resumes) { r in Button(r.title) { resumeID = r.id } }
            } label: {
                HStack {
                    Text(selectedResume?.title ?? "Choose a resume")
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .padding(12)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            }
            if let person = selectedResume?.person {
                detailsSummary(person)
            }
            Text("Your details, template style and color come from this resume. Edit the resume to change them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// What the letter will take from the chosen resume, so nothing is a surprise.
    private func detailsSummary(_ person: Person) -> some View {
        let rows: [(String, String)] = [
            ("person", person.fullName), ("text.badge.star", person.headline),
            ("envelope", person.email), ("phone", person.phone), ("mappin.and.ellipse", person.location)
        ].filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }

        return VStack(alignment: .leading, spacing: 6) {
            if rows.isEmpty {
                Label("This resume has no contact details yet.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.orange)
            } else {
                ForEach(rows, id: \.1) { row in
                    Label(row.1, systemImage: row.0).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var jobCard: some View {
        CardSection(title: "The job", symbol: "briefcase") {
            if !applications.isEmpty {
                Menu {
                    ForEach(applications) { app in
                        Button(applicationLabel(app)) { fill(from: app) }
                    }
                } label: {
                    Label("Fill from a tracked application", systemImage: "tray.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.soft)
            }
            LabeledField(title: "Company", text: $company)
            LabeledField(title: "Role", text: $role)
            if role.trimmingCharacters(in: .whitespaces).isEmpty,
               let headline = selectedResume?.person.headline.trimmingCharacters(in: .whitespacesAndNewlines),
               !headline.isEmpty {
                Button { role = headline } label: {
                    Label("Use \"\(headline)\" from your resume", systemImage: "arrow.turn.down.left")
                        .font(.footnote)
                        .lineLimit(1)
                }
                .buttonStyle(.borderless)
                .tint(Color.appAccent)
            }
            LabeledField(title: "Hiring manager (optional)", text: $manager)
            Text("Job description (optional)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            TextEditor(text: $jobDescription)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 100, maxHeight: 180)
                .padding(8)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
        }
    }

    private func applicationLabel(_ app: JobApplication) -> String {
        let role = app.role.trimmingCharacters(in: .whitespaces)
        return role.isEmpty ? app.displayCompany : "\(app.displayCompany), \(role)"
    }

    /// Copies the job from the tracker, and the resume that was sent for it when it still exists.
    private func fill(from app: JobApplication) {
        company = app.company
        role = app.role
        if !app.jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            jobDescription = app.jobDescription
        }
        if let id = app.resumeID, resumes.contains(where: { $0.id == id }) { resumeID = id }
    }

    private var toneCard: some View {
        CardSection(title: "Tone", symbol: "text.bubble") {
            Picker("Tone", selection: $tone) {
                ForEach(CoverLetterTone.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func create() async {
        guard let resume = selectedResume else { return }
        working = true
        let draft = await CoverLetterDrafter.draft(resume: resume, company: company, role: role,
                                                   hiringManager: manager, jobDescription: jobDescription, tone: tone)
        let letter = CoverLetter(companyName: company, role: role, hiringManager: manager,
                                 jobDescription: jobDescription, body: draft.text, tone: tone)
        letter.apply(resume: resume)
        context.insert(letter)
        try? context.save()
        working = false
        onCreate(letter)
        dismiss()
    }
}

// MARK: - Editor

struct CoverLetterEditorView: View {
    @Environment(\.modelContext) private var context
    @Query private var resumes: [Resume]
    @Bindable var letter: CoverLetter

    private enum Mode: String, CaseIterable { case edit = "Edit", preview = "Preview" }
    @State private var mode: Mode = .edit
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var regenerating = false

    private var resume: Resume? { resumes.first { $0.id == letter.resumeID } }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(16)

            switch mode {
            case .edit: editor
            case .preview: PDFPreviewView(data: CoverLetterPDF.makeData(letter))
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle(letter.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: export) { Label("Export PDF", systemImage: "square.and.arrow.up") }
            }
        }
        .sheet(isPresented: $showShare) { if let shareURL { ShareSheet(items: [shareURL]) } }
        .onDisappear {
            letter.touch()
            try? context.save()
        }
    }

    private var editor: some View {
        ScrollView {
            VStack(spacing: AppTheme.spacing) {
                CardSection(title: "The job", symbol: "briefcase") {
                    LabeledField(title: "Company", text: $letter.companyName)
                    LabeledField(title: "Role", text: $letter.role)
                    LabeledField(title: "Hiring manager", text: $letter.hiringManager)
                }

                CardSection(title: "Letter", symbol: "envelope") {
                    HStack {
                        Text("Greeting and sign-off are added for you.").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        VoiceButton(target: .summary, context: { resume.map { AIContext.text(for: $0) } ?? "" }) { lines in
                            let spoken = lines.joined(separator: " ")
                            let existing = letter.body.trimmingCharacters(in: .whitespacesAndNewlines)
                            letter.body = existing.isEmpty ? spoken : existing + "\n\n" + spoken
                        }
                        AIWriteMenu(kind: .summary, text: $letter.body,
                                    context: { resume.map { AIContext.text(for: $0) } ?? "" })
                    }
                    TextEditor(text: $letter.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 260)
                        .padding(8)
                        .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))

                    Button { Task { await regenerate() } } label: {
                        if regenerating { ProgressView() } else { Label("Write a new draft", systemImage: "arrow.triangle.2.circlepath") }
                    }
                    .buttonStyle(.soft)
                    .disabled(regenerating || resume == nil)
                }

                CardSection(title: "Look", symbol: "paintpalette") {
                    Picker("Style", selection: Binding(get: { letter.style }, set: { letter.style = $0 })) {
                        ForEach(CoverLetterStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if letter.style != .classic {
                        ColorPicker("Accent color", selection: Binding(
                            get: { Color(uiColor: UIColor(hex: letter.accentHex)) },
                            set: { letter.accentHex = UIColor($0).hexString }
                        ), supportsOpacity: false)
                    }

                    Picker("Tone for new drafts", selection: Binding(get: { letter.tone }, set: { letter.tone = $0 })) {
                        ForEach(CoverLetterTone.allCases) { Text($0.title).tag($0) }
                    }

                    Picker("Paper", selection: $letter.pageFormatRaw) {
                        ForEach(PDFPageFormat.allCases) { Text($0.displayName).tag($0.rawValue) }
                    }
                }
                .tint(Color.appAccent)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func regenerate() async {
        guard let resume else { return }
        regenerating = true
        let draft = await CoverLetterDrafter.draft(resume: resume, company: letter.companyName, role: letter.role,
                                                   hiringManager: letter.hiringManager,
                                                   jobDescription: letter.jobDescription, tone: letter.tone)
        letter.body = draft.text
        regenerating = false
    }

    private func export() {
        let data = CoverLetterPDF.makeData(letter)
        let url = ExportFiles.url(name: "Cover letter - " + letter.displayTitle, ext: "pdf", fallback: "Cover letter")
        do {
            try data.write(to: url)
            shareURL = url
            showShare = true
            ReviewPrompter.recordHappyMoment()
        } catch {
            // Writing to the temp folder failing is rare; the preview tab still works.
        }
    }
}
