import SwiftUI
import SwiftData

/// Make a resume for one job from the career profile.
struct TailorSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query private var profiles: [CareerProfile]
    @Query private var items: [CareerItem]
    @Query private var achievements: [Achievement]
    @Query private var skills: [CareerSkill]
    @Query(sort: \JobApplication.company) private var applications: [JobApplication]

    @State private var targetTitle = ""
    @State private var jobDescription = ""
    @State private var bulletsPerRole = 4
    @State private var created: Resume?

    private var snapshot: CareerSnapshot {
        CareerSnapshot(
            person: profiles.first?.person ?? Person(),
            summary: profiles.first?.summary ?? "",
            items: items.map(CareerItemSnapshot.init),
            achievements: achievements.map(AchievementSnapshot.init),
            skills: skills.map(SkillSnapshot.init))
    }

    private var plan: TailorPlan {
        CareerTailor.plan(from: snapshot, options: TailorOptions(
            targetTitle: targetTitle, jobDescription: jobDescription, bulletsPerRole: bulletsPerRole))
    }

    private var hasJob: Bool {
        !jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            let plan = self.plan
            Form {
                Section("Target job") {
                    TextField("Job title, for example Product designer", text: $targetTitle)
                    if !applications.isEmpty {
                        Menu {
                            ForEach(applications) { app in
                                Button("\(app.role.isEmpty ? "Role" : app.role), \(app.company)") {
                                    if targetTitle.isEmpty { targetTitle = app.role }
                                    if !app.jobDescription.isEmpty { jobDescription = app.jobDescription }
                                }
                            }
                        } label: {
                            Label("Fill from a tracked application", systemImage: "briefcase")
                        }
                    }
                }

                Section {
                    TextEditor(text: $jobDescription).frame(minHeight: 160)
                } header: {
                    Text("Job description")
                } footer: {
                    Text("Paste the posting. We pick the achievements and skills in your profile that match its key terms.")
                }

                Section("Length") {
                    Stepper("Up to \(bulletsPerRole) bullets per role", value: $bulletsPerRole, in: 1...8)
                }

                Section {
                    if hasJob {
                        row("Match", "\(plan.coverage)%")
                        row("Whole profile would match", "\(plan.profileCoverage)%")
                    }
                    row("Achievements used", "\(plan.includedAchievements) of \(plan.totalAchievements)")
                    if hasJob, !plan.matched.isEmpty {
                        terms("In your resume", plan.matched)
                    }
                    if hasJob, !plan.missing.isEmpty {
                        terms("Not in your profile", plan.missing)
                    }
                } header: {
                    Text("Preview")
                } footer: {
                    Text("Match is how many of the job's key terms appear in your resume. It isn't an ATS score or a hiring chance. We only use what's in your profile, so add real experience for any missing terms that apply to you.")
                }

                Section {
                    Button {
                        create(plan)
                    } label: {
                        Label("Create resume", systemImage: "doc.badge.plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .listRowBackground(Color.clear)
                    .disabled(snapshot.isEmpty)
                }
            }
            .navigationTitle("Tailor a resume")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .navigationDestination(item: $created) { ModeSwitcherView(resume: $0) }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).foregroundStyle(.secondary).monospacedDigit() }
    }

    private func terms(_ title: String, _ list: [Keyword]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline)
            Text(list.prefix(15).map(\.display).joined(separator: ", "))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func create(_ plan: TailorPlan) {
        let trimmed = targetTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resume = CareerTailor.makeResume(from: plan, title: trimmed.isEmpty ? "Tailored resume" : trimmed)
        context.insert(resume.theme)
        for section in resume.sections {
            section.items.forEach { context.insert($0) }
            context.insert(section)
        }
        context.insert(resume)
        try? context.save()
        created = resume
    }
}
