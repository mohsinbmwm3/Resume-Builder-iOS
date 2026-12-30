import SwiftUI
import UniformTypeIdentifiers

/// Share sheet, file picker and result alert for backup and restore. Grouped in one modifier
/// so RootView's body stays short enough for the type-checker.
struct BackupPresentations: ViewModifier {
    @Binding var showImporter: Bool
    @Binding var shareURL: URL?
    @Binding var message: String?
    let onImport: (URL) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url): onImport(url)
                case .failure: message = "I couldn't open that file."
                }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL { ShareSheet(items: [shareURL]) }
            }
            .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
    }
}

enum BackupFiles {
    /// Writes the resumes to a temporary JSON file and returns its URL.
    static func write(_ resumes: [Resume], name: String) throws -> URL {
        let data = try ResumeSchema.encode(resumes)
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = name.components(separatedBy: illegal).joined().trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(cleaned.isEmpty ? "Resume" : cleaned).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Reads a backup from a file the user picked. Handles security-scoped access.
    static func read(_ url: URL) throws -> [Resume] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        return try ResumeSchema.decode(data)
    }
}
