import SwiftUI

/// Shows what the app keeps on this phone and lets you clear the temporary part.
struct StorageView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var exportBytes: Int64 = 0
    @State private var exportCount = 0
    @State private var dataBytes: Int64 = 0
    @State private var confirmClear = false
    @State private var lastCleared: Int?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Exported and backup files", value: ByteText.string(exportBytes))
                    LabeledContent("Files", value: "\(exportCount)")
                    Button("Clear temporary files…") { confirmClear = true }
                        .disabled(exportCount == 0)
                    if let lastCleared {
                        Label(lastCleared == 0 ? "Nothing to clear" : "Cleared \(lastCleared) file\(lastCleared == 1 ? "" : "s")",
                              systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("Temporary files")
                } footer: {
                    Text("Every time you export a PDF, share a cover letter or make a backup, the app creates a file to hand to the share sheet. iOS cleans these up eventually, and the app removes ones older than a day. You can clear them now to free space.")
                }

                Section {
                    LabeledContent("Resumes, letters, applications and photos", value: ByteText.string(dataBytes))
                } header: {
                    Text("Your saved work")
                } footer: {
                    Text("This is your data, not a cache, so it can't be cleared here. Deleting the app deletes it. Use Back up all resumes first if you plan to remove the app or change phones.")
                }

                Section {
                    Text("Small settings such as your theme, AI choices and usage counts are kept in the app's preferences. API keys and your anonymous AI device ID are kept in the iOS Keychain. Preview pictures are held in memory only and disappear when the app closes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Also stored")
                }
            }
            .navigationTitle("Storage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .onAppear(perform: refresh)
            .confirmationDialog("Clear temporary files?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear \(ByteText.string(exportBytes))", role: .destructive, action: clear)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes leftover PDF and backup files from past exports, and clears preview pictures held in memory. Your resumes, cover letters, applications and settings aren't touched. Files you already saved or sent stay where they are. You can export again at any time.")
            }
        }
    }

    private func refresh() {
        exportBytes = ExportFiles.size()
        exportCount = ExportFiles.count()
        dataBytes = SavedDataInfo.size()
    }

    private func clear() {
        lastCleared = ExportFiles.clear()
        ResumeRenderer.clearThumbnails()
        refresh()
    }
}
