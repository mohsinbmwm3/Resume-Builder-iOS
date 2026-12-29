import SwiftUI
import PhotosUI
import VisionKit

/// Scan a printed resume, or pick photos or screenshots of one, and turn it into an editable resume.
/// Recognition and layout detection run on the device.
struct ScanResumeView: View {
    @Environment(\.dismiss) private var dismiss
    let onCreate: (Resume) -> Void

    private enum Phase {
        case idle
        case working
        case ready(ParsedResume, ScanLayout)
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var templateOverride: ResumeTemplate?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppTheme.spacing) {
                    switch phase {
                    case .idle: startCard
                    case .working: workingCard
                    case .ready(let parsed, let layout): resultCards(parsed, layout)
                    case .failed(let message): failedCard(message)
                    }
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle("Scan a resume")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCameraView { images in
                    showCamera = false
                    if let images { process(images) }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, items in loadPhotos(items) }
        }
        .presentationDetents([.large])
    }

    // MARK: Cards

    private var startCard: some View {
        VStack(spacing: AppTheme.spacing) {
            CardSection(title: "Bring in a resume", symbol: "doc.viewfinder") {
                Text("Photograph a printed resume or choose pictures of one. The text is read on your device, then rebuilt as an editable resume that matches the closest template. Nothing is uploaded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if VNDocumentCameraViewController.isSupported {
                    Button { showCamera = true } label: {
                        Label("Scan with camera", systemImage: "camera.viewfinder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                }

                PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .images) {
                    Label("Choose photos or screenshots", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.soft)
            }

            CardSection(title: "Tips", symbol: "lightbulb") {
                Text("Use bright, even light and lay the page flat. For several pages, scan or pick them in order. Always check the result, because scanned text can have small mistakes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var workingCard: some View {
        CardSection(title: "Reading your resume", symbol: "text.viewfinder") {
            HStack(spacing: 12) {
                ProgressView()
                Text("Recognizing text on your device…").foregroundStyle(.secondary)
            }
        }
    }

    private func failedCard(_ message: String) -> some View {
        VStack(spacing: AppTheme.spacing) {
            CardSection(title: "That didn't work", symbol: "exclamationmark.triangle") {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            }
            Button("Try again") { phase = .idle }.buttonStyle(.soft)
        }
    }

    @ViewBuilder
    private func resultCards(_ parsed: ParsedResume, _ layout: ScanLayout) -> some View {
        let template = templateOverride ?? layout.template

        CardSection(title: "What I found", symbol: "checkmark.seal") {
            row("Name", parsed.name.isEmpty ? "Not found" : parsed.name)
            row("Email", parsed.email.isEmpty ? "Not found" : parsed.email)
            row("Phone", parsed.phone.isEmpty ? "Not found" : parsed.phone)
            row("Sections", parsed.sections.isEmpty ? "None" : parsed.sections.map(\.title).joined(separator: ", "))
        }

        CardSection(title: "Closest template", symbol: "rectangle.on.rectangle") {
            Text("\(template.displayName)\(layout.isTwoColumn ? " · two columns" : "")\(layout.hasColor ? " · color" : " · black and white")")
                .font(.subheadline.weight(.semibold))
            Text("You can change the template any time in the Design tab.")
                .font(.footnote).foregroundStyle(.secondary)
        }

        Button {
            let resume = parsed.makeResume(layout: layout)
            if let override = templateOverride { resume.theme.template = override }
            onCreate(resume)
            dismiss()
        } label: {
            Text("Create resume")
        }
        .buttonStyle(.primary)
        .disabled(parsed.isEmpty)

        Text("Review everything after it opens. Scanned text can contain small mistakes.")
            .font(.footnote).foregroundStyle(.secondary)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
            Text(value).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
    }

    // MARK: Work

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        phase = .working
        Task {
            var images: [UIImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    images.append(image)
                }
            }
            pickerItems = []
            if images.isEmpty {
                phase = .failed("I couldn't open those pictures.")
            } else {
                process(images)
            }
        }
    }

    private func process(_ images: [UIImage]) {
        phase = .working
        Task {
            do {
                let lines = try await ResumeScanner.recognize(images)
                let layout = ResumeScanner.analyzeLayout(lines: lines, images: images)
                let ordered = ResumeScanner.readingOrder(lines, layout: layout)
                let parsed = ResumeTextParser.parse(lines: ordered)
                phase = parsed.isEmpty ? .failed("I found text but couldn't make a resume out of it.") : .ready(parsed, layout)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

// MARK: - Document camera

/// Apple's document scanner: finds page edges, flattens and enhances the picture.
struct DocumentCameraView: UIViewControllerRepresentable {
    /// Called with the scanned pages, or nil if cancelled or failed.
    let onFinish: ([UIImage]?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: ([UIImage]?) -> Void
        init(onFinish: @escaping ([UIImage]?) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            onFinish(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onFinish(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish(nil)
        }
    }
}
