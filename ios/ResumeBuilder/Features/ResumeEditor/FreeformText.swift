import UIKit

/// Text styling for free-form blocks. The canvas and the PDF exporter both use this,
/// so measured heights and line breaks agree.
enum FreeformText {

    static func font(for block: Block) -> UIFont {
        let size = CGFloat(min(max(block.fontSize, 6), 72))
        let base = UIFont.systemFont(ofSize: size, weight: block.isBold ? .bold : .regular)
        guard block.isItalic, let d = base.fontDescriptor.withSymbolicTraits([.traitItalic, block.isBold ? .traitBold : []]) else {
            return base
        }
        return UIFont(descriptor: d, size: size)
    }

    static func alignment(for block: Block) -> NSTextAlignment {
        switch block.alignment {
        case 1: return .center
        case 2: return .right
        default: return .left
        }
    }

    static func attributed(_ block: Block) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment(for: block)
        paragraph.lineBreakMode = .byWordWrapping
        return NSAttributedString(string: block.text, attributes: [
            .font: font(for: block),
            .foregroundColor: UIColor(hex: block.colorHex),
            .paragraphStyle: paragraph
        ])
    }

    /// Height needed to show all of the text at the given width.
    static func height(of block: Block, width: CGFloat) -> CGFloat {
        let text = block.text.isEmpty ? " " : block.text
        var probe = block
        probe.text = text
        let rect = attributed(probe).boundingRect(
            with: CGSize(width: max(width, 20), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(rect.height) + 2
    }

    /// Draws a block into the current UIKit graphics context (top-left origin).
    static func draw(_ block: Block) {
        switch block.kind {
        case .text:
            attributed(block).draw(with: block.frame,
                                   options: [.usesLineFragmentOrigin, .usesFontLeading],
                                   context: nil)
        case .image:
            guard let data = block.imageData, let image = UIImage(data: data) else { return }
            // Aspect-fit inside the frame.
            let scale = min(block.frame.width / image.size.width, block.frame.height / image.size.height)
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: block.frame.midX - w / 2, y: block.frame.midY - h / 2, width: w, height: h))
        }
    }

    /// Downscales a picked photo so the saved resume stays small. Keeps the aspect ratio.
    static func prepareImage(_ data: Data, maxSide: CGFloat = 1200) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
