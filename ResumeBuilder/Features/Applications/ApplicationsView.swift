import SwiftUI
import SwiftData

/// The job application tracker: a list grouped by status, and a detail screen per job.
struct ApplicationsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \JobApplication.updatedAt, order: .reverse) private var applications: [JobApplication]

    @State private var path: [JobApplication] = []
    @State private var filter: ApplicationStatus?
    @State private var deleting: JobApplication?

    private var visible: [JobApplication] {
        guard let filter else { return applications }
        return applications.filter { $0.status == filter }
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(Color.appBackground.ignoresSafeArea())
                .navigationTitle("Applications")
                .toolbar {
                    SyncToolbar(placement: .topBarLeading)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: add) { Image(systemName: "plus") }
                            .accessibilityLabel("Add application")
                            .accessibilityIdentifier("add-application")
                    }
                }
                .navigationDestination(for: JobApplication.self) { app in
                    ApplicationDetailView(application: app)
                }
                .confirmationDialog("Delete this application?",
                                    isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                    titleVisibility: .visible, presenting: deleting) { app in
                    Button("Delete", role: .destructive) { delete(app) }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if applications.isEmpty {
            ContentUnavailableView {
                Label("No applications yet", systemImage: "briefcase")
            } description: {
                Text("Track the jobs you're going after: status, interviews, and which resume you sent.")
            } actions: {
                Button("Add application", action: add)
                    .buttonStyle(.primary)
                    .frame(width: 240)
            }
        } else {
            VStack(spacing: 0) {
                filterBar
                if visible.isEmpty {
                    ContentUnavailableView("Nothing here", systemImage: "tray",
                                           description: Text("No applications with this status."))
                } else {
                    List {
                        ForEach(visible) { app in
                            NavigationLink(value: app) { row(app) }
                                .listRowBackground(Color.appCard)
                                .swipeActions {
                                    Button(role: .destructive) { deleting = app } label: { Label("Delete", systemImage: "trash") }
                                }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .syncRefreshable()
                }
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", count: applications.count, selected: filter == nil) { filter = nil }
                ForEach(ApplicationStatus.allCases) { status in
                    let count = applications.filter { $0.status == status }.count
                    if count > 0 || filter == status {
                        chip(status.title, count: count, selected: filter == status) { filter = status }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func chip(_ title: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(title) \(count)")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Color.appAccent : Color.appCard, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ app: JobApplication) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(app.displayCompany).font(.headline)
                Spacer()
                StatusPill(status: app.status)
            }
            if !app.role.isEmpty {
                Text(app.role).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                if let next = app.nextInterview, let date = next.date {
                    Label("\(next.name) \(date.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
                } else if let applied = app.appliedDate {
                    Label("Applied \(applied.formatted(date: .abbreviated, time: .omitted))", systemImage: "paperplane")
                }
                if !app.resumeTitle.isEmpty {
                    Label(app.resumeTitle, systemImage: "doc.text").lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func add() {
        let app = JobApplication()
        context.insert(app)
        try? context.save()
        filter = nil
        path.append(app)
    }

    private func delete(_ app: JobApplication) {
        deleting = nil
        context.delete(app)
        try? context.save()
    }
}

struct StatusPill: View {
    let status: ApplicationStatus

    var body: some View {
        Label(status.title, systemImage: status.symbol)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(status.color)
            .background(status.color.opacity(0.15), in: Capsule())
    }
}

// MARK: - Detail

struct ApplicationDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Resume.updatedAt, order: .reverse) private var resumes: [Resume]
    @Bindable var application: JobApplication

    @State private var showATS = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.spacing) {
                detailsCard
                statusCard
                resumeCard
                roundsCard
                descriptionCard
                notesCard
                Button("Delete application", role: .destructive) { confirmDelete = true }
                    .buttonStyle(.soft)
                    .tint(.red)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle(application.displayCompany)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            application.touch()
            try? context.save()
        }
        .sheet(isPresented: $showATS) {
            if let resume = selectedResume {
                ATSCheckView(document: ResumeDocument(resume: resume), initialJobDescription: application.jobDescription)
            }
        }
        .confirmationDialog("Delete this application?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(application)
                try? context.save()
                dismiss()
            }
        }
    }

    private var selectedResume: Resume? {
        resumes.first { $0.id == application.resumeID } ?? resumes.first
    }

    // MARK: Cards

    private var detailsCard: some View {
        CardSection(title: "Job", symbol: "briefcase") {
            LabeledField(title: "Company", text: $application.company)
            LabeledField(title: "Role", text: $application.role)
            LabeledField(title: "Location", text: $application.location)
            LabeledField(title: "Salary or range", text: $application.salary)
            LabeledField(title: "Job link", text: $application.jobURL, error: ContactValidation.urlError(application.jobURL))
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if let url = ContactValidation.normalizedURL(application.jobURL) {
                Link(destination: url) { Label("Open posting", systemImage: "arrow.up.right.square") }
                    .font(.subheadline)
            }
        }
    }

    private var statusCard: some View {
        CardSection(title: "Status", symbol: "flag") {
            Picker("Status", selection: Binding(get: { application.status }, set: { application.status = $0 })) {
                ForEach(ApplicationStatus.allCases) { s in
                    Label(s.title, systemImage: s.symbol).tag(s)
                }
            }
            .pickerStyle(.menu)

            Toggle("Applied date", isOn: Binding(
                get: { application.appliedDate != nil },
                set: { application.appliedDate = $0 ? (application.appliedDate ?? Date()) : nil }
            ))
            if let date = application.appliedDate {
                DatePicker("Date", selection: Binding(get: { date }, set: { application.appliedDate = $0 }),
                           displayedComponents: .date)
            }
        }
        .tint(Color.appAccent)
    }

    private var resumeCard: some View {
        CardSection(title: "Resume sent", symbol: "doc.text") {
            Menu {
                Button("None") { application.resumeID = nil; application.resumeTitle = "" }
                ForEach(resumes) { resume in
                    Button(resume.title) { application.resumeID = resume.id; application.resumeTitle = resume.title }
                }
            } label: {
                HStack {
                    Text(application.resumeTitle.isEmpty ? "Choose a resume" : application.resumeTitle)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .padding(12)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            }
            if let resume = resumes.first(where: { $0.id == application.resumeID }), resume.title != application.resumeTitle {
                Text("This resume was renamed to \"\(resume.title)\".").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var roundsCard: some View {
        CardSection(title: "Interviews", symbol: "person.2") {
            ForEach($application.rounds) { $round in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Round name", text: $round.name).font(.subheadline.weight(.semibold))
                        Button(role: .destructive) {
                            let id = round.id
                            application.rounds.removeAll { $0.id == id }
                        } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete interview")
                    }
                    Toggle("Scheduled", isOn: Binding(
                        get: { round.date != nil },
                        set: { round.date = $0 ? (round.date ?? Date()) : nil }
                    ))
                    if let date = round.date {
                        DatePicker("When", selection: Binding(get: { date }, set: { round.date = $0 }))
                    }
                    TextField("Notes", text: $round.notes, axis: .vertical).lineLimit(1...5)
                        .padding(10)
                        .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
                }
                .font(.subheadline)
                .padding(12)
                .background(Color.appNested, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Button {
                application.rounds.append(InterviewRound(name: "Round \(application.rounds.count + 1)"))
                if application.status == .applied || application.status == .wishlist { application.status = .interviewing }
            } label: { Label("Add interview", systemImage: "plus.circle") }
            .font(.subheadline)
        }
        .tint(Color.appAccent)
    }

    private var descriptionCard: some View {
        CardSection(title: "Job description", symbol: "doc.text.magnifyingglass") {
            TextEditor(text: $application.jobDescription)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120, maxHeight: 220)
                .padding(8)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            Button { showATS = true } label: {
                Label("Check my resume against this job", systemImage: "checkmark.seal").frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
            .disabled(resumes.isEmpty || application.jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).count < 40)
            if resumes.isEmpty {
                Text("Create a resume first to run the check.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var notesCard: some View {
        CardSection(title: "Notes", symbol: "note.text") {
            TextEditor(text: $application.notes)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 100)
                .padding(8)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
        }
    }
}
