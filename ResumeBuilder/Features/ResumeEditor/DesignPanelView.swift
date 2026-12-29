import SwiftUI

/// Template gallery, color, typography and paper controls.
/// Color controls only appear for templates that support color.
struct DesignPanelView: View {
    let resume: Resume

    var body: some View {
        // A blank resume would make every template tile look empty, so preview with sample content.
        let own = ResumeDocument(resume: resume)
        let previewDocument = own.blocks.isEmpty ? SampleResume.previewDocument : own

        ScrollView {
            DesignControls(theme: resume.theme, document: previewDocument)
                .padding(16)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("design-panel")
    }
}

private struct DesignControls: View {
    @Bindable var theme: ThemeModel
    let document: ResumeDocument

    private static let swatches = ["#4F46E5", "#0A84FF", "#0EA5A4", "#16A34A", "#F59E0B", "#EF4444", "#DB2777", "#374151"]

    var body: some View {
        VStack(spacing: 16) {
            templateCard
            colorSection
            typographyCard
            paperCard

            Button {
                withAnimation(.snappy) { reset() }
            } label: {
                Label("Reset design", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
    }

    // MARK: Template

    private var templateCard: some View {
        CardSection(title: "Template", symbol: "rectangle.on.rectangle") {
            TemplateGallery(document: document,
                            baseStyle: ResumeStyle(theme: theme),
                            selected: theme.template,
                            onSelect: { option in
                                withAnimation(.snappy) { theme.template = option }
                            })
        }
    }

    // MARK: Color

    @ViewBuilder
    private var colorSection: some View {
        if theme.template.supportsColor {
            colorCard
        } else {
            blackAndWhiteNote
        }
    }

    private var blackAndWhiteNote: some View {
        CardSection(title: "Color", symbol: "paintpalette") {
            Text("\(theme.template.displayName) is black and white, so it prints cleanly and works with every applicant tracking system. Choose a template from the Color group to pick an accent color.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var colorCard: some View {
        CardSection(title: "Accent color", symbol: "paintpalette") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Self.swatches, id: \.self) { hex in
                        Button {
                            theme.accentHex = hex
                        } label: {
                            Circle()
                                .fill(Color(uiColor: UIColor(hex: hex)))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary.opacity(isSelected(hex) ? 0.9 : 0), lineWidth: 2)
                                        .padding(-4)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Accent \(hex)")
                        .accessibilityAddTraits(isSelected(hex) ? .isSelected : [])
                    }

                    ColorPicker("Custom", selection: Binding(
                        get: { Color(uiColor: UIColor(hex: theme.accentHex)) },
                        set: { theme.accentHex = UIColor($0).hexString }
                    ), supportsOpacity: false)
                    .labelsHidden()
                }
                .padding(8)
            }

            if theme.template.usesFill {
                Toggle(isOn: $theme.useGradient) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Gradient background")
                        Text("Fades your color into a darker shade behind the header or sidebar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(Color.appAccent)
            }
        }
    }

    private func isSelected(_ hex: String) -> Bool {
        theme.accentHex.caseInsensitiveCompare(hex) == .orderedSame
    }

    // MARK: Typography and spacing

    private var typographyCard: some View {
        CardSection(title: "Typography and spacing", symbol: "textformat.size") {
            SliderRow(title: "Text size", valueText: "\(String(format: "%.1f", theme.bodySize)) pt",
                      value: $theme.bodySize, range: 9...13, step: 0.5)
            SliderRow(title: "Margins", valueText: "\(Int(theme.marginPt)) pt",
                      value: $theme.marginPt, range: 24...72, step: 4)
            SliderRow(title: "Spacing", valueText: "\(String(format: "%.1f", theme.spacingScale))×",
                      value: $theme.spacingScale, range: 0.6...1.6, step: 0.1)
        }
    }

    // MARK: Paper

    private var paperCard: some View {
        CardSection(title: "Paper size", symbol: "doc") {
            Picker("Paper size", selection: Binding(
                get: { PDFPageFormat(rawValue: theme.pageFormatRaw) ?? .usLetter },
                set: { theme.pageFormatRaw = $0.rawValue }
            )) {
                ForEach(PDFPageFormat.allCases) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func reset() {
        let defaults = ThemeModel.default
        theme.template = .classic
        theme.accentHex = defaults.accentHex
        theme.bodySize = defaults.bodySize
        theme.marginPt = 48
        theme.spacingScale = 1.0
        theme.useGradient = true
        theme.pageFormatRaw = PDFPageFormat.usLetter.rawValue
    }
}

private struct SliderRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(valueText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: step)
                .tint(Color.appAccent)
        }
    }
}
