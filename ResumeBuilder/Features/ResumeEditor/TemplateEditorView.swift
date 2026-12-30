import SwiftUI
import SwiftData

/// The content editor: a profile card, a links card, then one card per resume section.
struct TemplateEditorView: View {
    @Bindable var resume: Resume
    @Environment(\.modelContext) private var context
    @State private var collapsed: Set<UUID> = []
    @State private var showSectionPicker = false
    @State private var pendingDelete: SectionModel?
    @State private var showReorder = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if resume.theme.template.supportsPhoto {
                    PhotoCard(resume: resume)
                }
                ProfileCard(person: $resume.person, aiContext: { AIContext.text(for: resume) })
                LinksCard(person: $resume.person)

                ForEach(resume.orderedSections) { section in
                    SectionCard(
                        section: section,
                        resume: resume,
                        context: context,
                        isCollapsed: collapsedBinding(for: section.id),
                        onDelete: { pendingDelete = section }
                    )
                }

                Button { showSectionPicker = true } label: {
                    Label("Add new section", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.soft)
                .accessibilityIdentifier("template-add-section")

                if resume.sections.count > 1 {
                    Button { showReorder = true } label: {
                        Label("Reorder sections and entries", systemImage: "arrow.up.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                    .accessibilityIdentifier("template-reorder")
                }
            }
            .padding(16)
        }
        .sheet(isPresented: $showReorder) {
            ReorderSheet(resume: resume)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("template-editor-list")
        .confirmationDialog("Select section type", isPresented: $showSectionPicker, titleVisibility: .visible) {
            ForEach(SectionKind.allCases) { kind in
                Button(kind.defaultTitle) { addSection(kind) }
            }
            Button("Cancel", role: .cancel) { }
        }
        .confirmationDialog(
            "Delete this section?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { section in
            Button("Delete", role: .destructive) { delete(section) }
        } message: { section in
            Text("\"\(section.title)\" and everything in it will be removed.")
        }
    }

    private func collapsedBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { collapsed.contains(id) },
            set: { isCollapsed in
                if isCollapsed { collapsed.insert(id) } else { collapsed.remove(id) }
            }
        )
    }

    private func addSection(_ kind: SectionKind) {
        let item = ItemModel(headline: "")
        context.insert(item)
        let section = SectionModel(kind: kind, title: kind.defaultTitle, items: [item])
        context.insert(section)
        resume.appendSection(section)
        try? context.save()
    }

    private func delete(_ section: SectionModel) {
        resume.sections.removeAll { $0.id == section.id }
        Array(section.items).forEach { context.delete($0) }
        context.delete(section)
        resume.renumber()
        try? context.save()
        pendingDelete = nil
    }
}

// MARK: - Profile

private struct ProfileCard: View {
    @Binding var person: Person
    let aiContext: () -> String

    var body: some View {
        CardSection(title: "Profile", symbol: "person.crop.circle") {
            LabeledField(title: "Full name", text: $person.fullName)
            LabeledField(title: "Headline", text: $person.headline) {
                HStack(spacing: 0) {
                    VoiceButton(target: .title, context: aiContext) { lines in
                        if let first = lines.first { person.headline = first }
                    }
                    AIWriteMenu(kind: .headline, text: $person.headline, context: aiContext)
                }
            }
            LabeledField(title: "Email", text: $person.email, error: ContactValidation.emailError(person.email))
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: person.email) { _, new in
                    let clean = ContactValidation.sanitizeEmail(new)
                    if clean != new { person.email = clean }
                }
            LabeledField(title: "Phone", text: $person.phone, error: ContactValidation.phoneError(person.phone))
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .onChange(of: person.phone) { _, new in
                    let clean = ContactValidation.sanitizePhone(new)
                    if clean != new { person.phone = clean }
                }
            LabeledField(title: "Location", text: $person.location)
        }
    }
}

private struct LinksCard: View {
    @Binding var person: Person

    var body: some View {
        CardSection(title: "Links", symbol: "link") {
            if person.links.isEmpty {
                Text("Add LinkedIn, GitHub, a portfolio, or anything else recruiters should see.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach($person.links) { $link in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(link.label.isEmpty ? "New link" : link.label)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button(role: .destructive) {
                            let id = link.id
                            person.links.removeAll { $0.id == id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Delete link")
                    }
                    LabeledField(title: "Label", text: $link.label)
                    LabeledField(title: "URL", text: $link.url, error: ContactValidation.urlError(link.url))
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                }
                .padding(12)
                .background(Color.appNested, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Menu {
                Button("LinkedIn") { add("LinkedIn", "https://linkedin.com/in/") }
                Button("GitHub") { add("GitHub", "https://github.com/") }
                Button("Portfolio") { add("Portfolio", "https://") }
                Button("Other") { add("", "https://") }
            } label: {
                Label("Add link", systemImage: "link.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
    }

    private func add(_ label: String, _ url: String) {
        person.links.append(LinkItem(label: label, url: url))
    }
}

// MARK: - Section card

private struct SectionCard: View {
    @Bindable var section: SectionModel
    let resume: Resume
    let context: ModelContext
    @Binding var isCollapsed: Bool
    let onDelete: () -> Void

    private var position: (isFirst: Bool, isLast: Bool) {
        let all = resume.orderedSections
        let index = all.firstIndex(where: { $0.id == section.id }) ?? 0
        return (index == 0, index == all.count - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if section.isVisible && !isCollapsed {
                if section.kind == .summary {
                    SummaryEditor(section: section, context: context, aiContext: { AIContext.text(for: resume) })
                } else {
                    itemsEditor
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .opacity(section.isVisible ? 1 : 0.6)
        .animation(.snappy, value: isCollapsed)
    }

    private var header: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: section.kind.symbolName)

            TextField("Section title", text: $section.title)
                .font(.headline)

            if section.isVisible {
                Button {
                    isCollapsed.toggle()
                } label: {
                    Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel(isCollapsed ? "Expand section" : "Collapse section")
            }

            Menu {
                Button { resume.moveSection(section, by: -1) } label: { Label("Move up", systemImage: "arrow.up") }
                    .disabled(position.isFirst)
                Button { resume.moveSection(section, by: 1) } label: { Label("Move down", systemImage: "arrow.down") }
                    .disabled(position.isLast)
                Button { section.isVisible.toggle() } label: {
                    Label(section.isVisible ? "Hide from resume" : "Show on resume",
                          systemImage: section.isVisible ? "eye.slash" : "eye")
                }
                Divider()
                Button(role: .destructive, action: onDelete) { Label("Delete section", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Section options")
        }
    }

    private var itemsEditor: some View {
        VStack(spacing: 12) {
            ForEach(section.orderedItems) { item in
                ItemCard(item: item, section: section, context: context)
            }

            Button { addItem() } label: {
                Label("Add \(section.kind.itemNoun)", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
    }

    private func addItem() {
        let item = ItemModel(headline: "")
        context.insert(item)
        section.items.append(item)
        section.insertItem(item, after: nil)
        try? context.save()
    }
}

// MARK: - Summary

private struct SummaryEditor: View {
    @Bindable var section: SectionModel
    let context: ModelContext
    let aiContext: () -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text("Two to four sentences about your experience and goals. Leave a blank line to start a new paragraph.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VoiceButton(target: .summary, context: aiContext) { lines in
                    let spoken = lines.joined(separator: " ")
                    let existing = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    text.wrappedValue = existing.isEmpty ? spoken : existing + "\n\n" + spoken
                }
                AIWriteMenu(kind: .summary, text: text, context: aiContext)
            }

            TextEditor(text: text)
                .frame(minHeight: 140, alignment: .topLeading)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
        }
    }

    private var text: Binding<String> {
        Binding(
            get: {
                guard let item = section.orderedItems.first else { return "" }
                // Older data kept paragraphs in `bullets`.
                return item.bullets.isEmpty ? item.headline : item.bullets.joined(separator: "\n\n")
            },
            set: { newValue in
                let item: ItemModel
                if let existing = section.orderedItems.first {
                    item = existing
                } else {
                    item = ItemModel(headline: "")
                    context.insert(item)
                    section.items.append(item)
                }
                item.headline = newValue
                item.bullets = []
            }
        )
    }
}

// MARK: - Item card

private struct ItemCard: View {
    @Bindable var item: ItemModel
    let section: SectionModel
    let context: ModelContext

    private var kind: SectionKind { section.kind }

    private var position: (isFirst: Bool, isLast: Bool) {
        let all = section.orderedItems
        let index = all.firstIndex(where: { $0.id == item.id }) ?? 0
        return (index == 0, index == all.count - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(item.headline.isEmpty ? "New \(kind.itemNoun)" : item.headline)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Menu {
                    Button { section.moveItem(item, by: -1) } label: { Label("Move up", systemImage: "arrow.up") }
                        .disabled(position.isFirst)
                    Button { section.moveItem(item, by: 1) } label: { Label("Move down", systemImage: "arrow.down") }
                        .disabled(position.isLast)
                    Button { duplicate() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Divider()
                    Button(role: .destructive) { remove() } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 28)
                }
                .accessibilityLabel("Item options")
            }

            LabeledField(title: kind.headlinePlaceholder, text: $item.headline)
            LabeledField(title: kind.subheadlinePlaceholder, text: Binding($item.subheadline, default: "")) {
                // In Experience, the second field is the job title.
                if kind == .experience {
                    VoiceButton(target: .title, context: { section.title }) { lines in
                        if let first = lines.first { item.subheadline = first }
                    }
                }
            }

            if kind.supportsLocation {
                LabeledField(title: "Location", text: locationBinding)
            }
            if kind.supportsDates {
                dateControls
            }

            bulletEditor
        }
        .padding(12)
        .background(Color.appNested, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Location and dates

    private var locationBinding: Binding<String> {
        Binding(
            get: { item.location ?? item.meta["location"] ?? "" },
            set: { item.location = $0.isEmpty ? nil : $0 }
        )
    }

    private var dateControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show dates", isOn: Binding(
                get: { item.startDate != nil },
                set: { on in
                    if on {
                        item.startDate = item.startDate ?? Date()
                    } else {
                        item.startDate = nil
                        item.endDate = nil
                    }
                }
            ))

            if let start = item.startDate {
                DatePicker("Start", selection: Binding(
                    get: { start },
                    set: { newStart in
                        item.startDate = newStart
                        // Keep the range valid if the start moves past the end.
                        if let end = item.endDate, end < newStart { item.endDate = newStart }
                    }
                ), displayedComponents: .date)

                Toggle("Present", isOn: Binding(
                    get: { item.endDate == nil },
                    set: { present in
                        item.endDate = present ? nil : max(Date(), item.startDate ?? Date())
                    }
                ))

                if let end = item.endDate {
                    DatePicker("End", selection: Binding(
                        get: { end },
                        set: { item.endDate = $0 }
                    ), in: start..., displayedComponents: .date)
                }
            }
        }
        .font(.subheadline)
        .tint(Color.appAccent)
    }

    // MARK: Bullets

    private var bulletEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind.bulletsLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            ForEach(item.bullets.indices, id: \.self) { index in
                bulletRow(index)
            }

            HStack {
                Button {
                    item.bullets.append("")
                } label: {
                    Label("Add \(kind == .skills ? "skill line" : "detail")", systemImage: "plus.circle")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .tint(Color.appAccent)

                Spacer()

                if kind != .skills {
                    VoiceButton(target: .bullets, style: .labeled("Speak"), context: roleContext) { lines in
                        // Replace a single empty placeholder bullet instead of leaving it behind.
                        if item.bullets.count == 1, item.bullets[0].trimmingCharacters(in: .whitespaces).isEmpty {
                            item.bullets = lines
                        } else {
                            item.bullets.append(contentsOf: lines)
                        }
                    }
                }
            }
        }
    }

    /// One bullet: a full-width text field, with its tools on a slim row underneath.
    private func bulletRow(_ index: Int) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .foregroundStyle(.secondary)
                    .padding(.top, 10)
                TextField("Detail point", text: bulletBinding(index), axis: .vertical)
                    .lineLimit(1...8)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
            }

            HStack(spacing: 2) {
                if kind != .skills {
                    VoiceButton(target: .bullets, context: roleContext) { lines in
                        applySpoken(lines, at: index)
                    }
                    AIWriteMenu(kind: .bullet, text: bulletBinding(index), context: roleContext)
                }
                Button {
                    removeBullet(at: index)
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove detail point")
            }
        }
    }

    /// Spoken text fills an empty bullet. If the bullet already has text, it is kept and the
    /// spoken lines are added right after it.
    private func applySpoken(_ lines: [String], at index: Int) {
        guard !lines.isEmpty, index < item.bullets.count else { return }
        if item.bullets[index].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            item.bullets[index] = lines[0]
            item.bullets.insert(contentsOf: lines.dropFirst(), at: index + 1)
        } else {
            item.bullets.insert(contentsOf: lines, at: index + 1)
        }
    }

    private func roleContext() -> String {
        let parts = [section.title, item.headline, item.subheadline ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: ", ")
    }

    private func bulletBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < item.bullets.count ? item.bullets[index] : "" },
            set: { newValue in
                if index < item.bullets.count { item.bullets[index] = newValue }
            }
        )
    }

    private func removeBullet(at index: Int) {
        guard index < item.bullets.count else { return }
        item.bullets.remove(at: index)
    }

    // MARK: Item actions

    private func duplicate() {
        let copy = item.duplicated()
        context.insert(copy)
        section.items.append(copy)
        section.insertItem(copy, after: item)
        try? context.save()
    }

    private func remove() {
        section.items.removeAll { $0.id == item.id }
        context.delete(item)
        section.renumberItems()
        try? context.save()
    }
}
