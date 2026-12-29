import SwiftUI

/// Pick a starting point and a template, then create.
struct NewResumeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var useSample = false
    @State private var template: ResumeTemplate = .classic
    // Un-inserted sample used only to draw the template previews.
    @State private var previewResume = SampleResume.make()

    @State private var showScan = false

    let onCreate: (_ useSample: Bool, _ template: ResumeTemplate) -> Void
    /// Receives a resume built from a scan. The caller inserts it and opens the editor.
    let onImport: (Resume) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    startingPoint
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
                    onCreate(useSample, template)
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
                }
                option(title: "Sample", subtitle: "See how it looks", symbol: "doc.text.fill", isSelected: useSample, id: "add-sample-resume") {
                    useSample = true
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
