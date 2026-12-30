import SwiftUI

/// Paste a job description, see how well the resume matches it. Nothing leaves the device.
struct ATSCheckView: View {
    @Environment(\.dismiss) private var dismiss
    let document: ResumeDocument
    /// Prefills the job text, for example from a tracked application.
    var initialJobDescription: String = ""

    @State private var jobDescription = ""
    @State private var report: ATSReport?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppTheme.spacing) {
                    inputCard
                    if let report {
                        scoreCard(report)
                        if !report.missing.isEmpty { keywordCard("Missing keywords", report.missing, tint: .orange,
                                                                 note: "Add the ones that are true for you, ideally in your experience bullets.") }
                        if !report.matched.isEmpty { keywordCard("Matched keywords", report.matched, tint: .green, note: nil) }
                        checksCard(report.checks)
                    } else {
                        structureOnlyCard
                    }
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                if jobDescription.isEmpty, !initialJobDescription.isEmpty { jobDescription = initialJobDescription }
            }
            .navigationTitle("ATS check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Cards

    private var inputCard: some View {
        CardSection(title: "Job description", symbol: "doc.text.magnifyingglass") {
            ZStack(alignment: .topLeading) {
                if jobDescription.isEmpty {
                    Text("Paste the job posting here.")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $jobDescription)
                    .focused($focused)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 150, maxHeight: 220)
                    .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            }

            HStack {
                Button("Paste") {
                    if let s = UIPasteboard.general.string { jobDescription = s }
                }
                .buttonStyle(.soft)
                Button("Analyze") {
                    focused = false
                    report = ATSAnalyzer.analyze(jobDescription: jobDescription, document: document)
                }
                .buttonStyle(.primary)
                .disabled(jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).count < 40)
            }
            Text("Runs on your device. The job text is never uploaded or saved.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var structureOnlyCard: some View {
        checksCard(ATSAnalyzer.structureChecks(document))
    }

    private func scoreCard(_ report: ATSReport) -> some View {
        let color: Color = report.score >= 70 ? .green : (report.score >= 45 ? .orange : .red)
        return CardSection(title: "Match score", symbol: "gauge.with.needle") {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: CGFloat(report.score) / 100)
                        .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(report.score)")
                        .font(.title.weight(.bold))
                }
                .frame(width: 84, height: 84)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Match score \(report.score) out of 100")

                Text(summary(for: report))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func summary(for report: ATSReport) -> String {
        if report.matched.isEmpty && report.missing.isEmpty { return "No keywords found. Paste more of the posting." }
        switch report.score {
        case 70...: return "Strong match. Your resume covers most of the posting's keywords."
        case 45..<70: return "Decent match. Work in the missing keywords that apply to you."
        default: return "Low match. Tailor your headline, summary and bullets to this posting."
        }
    }

    private func keywordCard(_ title: String, _ words: [String], tint: Color, note: String?) -> some View {
        CardSection(title: title, symbol: tint == .green ? "checkmark.circle" : "exclamationmark.circle") {
            FlowLayout(spacing: 8) {
                ForEach(words, id: \.self) { word in
                    Text(word)
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(tint.opacity(0.15), in: Capsule())
                }
            }
            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func checksCard(_ checks: [ATSReport.Check]) -> some View {
        CardSection(title: "Resume checks", symbol: "checklist") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(checks) { check in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: icon(check.status))
                            .foregroundStyle(color(check.status))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.title).font(.subheadline.weight(.semibold))
                            Text(check.detail).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func icon(_ s: ATSReport.Check.Status) -> String {
        switch s {
        case .pass: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.circle.fill"
        }
    }

    private func color(_ s: ATSReport.Check.Status) -> Color {
        switch s {
        case .pass: return .green
        case .warn: return .orange
        case .fail: return .red
        }
    }
}

/// Wraps children onto new lines, like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return arrange(width: width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), origins)
    }
}
