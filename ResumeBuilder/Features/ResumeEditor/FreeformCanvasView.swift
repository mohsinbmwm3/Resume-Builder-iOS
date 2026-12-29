import SwiftUI
import PhotosUI

/// Free-form editor. Blocks live in page points (the same space the PDF uses), and the page is
/// scaled to fit the screen, so what you lay out is what exports.
struct FreeformCanvasView: View {
    @Bindable var resume: Resume

    @State private var selectedID: UUID?
    @State private var photoItem: PhotosPickerItem?
    @State private var confirmClear = false

    private let grid: CGFloat = 4
    private let canvasSpace = "freeform-canvas"

    private var pageSize: CGSize { ResumeStyle(theme: resume.theme).pageFormat.size }
    private var selectedIndex: Int? { resume.blocks.firstIndex { $0.id == selectedID } }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            canvas
            if let index = selectedIndex {
                FreeformInspector(
                    block: resume.blocks[index],
                    onChange: { change in mutate(resume.blocks[index].id, change) },
                    onForward: { reorder(index, toFront: true) },
                    onBackward: { reorder(index, toFront: false) },
                    onDuplicate: { duplicate(index) },
                    onDelete: { delete(index) },
                    onReplaceImage: { data in mutate(resume.blocks[index].id) { $0.imageData = data } }
                )
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
        .onChange(of: photoItem) { _, item in addPhoto(item) }
        .confirmationDialog("Clear the canvas?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear everything", role: .destructive) {
                resume.blocks = []
                selectedID = nil
            }
        } message: {
            Text("All text and images on the canvas will be removed.")
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button { addText() } label: { Label("Text", systemImage: "textformat") }
                    .buttonStyle(.soft)
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Image", systemImage: "photo")
                }
                .buttonStyle(.soft)
                Button { layoutFromResume() } label: { Label("From my resume", systemImage: "wand.and.stars") }
                    .buttonStyle(.soft)
                if !resume.blocks.isEmpty {
                    Button(role: .destructive) { confirmClear = true } label: { Label("Clear", systemImage: "trash") }
                        .buttonStyle(.soft)
                }
            }
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    // MARK: - Canvas

    private var canvas: some View {
        GeometryReader { geo in
            let page = pageSize
            let scale = max(0.1, min(geo.size.width / page.width, geo.size.height / page.height))
            ZStack(alignment: .topLeading) {
                // The page is paper, so it stays white in dark mode.
                Color.white
                    .contentShape(Rectangle())
                    .onTapGesture { selectedID = nil }

                ForEach(resume.blocks.sorted { $0.z < $1.z }) { block in
                    CanvasBlockView(
                        block: block,
                        isSelected: block.id == selectedID,
                        scale: scale,
                        space: canvasSpace,
                        onSelect: { selectedID = block.id },
                        onMove: { origin in move(block.id, to: origin) },
                        onResize: { size in resize(block.id, to: size) }
                    )
                }
            }
            .frame(width: page.width, height: page.height)
            .clipped()
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: page.width * scale, height: page.height * scale, alignment: .topLeading)
            .coordinateSpace(name: canvasSpace)
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Editing

    private func mutate(_ id: UUID, _ change: (inout Block) -> Void) {
        guard let i = resume.blocks.firstIndex(where: { $0.id == id }) else { return }
        var block = resume.blocks[i]
        change(&block)
        if block.kind == .text {
            // Text boxes grow to fit their text.
            block.frame.size.height = FreeformText.height(of: block, width: block.frame.width)
        }
        block.frame = clamped(block.frame)
        resume.blocks[i] = block
    }

    private func move(_ id: UUID, to origin: CGPoint) {
        mutate(id) { b in
            b.frame.origin = CGPoint(x: snap(origin.x), y: snap(origin.y))
        }
    }

    private func resize(_ id: UUID, to size: CGSize) {
        mutate(id) { b in
            b.frame.size.width = max(32, snap(size.width))
            if b.kind == .image { b.frame.size.height = max(32, snap(size.height)) }
        }
    }

    private func snap(_ v: CGFloat) -> CGFloat { (v / grid).rounded() * grid }

    /// Keeps a frame on the page.
    private func clamped(_ frame: CGRect) -> CGRect {
        let page = pageSize
        var f = frame
        f.size.width = min(max(f.width, 16), page.width)
        f.size.height = min(max(f.height, 8), page.height)
        f.origin.x = min(max(f.origin.x, 0), page.width - f.width)
        f.origin.y = min(max(f.origin.y, 0), page.height - f.height)
        return f
    }

    private var topZ: Double { (resume.blocks.map(\.z).max() ?? 0) + 1 }

    private func addText() {
        var block = Block(kind: .text)
        block.text = "New text"
        let offset = CGFloat(resume.blocks.count % 10) * 20
        block.frame = CGRect(x: 48 + offset, y: 48 + offset, width: 240, height: 20)
        block.frame.size.height = FreeformText.height(of: block, width: 240)
        block.z = topZ
        resume.blocks.append(block)
        selectedID = block.id
    }

    private func addPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            defer { photoItem = nil }
            guard let raw = try? await item.loadTransferable(type: Data.self),
                  let data = FreeformText.prepareImage(raw),
                  let image = UIImage(data: data) else { return }
            var block = Block(kind: .image)
            block.imageData = data
            let width: CGFloat = 140
            block.frame = CGRect(x: 48, y: 48, width: width, height: width * image.size.height / image.size.width)
            block.z = topZ
            block.frame = clamped(block.frame)
            resume.blocks.append(block)
            selectedID = block.id
        }
    }

    private func reorder(_ index: Int, toFront: Bool) {
        guard resume.blocks.indices.contains(index) else { return }
        let zs = resume.blocks.map(\.z)
        resume.blocks[index].z = toFront ? (zs.max() ?? 0) + 1 : (zs.min() ?? 0) - 1
    }

    private func duplicate(_ index: Int) {
        guard resume.blocks.indices.contains(index) else { return }
        var copy = resume.blocks[index]
        copy.id = UUID()
        copy.frame.origin.x += 16
        copy.frame.origin.y += 16
        copy.frame = clamped(copy.frame)
        copy.z = topZ
        resume.blocks.append(copy)
        selectedID = copy.id
    }

    private func delete(_ index: Int) {
        guard resume.blocks.indices.contains(index) else { return }
        resume.blocks.remove(at: index)
        selectedID = nil
    }

    // MARK: - Start from the structured resume

    /// Lays the structured content out as editable blocks. Shrinks the type a little if it
    /// doesn't fit on one page.
    private func layoutFromResume() {
        let doc = ResumeDocument(resume: resume)
        guard !(doc.name.isEmpty && doc.blocks.isEmpty) else { return }
        var result: [Block] = []
        for factor in [1.0, 0.92, 0.85, 0.78] {
            let attempt = FreeformLayout.blocks(from: doc, page: pageSize, factor: factor)
            result = attempt.blocks
            if attempt.fits { break }
        }
        resume.blocks = result
        selectedID = nil
    }
}

// MARK: - Layout from structured content

enum FreeformLayout {
    static func blocks(from doc: ResumeDocument, page: CGSize, factor: Double) -> (blocks: [Block], fits: Bool) {
        let margin: CGFloat = 40
        let width = page.width - margin * 2
        var y = margin
        var z = 0.0
        var out: [Block] = []
        var fits = true

        func add(_ text: String, size: Double, bold: Bool = false, italic: Bool = false,
                 align: Int = 0, color: String = "#000000", x: CGFloat? = nil, w: CGFloat? = nil,
                 advance: Bool = true, gap: CGFloat = 2) {
            var b = Block(kind: .text)
            b.text = text
            b.fontSize = (size * factor).rounded(.toNearestOrAwayFromZero)
            b.isBold = bold
            b.isItalic = italic
            b.alignment = align
            b.colorHex = color
            let bw = w ?? width
            b.frame = CGRect(x: x ?? margin, y: y, width: bw, height: 0)
            b.frame.size.height = FreeformText.height(of: b, width: bw)
            z += 1
            b.z = z
            if y + b.frame.height > page.height - margin { fits = false }
            out.append(b)
            if advance { y += b.frame.height + gap }
        }

        if !doc.name.isEmpty { add(doc.name, size: 24, bold: true) }
        if !doc.headline.isEmpty { add(doc.headline, size: 13, color: "#444444") }
        if !doc.contactLine.isEmpty { add(doc.contactParts.joined(separator: "  |  "), size: 10, color: "#555555") }
        if !doc.links.isEmpty { add(doc.links.map(\.label).joined(separator: "  |  "), size: 10, color: "#555555") }
        y += 8

        for block in doc.blocks {
            add(block.title.uppercased(), size: 11, bold: true, gap: 4)
            for node in block.nodes {
                switch node {
                case .section: break
                case .paragraph(let t):
                    add(t, size: 10.5, gap: 4)
                case .entry(let title, let subtitle, let dates, _):
                    let datesWidth: CGFloat = dates == nil ? 0 : 130
                    let startY = y
                    add(title, size: 11, bold: true, w: width - datesWidth - 8, advance: false)
                    let titleHeight = out.last?.frame.height ?? 0
                    if let dates {
                        y = startY
                        add(dates, size: 10, align: 2, color: "#555555", x: margin + width - datesWidth, w: datesWidth, advance: false)
                    }
                    y = startY + titleHeight + 1
                    if let subtitle { add(subtitle, size: 10.5, italic: true, color: "#333333") }
                case .bullet(let t):
                    add("•  " + t, size: 10.5, x: margin + 8, w: width - 8, gap: 2)
                }
            }
            y += 8
        }
        return (out, fits)
    }
}

// MARK: - One block on the canvas

private struct CanvasBlockView: View {
    let block: Block
    let isSelected: Bool
    let scale: CGFloat
    let space: String
    let onSelect: () -> Void
    let onMove: (CGPoint) -> Void
    let onResize: (CGSize) -> Void

    @GestureState private var dragDelta = CGSize.zero
    @GestureState private var resizeDelta = CGSize.zero

    private var handle: CGFloat { 22 / scale }

    var body: some View {
        content
            .frame(width: displayedWidth, height: displayedHeight, alignment: .topLeading)
            .overlay(selectionBorder)
            .overlay(alignment: .bottomTrailing) { if isSelected { resizeHandle } }
            .offset(x: block.frame.minX + dragDelta.width / scale,
                    y: block.frame.minY + dragDelta.height / scale)
            .gesture(moveGesture)
            .onTapGesture(perform: onSelect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(block.kind == .text ? (block.text.isEmpty ? "Empty text" : block.text) : "Image")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var displayedWidth: CGFloat { max(16, block.frame.width + resizeDelta.width / scale) }
    private var displayedHeight: CGFloat {
        block.kind == .image ? max(16, block.frame.height + resizeDelta.height / scale) : block.frame.height
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
        case .text:
            Text(block.text.isEmpty ? "Text" : block.text)
                .font(Font(FreeformText.font(for: block) as CTFont))
                .foregroundStyle(block.text.isEmpty ? Color.gray : Color(uiColor: UIColor(hex: block.colorHex)))
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        case .image:
            if let data = block.imageData, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                ZStack {
                    Rectangle().strokeBorder(Color.gray, style: StrokeStyle(lineWidth: 1 / scale, dash: [4 / scale, 4 / scale]))
                    Image(systemName: "photo").foregroundStyle(.gray)
                }
            }
        }
    }

    private var textAlignment: TextAlignment {
        switch block.alignment {
        case 1: return .center
        case 2: return .trailing
        default: return .leading
        }
    }

    private var frameAlignment: Alignment {
        switch block.alignment {
        case 1: return .top
        case 2: return .topTrailing
        default: return .topLeading
        }
    }

    private var selectionBorder: some View {
        Rectangle()
            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5 / scale)
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(space))
            .updating($dragDelta) { value, state, _ in state = value.translation }
            .onChanged { _ in if !isSelected { onSelect() } }
            .onEnded { value in
                onMove(CGPoint(x: block.frame.minX + value.translation.width / scale,
                               y: block.frame.minY + value.translation.height / scale))
            }
    }

    private var resizeHandleGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(space))
            .updating($resizeDelta) { value, state, _ in state = value.translation }
            .onEnded { value in
                onResize(CGSize(width: block.frame.width + value.translation.width / scale,
                                height: block.frame.height + value.translation.height / scale))
            }
    }

    private var resizeHandle: some View {
        Circle()
            .fill(Color.accentColor)
            .overlay(Circle().stroke(Color.white, lineWidth: 2 / scale))
            .frame(width: handle, height: handle)
            .offset(x: handle / 2, y: handle / 2)
            .gesture(resizeHandleGesture)
    }
}

// MARK: - Inspector

private struct FreeformInspector: View {
    let block: Block
    let onChange: ((inout Block) -> Void) -> Void
    let onForward: () -> Void
    let onBackward: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    let onReplaceImage: (Data) -> Void

    @State private var replaceItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 10) {
            if block.kind == .text { textControls } else { imageControls }
            commonControls
        }
        .padding(12)
        .background(.regularMaterial)
    }

    private var textControls: some View {
        VStack(spacing: 10) {
            TextField("Text", text: Binding(
                get: { block.text },
                set: { new in onChange { $0.text = new } }
            ), axis: .vertical)
                .lineLimit(1...4)
                .padding(10)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))

            HStack(spacing: 12) {
                Stepper(value: Binding(
                    get: { block.fontSize },
                    set: { new in onChange { $0.fontSize = min(max(new, 6), 72) } }
                ), in: 6...72, step: 1) {
                    Text("\(Int(block.fontSize)) pt").font(.subheadline.monospacedDigit())
                }
                .fixedSize()

                toggle("bold", isOn: block.isBold, label: "Bold") { on in onChange { $0.isBold = on } }
                toggle("italic", isOn: block.isItalic, label: "Italic") { on in onChange { $0.isItalic = on } }

                ColorPicker("Color", selection: Binding(
                    get: { Color(uiColor: UIColor(hex: block.colorHex)) },
                    set: { new in onChange { $0.colorHex = UIColor(new).hexString } }
                ), supportsOpacity: false)
                .labelsHidden()
            }

            Picker("Alignment", selection: Binding(
                get: { block.alignment },
                set: { new in onChange { $0.alignment = new } }
            )) {
                Image(systemName: "text.alignleft").tag(0)
                Image(systemName: "text.aligncenter").tag(1)
                Image(systemName: "text.alignright").tag(2)
            }
            .pickerStyle(.segmented)
        }
    }

    private var imageControls: some View {
        PhotosPicker(selection: $replaceItem, matching: .images) {
            Label(block.imageData == nil ? "Choose photo" : "Replace photo", systemImage: "photo.on.rectangle")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.soft)
        .onChange(of: replaceItem) { _, item in
            guard let item else { return }
            Task {
                defer { replaceItem = nil }
                if let raw = try? await item.loadTransferable(type: Data.self),
                   let data = FreeformText.prepareImage(raw) {
                    onReplaceImage(data)
                }
            }
        }
    }

    private var commonControls: some View {
        HStack(spacing: 18) {
            Button(action: onForward) { Image(systemName: "square.2.layers.3d.top.filled") }
                .accessibilityLabel("Bring to front")
            Button(action: onBackward) { Image(systemName: "square.2.layers.3d.bottom.filled") }
                .accessibilityLabel("Send to back")
            Button(action: onDuplicate) { Image(systemName: "plus.square.on.square") }
                .accessibilityLabel("Duplicate")
            Spacer()
            Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }
                .accessibilityLabel("Delete")
        }
        .font(.title3)
    }

    private func toggle(_ symbol: String, isOn: Bool, label: String, action: @escaping (Bool) -> Void) -> some View {
        Button { action(!isOn) } label: {
            Image(systemName: symbol)
                .frame(width: 36, height: 32)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(isOn ? Color.accentColor : Color.appField, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
