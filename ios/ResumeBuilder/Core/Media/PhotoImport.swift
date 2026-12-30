import UIKit

/// Prepares a profile photo for storage: center-crops to a square, downsizes, and compresses.
/// Keeps resumes small and makes sure camera orientation is baked in.
enum PhotoImport {
    static let side: CGFloat = 600

    static func prepare(_ image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }

        // Largest centered square.
        let crop = min(size.width, size.height)
        let target = min(crop, side)
        let scale = target / crop
        let drawSize = CGSize(width: size.width * scale, height: size.height * scale)
        let origin = CGPoint(x: (target - drawSize.width) / 2, y: (target - drawSize.height) / 2)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: target, height: target), format: format)
        let squared = renderer.image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: target, height: target))
            image.draw(in: CGRect(origin: origin, size: drawSize))
        }
        return squared.jpegData(compressionQuality: 0.8)
    }

    /// A neutral stand-in portrait for the sample resume and template previews.
    static func placeholderPortrait() -> Data? {
        let size = CGSize(width: 400, height: 400)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let colors = [UIColor(red: 0.78, green: 0.82, blue: 0.90, alpha: 1).cgColor,
                          UIColor(red: 0.62, green: 0.68, blue: 0.80, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            let config = UIImage.SymbolConfiguration(pointSize: 260, weight: .regular)
            if let symbol = UIImage(systemName: "person.fill", withConfiguration: config)?
                .withTintColor(UIColor(white: 1, alpha: 0.92), renderingMode: .alwaysOriginal) {
                let w = symbol.size.width
                let h = symbol.size.height
                symbol.draw(in: CGRect(x: (size.width - w) / 2, y: size.height - h * 0.92, width: w, height: h))
            }
        }
        return image.jpegData(compressionQuality: 0.8)
    }
}
