import Foundation

/// Where the app writes files it creates only so you can share them: exported PDFs, cover letters and
/// JSON backups. They live in one folder inside the system temporary directory, so they are easy to
/// measure and safe to delete. Your real data is stored separately and is never touched here.
enum ExportFiles {
    private static var folder: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ResumeBuilderExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A file URL inside the exports folder, with characters that file names can't hold removed.
    static func url(name: String, ext: String, fallback: String = "Resume") -> URL {
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = name.components(separatedBy: illegal).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return folder.appendingPathComponent("\(cleaned.isEmpty ? fallback : cleaned).\(ext)")
    }

    private static func contents() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
    }

    /// Total size of the files in bytes.
    static func size() -> Int64 {
        contents().reduce(into: Int64(0)) { total, url in
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    static func count() -> Int { contents().count }

    /// Deletes every export file. Returns how many were removed.
    @discardableResult
    static func clear() -> Int {
        var removed = 0
        for url in contents() where (try? FileManager.default.removeItem(at: url)) != nil { removed += 1 }
        return removed
    }

    /// Deletes export files older than a day. Run at launch so leftovers never pile up.
    static func purgeOld(olderThan age: TimeInterval = 86_400) {
        let cutoff = Date().addingTimeInterval(-age)
        for url in contents() {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff { try? FileManager.default.removeItem(at: url) }
        }
    }
}

/// Size of the saved library (resumes, cover letters, applications and photos). Read only.
enum SavedDataInfo {
    static func size() -> Int64 {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: false),
              let files = try? FileManager.default.contentsOfDirectory(
                at: support, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        // SwiftData keeps its store as "default.store" plus "-wal" and "-shm" companions.
        return files.filter { $0.lastPathComponent.hasPrefix("default.store") }
            .reduce(into: Int64(0)) { total, url in
                total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
    }
}

enum ByteText {
    static func string(_ bytes: Int64) -> String {
        bytes == 0 ? "Zero KB" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
