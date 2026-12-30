import SwiftUI
import PDFKit

/// Live preview. It shows the real PDF the exporter produces, so it always matches the export:
/// same fonts, same page breaks, same links. Pinch to zoom and scroll through every page.
struct TemplatePreview: View {
    let resume: Resume
    @State private var data: Data?

    var body: some View {
        let document = ResumeDocument(resume: resume)
        let style = ResumeStyle(theme: resume.theme)
        let key = ResumeRenderer.key(document: document, style: style)
        let title = resume.title

        PDFPreviewView(data: data)
            .background(Color.appBackground)
            .task(id: key) {
                // Render off the main thread. Restarts automatically as the resume changes.
                let result = await Task.detached(priority: .userInitiated) {
                    ResumeRenderer.pdfData(document: document, style: style, title: title)
                }.value
                data = result
            }
            .accessibilityIdentifier("template-preview-scroll")
    }
}

/// PDFKit viewer that keeps the reader's place when the document is replaced.
struct PDFPreviewView: UIViewRepresentable {
    let data: Data?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.pageBreakMargins = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        view.backgroundColor = .systemGroupedBackground
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard let data, let document = PDFDocument(data: data) else { return }

        // Remember where the reader was, then restore it in the new document.
        var restore: (pageIndex: Int, point: CGPoint)?
        if let destination = view.currentDestination,
           let page = destination.page,
           let oldDocument = view.document {
            restore = (oldDocument.index(for: page), destination.point)
        }

        view.document = document

        if let restore, let page = document.page(at: restore.pageIndex) {
            view.go(to: PDFDestination(page: page, at: restore.point))
        }
    }
}
