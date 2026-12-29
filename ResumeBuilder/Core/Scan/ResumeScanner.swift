import UIKit
import Vision

/// One recognized line of text. `box` is normalized (0...1) with the origin at the bottom left.
struct OCRLine {
    let text: String
    let box: CGRect
    let page: Int
}

/// What the page looked like.
struct ScanLayout {
    var isTwoColumn = false
    var hasColor = false
    var hasColoredHeader = false
    var accentHex: String?

    /// The closest of the app's templates.
    var template: ResumeTemplate {
        switch (hasColor, hasColoredHeader, isTwoColumn) {
        case (true, true, true): return .profile
        case (true, true, false): return .banner
        case (true, false, true): return .sidebar
        case (true, false, false): return .modern
        case (false, _, true): return .elegant
        default: return .classic
        }
    }
}

/// On-device text recognition and layout detection using Apple's Vision framework.
enum ResumeScanner {

    enum ScanError: LocalizedError {
        case noText
        var errorDescription: String? { "I couldn't find any text. Try a flatter, brighter photo." }
    }

    static func recognize(_ images: [UIImage]) async throws -> [OCRLine] {
        try await Task.detached(priority: .userInitiated) {
            var result: [OCRLine] = []
            for (page, image) in images.enumerated() {
                guard let cg = image.cgImage else { continue }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: cg,
                                                    orientation: cgOrientation(image.imageOrientation),
                                                    options: [:])
                try handler.perform([request])
                for observation in request.results ?? [] {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { result.append(OCRLine(text: text, box: observation.boundingBox, page: page)) }
                }
            }
            if result.isEmpty { throw ScanError.noText }
            return result
        }.value
    }

    /// UIImage and Vision number their orientations differently, so map them explicitly.
    private static func cgOrientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    // MARK: - Reading order

    /// Lines in the order a person would read them. Two-column pages read the left column
    /// first, then the right.
    static func readingOrder(_ lines: [OCRLine], layout: ScanLayout) -> [String] {
        var out: [String] = []
        let pages = Set(lines.map(\.page)).sorted()
        for page in pages {
            let pageLines = lines.filter { $0.page == page }
            if layout.isTwoColumn {
                let split = columnSplit(pageLines)
                let left = pageLines.filter { $0.box.midX < split }
                let right = pageLines.filter { $0.box.midX >= split }
                for group in [left, right] {
                    out.append(contentsOf: group.sorted { $0.box.midY > $1.box.midY }.map(\.text))
                }
            } else {
                out.append(contentsOf: pageLines.sorted { $0.box.midY > $1.box.midY }.map(\.text))
            }
        }
        return out
    }

    /// X position that best separates a left column from a right column.
    private static func columnSplit(_ lines: [OCRLine]) -> CGFloat {
        let starts = lines.map { $0.box.minX }.sorted()
        guard starts.count > 3 else { return 0.4 }
        // The biggest gap between line start positions in the middle of the page.
        var best: (gap: CGFloat, at: CGFloat) = (0, 0.4)
        for i in 1..<starts.count where starts[i] > 0.15 && starts[i - 1] < 0.7 {
            let gap = starts[i] - starts[i - 1]
            if gap > best.gap { best = (gap, (starts[i] + starts[i - 1]) / 2) }
        }
        return best.at
    }

    // MARK: - Layout and color

    static func analyzeLayout(lines: [OCRLine], images: [UIImage]) -> ScanLayout {
        var layout = ScanLayout()
        let first = lines.filter { $0.page == 0 }
        if first.count >= 10 {
            let wide = first.filter { $0.box.minX < 0.3 && $0.box.maxX > 0.65 }.count
            let narrowLeft = first.filter { $0.box.maxX < 0.45 }.count
            let right = first.filter { $0.box.minX > 0.3 }.count
            let n = Double(first.count)
            // Most lines sit in one of two bands and few span the full width.
            layout.isTwoColumn = Double(narrowLeft) / n > 0.2 && Double(right) / n > 0.3 && Double(wide) / n < 0.25
        }
        if let image = images.first, let color = dominantColor(in: image) {
            layout.hasColor = color.share > 0.02
            layout.hasColoredHeader = color.headerShare > 0.4
            layout.accentHex = layout.hasColor ? color.hex : nil
        }
        return layout
    }

    private struct ColorInfo { let hex: String; let share: Double; let headerShare: Double }

    /// Samples a tiny copy of the page: the most common strongly colored hue, and how much of the
    /// top fifth is colored (a header band).
    private static func dominantColor(in image: UIImage) -> ColorInfo? {
        guard let cg = image.cgImage else { return nil }
        let w = 64, h = 64
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var buckets = [Int](repeating: 0, count: 12)
        var sums = [[Double]](repeating: [0, 0, 0], count: 12)
        var colored = 0
        var headerColored = 0
        let headerRows = h / 5

        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
                var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0
                UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&hue, saturation: &sat, brightness: &bri, alpha: nil)
                let isColor = sat > 0.35 && bri > 0.2 && bri < 0.95
                if isColor {
                    colored += 1
                    let bucket = min(11, Int(hue * 12))
                    buckets[bucket] += 1
                    sums[bucket][0] += r; sums[bucket][1] += g; sums[bucket][2] += b
                    if y < headerRows { headerColored += 1 }
                }
            }
        }
        guard colored > 0, let top = buckets.indices.max(by: { buckets[$0] < buckets[$1] }), buckets[top] > 0 else {
            return ColorInfo(hex: "#4F46E5", share: 0, headerShare: 0)
        }
        let n = Double(buckets[top])
        let color = UIColor(red: sums[top][0] / n, green: sums[top][1] / n, blue: sums[top][2] / n, alpha: 1)
        return ColorInfo(hex: color.hexString,
                         share: Double(colored) / Double(w * h),
                         headerShare: Double(headerColored) / Double(w * headerRows))
    }
}
