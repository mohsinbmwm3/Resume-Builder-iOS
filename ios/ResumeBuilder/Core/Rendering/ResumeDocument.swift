import Foundation

/// A plain-value snapshot of a resume, ready to render. The PDF exporter, the live preview and
/// the thumbnails all draw from this, so what you see is what you export.
struct ResumeDocument {
    struct Link {
        let label: String
        let url: URL
    }

    enum Node: Hashable {
        case section(String)
        case entry(title: String, subtitle: String?, dates: String?, location: String?)
        case paragraph(String)
        case bullet(String)
    }

    /// One visible, non-empty section.
    struct Block {
        let kind: SectionKind
        let title: String
        /// Entries, paragraphs and bullets. Does not include the section title.
        let nodes: [Node]
    }

    let name: String
    let headline: String
    let contactParts: [String]
    let email: String?
    let links: [Link]
    let blocks: [Block]
    /// Cropped, compressed profile photo. Only some templates draw it.
    let photoData: Data?
    private let photoKey: Int

    var contactLine: String { contactParts.joined(separator: "  •  ") }

    /// A hash of everything that affects the drawn output. Used for caching renders.
    var fingerprint: Int {
        var hasher = Hasher()
        hasher.combine(name)
        hasher.combine(headline)
        hasher.combine(contactParts)
        hasher.combine(photoKey)
        for link in links {
            hasher.combine(link.label)
            hasher.combine(link.url.absoluteString)
        }
        for block in blocks {
            hasher.combine(block.kind.rawValue)
            hasher.combine(block.title)
            hasher.combine(block.nodes)
        }
        return hasher.finalize()
    }

    init(resume: Resume) {
        func clean(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }

        let person = resume.person
        let emailValue = clean(person.email)

        var builtBlocks: [Block] = []
        for section in resume.orderedSections where section.isVisible {
            var sectionNodes: [Node] = []

            if section.kind == .summary {
                for item in section.orderedItems {
                    // Summary text lives in `headline` (blank lines split paragraphs).
                    // Older data stored paragraphs in `bullets`, which still wins when present.
                    let paragraphs = item.bullets.isEmpty
                        ? item.headline.components(separatedBy: "\n\n") + [item.subheadline ?? ""]
                        : item.bullets
                    for p in paragraphs {
                        if let t = clean(p) { sectionNodes.append(.paragraph(t)) }
                    }
                }
            } else {
                for item in section.orderedItems {
                    let title = clean(item.headline)
                    let subtitle = clean(item.subheadline)
                    let bullets = item.bullets.compactMap { clean($0) }
                    let dates = ResumeDateFormatter.range(start: item.startDate, end: item.endDate)
                    let location = item.resolvedLocation

                    if title == nil && subtitle == nil && bullets.isEmpty && dates == nil && location == nil { continue }

                    sectionNodes.append(.entry(title: title ?? "", subtitle: subtitle, dates: dates, location: location))
                    for b in bullets { sectionNodes.append(.bullet(b)) }
                }
            }

            // Empty sections are skipped so a stray title never appears on its own.
            guard !sectionNodes.isEmpty else { continue }
            builtBlocks.append(Block(kind: section.kind,
                                     title: clean(section.title) ?? section.kind.defaultTitle,
                                     nodes: sectionNodes))
        }

        self.name = clean(person.fullName) ?? ""
        self.headline = clean(person.headline) ?? ""
        self.contactParts = [person.email, person.phone, person.location].compactMap { clean($0) }
        // Only a valid address becomes a tappable mailto: link.
        self.email = emailValue.flatMap { ContactValidation.isValidEmail($0) ? $0 : nil }
        self.links = person.links.compactMap { link in
            guard let url = ContactValidation.normalizedURL(link.url) else { return nil }
            // Fall back to the host when the label is blank so the link isn't lost.
            let label = clean(link.label) ?? url.host ?? url.absoluteString
            return Link(label: label, url: url)
        }
        self.blocks = builtBlocks
        self.photoData = resume.photoData
        self.photoKey = resume.photoData?.hashValue ?? 0
    }
}

extension ResumeDocument {
    /// The blocks in the order a template draws them. Most keep your order. "Skills first" moves the
    /// Summary and Skills to the top, which suits career changers and new graduates.
    func blocks(for template: ResumeTemplate) -> [Block] {
        guard template.skillsFirst else { return blocks }
        let summary = blocks.filter { $0.kind == .summary }
        let skills = blocks.filter { $0.kind == .skills }
        let rest = blocks.filter { $0.kind != .summary && $0.kind != .skills }
        return summary + skills + rest
    }
}
