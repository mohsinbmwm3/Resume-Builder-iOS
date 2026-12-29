import SwiftUI

enum EditorTab: String, CaseIterable, Identifiable {
    case content = "Content"
    case design = "Design"
    case preview = "Preview"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .content: return "list.bullet.rectangle"
        case .design: return "paintpalette"
        case .preview: return "doc.text.magnifyingglass"
        }
    }
}

/// The editor screen for one resume. On iPhone it is a floating Content / Design / Preview bar;
/// on iPad the editor sits beside a live preview.
struct ModeSwitcherView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var hSize
    @Bindable var resume: Resume

    @State private var tab: EditorTab = .content
    @State private var showShare = false
    @State private var pdfURL: URL?
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showExportError = false
    @State private var showATS = false
    @State private var showAssistant = false

    // The body is kept short on purpose. One long modifier chain makes the
    // Swift type-checker time out, so each concern lives in its own property.
    var body: some View {
        screen
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(resume.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .modifier(EditorPresentations(
                showShare: $showShare,
                pdfURL: pdfURL,
                showRename: $showRename,
                renameText: $renameText,
                showExportError: $showExportError,
                showATS: $showATS,
                showAssistant: $showAssistant,
                resume: resume,
                onRename: commitRename
            ))
            .onChange(of: resume.person) { _, _ in
                try? context.save()
            }
            .onDisappear {
                resume.touch()
                try? context.save()
            }
    }

    // MARK: - Screen

    @ViewBuilder
    private var screen: some View {
        if resume.layoutMode == .freeform {
            FreeformCanvasView(resume: resume)
        } else if hSize == .compact {
            compactBody
        } else {
            regularBody
        }
    }

    private var compactBody: some View {
        panel(for: tab)
            .safeAreaInset(edge: .bottom) {
                EditorTabBar(selection: $tab)
            }
    }

    private var regularBody: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                panelPicker
                panel(for: tab == .design ? .design : .content)
            }
            .frame(minWidth: 340, idealWidth: 400, maxWidth: 440)

            Divider()

            TemplatePreview(resume: resume)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var panelPicker: some View {
        Picker("Panel", selection: panelBinding) {
            Text("Content").tag(EditorTab.content)
            Text("Design").tag(EditorTab.design)
        }
        .pickerStyle(.segmented)
        .padding(16)
    }

    private var panelBinding: Binding<EditorTab> {
        Binding(
            get: { tab == .design ? EditorTab.design : EditorTab.content },
            set: { tab = $0 }
        )
    }

    @ViewBuilder
    private func panel(for tab: EditorTab) -> some View {
        switch tab {
        case .content: TemplateEditorView(resume: resume)
        case .design: DesignPanelView(resume: resume)
        case .preview: TemplatePreview(resume: resume)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: exportPDF) {
                Label("Export PDF", systemImage: "square.and.arrow.up")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            moreMenu
        }
    }

    private var moreMenu: some View {
        Menu {
            Button(action: beginRename) {
                Label("Rename", systemImage: "pencil")
            }
            if resume.layoutMode == .structured {
                Button { showAssistant = true } label: {
                    Label("Assistant", systemImage: "sparkles")
                }
            }
            Button { showATS = true } label: {
                Label("ATS check", systemImage: "checkmark.seal")
            }
            layoutPicker
            AppearancePicker()
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More")
    }

    private var layoutPicker: some View {
        Picker("Layout", selection: layoutBinding) {
            Label("Structured", systemImage: "list.bullet.rectangle")
                .tag(LayoutMode.structured)
            Label("Free-form", systemImage: "square.on.square.dashed")
                .tag(LayoutMode.freeform)
        }
        .pickerStyle(.inline)
    }

    private var layoutBinding: Binding<LayoutMode> {
        Binding(
            get: { resume.layoutMode },
            set: { newValue in
                resume.layoutMode = newValue
                try? context.save()
            }
        )
    }

    // MARK: - Actions

    private func beginRename() {
        renameText = resume.title
        showRename = true
    }

    private func commitRename() {
        let title = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { resume.title = title }
    }

    private func exportPDF() {
        do {
            let data = try PDFExport.makePDF(resume: resume)
            let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            let cleaned = resume.title.components(separatedBy: illegal).joined().trimmingCharacters(in: .whitespaces)
            let fileName = cleaned.isEmpty ? "Resume" : cleaned
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileName).pdf")
            try data.write(to: url)
            pdfURL = url
            showShare = true
        } catch {
            showExportError = true
        }
    }
}

// MARK: - Sheet and alerts

/// Share sheet, rename alert and export-error alert, grouped so the main body stays small.
private struct EditorPresentations: ViewModifier {
    @Binding var showShare: Bool
    let pdfURL: URL?
    @Binding var showRename: Bool
    @Binding var renameText: String
    @Binding var showExportError: Bool
    @Binding var showATS: Bool
    @Binding var showAssistant: Bool
    let resume: Resume
    let onRename: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showAssistant) {
                AssistantSheet(resume: resume)
            }
            .sheet(isPresented: $showATS) {
                ATSCheckView(document: ResumeDocument(resume: resume))
            }
            .sheet(isPresented: $showShare) {
                if let pdfURL { ShareSheet(items: [pdfURL]) }
            }
            .alert("Rename resume", isPresented: $showRename) {
                TextField("Title", text: $renameText)
                Button("Save", action: onRename)
                Button("Cancel", role: .cancel) { }
            }
            .alert("Couldn't export the PDF", isPresented: $showExportError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Something went wrong while building the file. Try again.")
            }
    }
}

// MARK: - Floating tab bar

private struct EditorTabBar: View {
    @Binding var selection: EditorTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(EditorTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(6)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }

    private func tabButton(_ tab: EditorTab) -> some View {
        let isSelected = selection == tab
        return Button {
            withAnimation(.snappy) { selection = tab }
        } label: {
            Label(tab.rawValue, systemImage: tab.symbol)
                .font(.subheadline.weight(.semibold))
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? Color.appAccent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
