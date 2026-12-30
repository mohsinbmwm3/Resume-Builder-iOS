import UIKit
import PDFKit

/// Turns a document into PDF data or a thumbnail, with a small cache for thumbnails.
/// Safe to call off the main thread: it only touches value types and the thread-safe cache.
enum ResumeRenderer {
    private static let thumbnails = NSCache<NSString, UIImage>()

    /// Identifies a render. Same content and same style give the same key.
    static func key(document: ResumeDocument, style: ResumeStyle) -> String {
        "\(document.fingerprint)|\(style.signature)"
    }

    static func pdfData(document: ResumeDocument, style: ResumeStyle, title: String) -> Data {
        PDFExport.makeData(document: document, style: style, title: title)
    }

    /// Drops every cached preview. They are redrawn the next time they are needed.
    static func clearThumbnails() {
        thumbnails.removeAllObjects()
    }

    static func cachedThumbnail(key: String) -> UIImage? {
        thumbnails.object(forKey: key as NSString)
    }

    /// Renders page 1 as an image, reusing a cached one when possible.
    static func renderThumbnail(document: ResumeDocument, style: ResumeStyle, key: String) -> UIImage? {
        if let hit = cachedThumbnail(key: key) { return hit }

        let data = PDFExport.makeData(document: document, style: style, title: "")
        guard let page = PDFDocument(data: data)?.page(at: 0) else { return nil }

        let size = style.pageFormat.size
        let width: CGFloat = 520
        let target = CGSize(width: width, height: width * size.height / size.width)
        let image = page.thumbnail(of: target, for: .mediaBox)

        thumbnails.setObject(image, forKey: key as NSString)
        return image
    }
}
