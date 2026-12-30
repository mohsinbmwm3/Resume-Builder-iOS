# Resume Builder for iOS

A modern iOS resume builder application built with SwiftUI and SwiftData, supporting both structured templates and free-form canvas editing modes.

## Features

- 🌗 **Modern, adaptive UI**: One design system (`Core/DesignSystem`) across every screen, with light, dark and system appearance
- 🗂️ **Resume library**: Grid of live thumbnails with search, rename, duplicate and delete
- 🧱 **Card-based editor**: Collapsible section cards, move up/down, hide, duplicate and delete, with order that persists
- 📝 **Structured Template Mode**: Create ATS-friendly resumes with predefined sections
- 🎨 **Ten templates in two groups**: *Color* (Modern, Accent, Banner, Sidebar, Ribbon, Profile) and *Black and white* (Classic, Compact, Plain, Elegant)
- 🌈 **Accent color and gradient**: Color templates take any accent and fade it into a darker shade behind headers and sidebars. Black and white templates stay monochrome
- 🤳 **Profile photo**: Sidebar, Ribbon and Profile have a photo spot. Choose from your library or take one with the camera; other templates hide the option
- 🔧 **Formatter**: text size, margins, spacing and US Letter/A4
- 🔍 **Preview is the export**: The live preview and thumbnails display the real PDF from one renderer (`Features/Export/PDFExport.swift`), so a template is built once and always matches
- 🗓️ **Typed section fields**: Per-section labels, location, and start/end date pickers with "Present"
- 📑 **Section management**: Reorder, hide, and delete sections; duplicate whole resumes
- 🎨 **Free-Form Canvas Mode**: Page-accurate canvas with drag, resize, text styling (size, bold, italic, color, alignment), photos, layering, and "From my resume" to start from your content
- ✅ **ATS check**: Paste a job description to see matched and missing keywords plus resume checks. Runs on-device
- 📷 **Scan a printed resume**: Camera or photos in, editable resume out. Text recognition runs on-device
- ✨ **On-device AI**: Writing help on bullets, summary and headline, plus an assistant that changes template, color, layout and fields. Needs iOS 26 and Apple Intelligence; everything else works without it
- ✉️ **Cover letters**: Pick a resume, add the job, and get a first draft (on-device AI when available, a template otherwise). Letters match the resume's style and accent color and export as PDF
- 💼 **Job application tracker**: Status, applied date, interview rounds, notes, the job description, and which resume you sent. Runs the ATS check against the saved job text
- 💾 **Backup and restore**: Export one or all resumes as JSON and restore them later. The format (`Core/Schema/ResumeSchema.swift`) is platform-independent and versioned
- 🧩 **AIService**: One protocol (`Core/AI/AIService.swift`) that features use for AI, with an on-device implementation today and room for a cloud one later
- 🎙️ **Voice input**: Speak a job title, summary or what you did in a role. Speech is recognized on-device where supported, then turned into clean bullet points (with the on-device model when available, plain clean-up otherwise)
- ↕️ **Drag to reorder**: Reorder sections and entries from the Content tab
- 📄 **PDF Export**: Text-based, ATS-readable PDF with real pagination, clickable links, and page footers
- 💾 **SwiftData Persistence**: All resumes are automatically saved using SwiftData
- 🎯 **Clean Architecture**: Well-organized codebase following clean architecture principles

## Requirements

- iOS 17.0+
- Xcode 15.0+
- Swift 5.9+

## Project Structure

```
ResumeBuilder/
├── App/
│   └── ResumeBuilderApp.swift          # App entry point
├── Core/
│   ├── Models/
│   │   └── Models.swift                 # Data models (Resume, SectionModel, ItemModel, etc.)
│   └── Extensions/
│       └── Bindings+Default.swift       # SwiftUI binding extensions
├── Features/
│   ├── ResumeList/
│   │   └── RootView.swift               # Main resume list view
│   ├── ResumeEditor/
│   │   ├── ModeSwitcherView.swift       # Mode switcher (Structured/Free-form)
│   │   ├── TemplateEditorView.swift     # Structured template editor
│   │   ├── TemplatePreview.swift        # Live preview of structured template
│   │   └── FreeformCanvasView.swift     # Free-form canvas editor
│   └── Export/
│       ├── PDFExport.swift              # PDF generation logic
│       ├── Attr.swift                   # PDF text styling utilities
│       └── ShareSheet.swift             # Share sheet for PDF export
└── Resources/
    └── Info.plist                       # App configuration
```

## Architecture

The project follows **Clean Architecture** principles:

- **App Layer**: Application entry point and configuration
- **Core Layer**: Domain models and shared utilities
- **Features Layer**: Feature modules organized by functionality
  - Each feature is self-contained with its views and logic
  - Features can be easily extended or modified independently

## Usage

1. **Create a Resume**: Tap the "+" button to create a new resume with sample data
2. **Edit Profile**: Update your personal information in the Profile section
3. **Add Sections**: Add and customize sections like Experience, Education, Skills, etc.
4. **Switch Modes**: Toggle between Structured and Free-Form modes
5. **Export PDF**: Tap the export button to generate and share your resume as PDF

## Data Models

- **Resume**: Main resume document containing person info, sections, and blocks
- **SectionModel**: Represents a section (Experience, Education, etc.)
- **ItemModel**: Individual items within a section
- **ThemeModel**: Theme configuration for styling
- **Block**: Free-form canvas blocks (text or image)

## Future Enhancements

- [x] Date pickers & metadata editors for items
- [x] Theme switcher (colors/fonts) and A4 paper option
- [x] Image picker for free-form image blocks
- [x] Drag-to-reorder sections and entries
- [x] ATS checker (keyword match vs a pasted job description, on-device)
- [ ] Undo/redo using UndoManager
- [ ] Section presets (Experience/Education/Skills) templates
- [ ] Import/export of Resume as JSON for backup
- [x] Scan a printed resume or screenshots (Vision OCR + layout detection picks the closest template)
- [x] On-device writing help (Apple Foundation Models, iOS 26+ on Apple Intelligence devices)
- [x] On-device assistant that edits template, color, layout, profile and summary, with undo

## License

See LICENSE file for details.

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.
