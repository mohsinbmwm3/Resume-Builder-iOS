import SwiftUI
import PDFKit

/// A small picture of page 1, rendered from the real PDF so every template looks exactly right.
/// Images render in the background and are cached, so scrolling stays smooth.
struct PageThumbnail: View {
    let document: ResumeDocument
    let style: ResumeStyle
    @State private var loaded: UIImage?

    var body: some View {
        let key = ResumeRenderer.key(document: document, style: style)
        let size = style.pageFormat.size
        let image = ResumeRenderer.cachedThumbnail(key: key) ?? loaded

        ZStack {
            Color.white
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .accessibilityHidden(true)
        .task(id: key) {
            if ResumeRenderer.cachedThumbnail(key: key) != nil { return }
            let doc = document
            let st = style
            let result = await Task.detached(priority: .utility) {
                ResumeRenderer.renderThumbnail(document: doc, style: st, key: key)
            }.value
            loaded = result
        }
    }
}

/// Thumbnail for a free-form resume. Rendered on the main actor because it reads the model;
/// only redone when the resume changes.
struct FreeformThumbnail: View {
    let resume: Resume
    @State private var image: UIImage?

    var body: some View {
        let size = ResumeStyle(theme: resume.theme).pageFormat.size
        ZStack {
            Color.white
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .accessibilityHidden(true)
        .task(id: resume.updatedAt) { render(size: size) }
    }

    private func render(size: CGSize) {
        guard !resume.isDeleted, resume.modelContext != nil,
              let data = try? PDFExport.makePDF(resume: resume),
              let page = PDFDocument(data: data)?.page(at: 0) else { return }
        let width: CGFloat = 520
        image = page.thumbnail(of: CGSize(width: width, height: width * size.height / size.width), for: .mediaBox)
    }
}

/// A selectable template preview, used in the design panel and the new-resume sheet.
struct TemplateTile: View {
    let template: ResumeTemplate
    let document: ResumeDocument
    let baseStyle: ResumeStyle
    let isSelected: Bool

    private var style: ResumeStyle {
        var s = baseStyle
        s.template = template
        return s
    }

    var body: some View {
        VStack(spacing: 8) {
            PageThumbnail(document: document, style: style)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(isSelected ? Color.appAccent : Color.clear, lineWidth: 3)
                )
                .shadow(color: .black.opacity(0.10), radius: 4, y: 2)

            HStack(spacing: 4) {
                Text(template.displayName)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                if template.supportsPhoto {
                    Image(systemName: "person.crop.circle")
                        .font(.caption2)
                        .accessibilityLabel("Has photo")
                }
            }
            .foregroundStyle(isSelected ? Color.appAccent : Color.secondary)
        }
        // Make the whole tile (picture and label) the tap target.
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(template.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Templates in two groups: Color and Black and white. Laid out as a grid so every
/// template is visible without scrolling sideways.
struct TemplateGallery: View {
    let document: ResumeDocument
    let baseStyle: ResumeStyle
    let selected: ResumeTemplate
    let onSelect: (ResumeTemplate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            group(title: "Color", templates: ResumeTemplate.colorTemplates)
            group(title: "Black and white", templates: ResumeTemplate.simpleTemplates)
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)
    }

    private func group(title: String, templates: [ResumeTemplate]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: columns, alignment: .center, spacing: 14) {
                ForEach(templates) { template in
                    Button { onSelect(template) } label: {
                        TemplateTile(template: template,
                                     document: document,
                                     baseStyle: baseStyle,
                                     isSelected: selected == template)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }
}
