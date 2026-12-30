import SwiftUI

/// Pick a starting point and a template, then create.
struct NewResumeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var useSample = false
    @State private var starterID = StarterLibrary.defaultID
    @State private var template: ResumeTemplate = .classic
    // Un-inserted sample used only to draw the template previews.
    @State private var previewResume = SampleResume.make()

    @State private var showScan = false

    /// `starter` is nil for a blank resume.
    let onCreate: (_ starter: ResumeStarter?, _ template: ResumeTemplate) -> Void
    /// Receives a resume built from a scan. The caller inserts it and opens the editor.
    let onImport: (Resume) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    startingPoint
                    if useSample { starterPicker }
                    templates
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle("New resume")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showScan) {
                ScanResumeView { resume in
                    onImport(resume)
                    dismiss()
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onCreate(useSample ? StarterLibrary.starter(id: starterID) : nil, template)
                    dismiss()
                } label: {
                    Text("Create resume")
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("create-resume")
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
        .presentationDetents([.large])
    }

    private var startingPoint: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start from").font(.headline)
            HStack(spacing: 12) {
                option(title: "Blank", subtitle: "Start fresh", symbol: "doc", isSelected: !useSample, id: "add-empty-resume") {
                    useSample = false
                    previewResume = SampleResume.make()
                }
                option(title: "Sample", subtitle: "Pick your kind of job", symbol: "doc.text.fill", isSelected: useSample, id: "add-sample-resume") {
                    useSample = true
                    select(StarterLibrary.starter(id: starterID))
                }
            }
            Button { showScan = true } label: {
                HStack(spacing: 12) {
                    IconBadge(symbol: "doc.viewfinder")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scan a printed resume").font(.headline)
                        Text("Turn paper or screenshots into an editable resume").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("scan-resume")
        }
    }

    // MARK: Samples by profession

    private var starterPicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sample for").font(.headline)
            Text("Every sample is fictional. Replace it with your own details.")
                .font(.footnote).foregroundStyle(.secondary)

            ForEach(StarterLibrary.categories, id: \.self) { category in
                VStack(alignment: .leading, spacing: 8) {
                    Text(category).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(StarterLibrary.all.filter { $0.category == category }) { starter in
                            starterCard(starter)
                        }
                    }
                }
            }
        }
    }

    private func starterCard(_ starter: ResumeStarter) -> some View {
        let selected = starter.id == starterID
        return Button { select(starter) } label: {
            HStack(spacing: 10) {
                IconBadge(symbol: starter.symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(starter.profession).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text(starter.blurb).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.appField, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? Color.appAccent : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("starter-\(starter.id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Choosing a profession loads its sample into the previews and suggests the design that suits it.
    private func select(_ starter: ResumeStarter?) {
        guard let starter else { return }
        starterID = starter.id
        template = starter.template
        previewResume = starter.build()
    }

    private func option(title: String, subtitle: String, symbol: String, isSelected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                IconBadge(symbol: symbol)
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .stroke(isSelected ? Color.appAccent : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var templates: some View {
        let document = ResumeDocument(resume: previewResume)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Template").font(.headline)
            TemplateGallery(document: document,
                            baseStyle: ResumeStyle(theme: previewResume.theme),
                            selected: template,
                            onSelect: { template = $0 })
        }
    }
}
