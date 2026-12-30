import SwiftUI

/// A sparkles button that offers on-device writing help for one text field.
/// The result is always shown in a sheet first, so nothing is overwritten without a tap.
struct AIWriteMenu: View {
    let kind: OnDeviceAI.WritingKind
    @Binding var text: String
    /// Role details or resume text used as context. Called only when a suggestion is requested.
    let context: () -> String

    @State private var job: Job?
    @State private var showUnavailable = false
    @State private var showSettings = false

    struct Job: Identifiable {
        let id = UUID()
        let action: OnDeviceAI.WritingAction
        let original: String
        let context: String
    }

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Menu {
            ForEach(OnDeviceAI.WritingAction.actions(for: kind, hasText: hasText)) { action in
                Button {
                    start(action)
                } label: {
                    Label(action.title, systemImage: action.symbol)
                }
            }
        } label: {
            Image(systemName: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.appAccent)
                .frame(width: 32, height: 32)
        }
        .accessibilityLabel("Writing help")
        .sheet(item: $job) { job in
            AISuggestionSheet(job: job, kind: kind) { newText in
                text = newText
                ReviewPrompter.recordHappyMoment()
            }
        }
        .sheet(isPresented: $showSettings) { AISettingsView() }
        .alert("AI isn't available", isPresented: $showUnavailable) {
            Button("AI settings") { showSettings = true }
            Button("OK", role: .cancel) {}
        } message: {
            if case .unavailable(let why) = OnDeviceAI.status { Text(why) }
        }
    }

    private func start(_ action: OnDeviceAI.WritingAction) {
        guard OnDeviceAI.isAvailable else {
            showUnavailable = true
            return
        }
        job = Job(action: action, original: text, context: context())
    }
}

/// Shows the suggestion next to the original, with Use, Try again and Cancel.
struct AISuggestionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let job: AIWriteMenu.Job
    let kind: OnDeviceAI.WritingKind
    let onUse: (String) -> Void

    enum Phase {
        case working
        case done(String)
        case failed(String)
    }

    @State private var phase: Phase = .working
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !job.original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        CardSection(title: "Original", symbol: "text.quote") {
                            Text(job.original).font(.body).foregroundStyle(.secondary)
                        }
                    }

                    CardSection(title: "Suggestion", symbol: "sparkles") {
                        switch phase {
                        case .working:
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Writing on your device…").foregroundStyle(.secondary)
                            }
                        case .done(let text):
                            Text(text).font(.body).textSelection(.enabled)
                        case .failed(let message):
                            Label(message, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }

                    Text("Check the result for accuracy before you use it. Placeholders like [X%] need your real numbers.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    buttons
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(job.action.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .task(id: attempt) { await generate() }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 12) {
            Button("Try again") { attempt += 1 }
                .buttonStyle(.soft)
                .disabled(isWorking)
            if case .done(let text) = phase {
                Button("Use this") {
                    onUse(text)
                    dismiss()
                }
                .buttonStyle(.primary)
            }
        }
    }

    private var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    private func generate() async {
        phase = .working
        do {
            let result = try await OnDeviceAI.write(kind: kind, action: job.action,
                                                    text: job.original, context: job.context)
            phase = result.isEmpty ? .failed("The model returned nothing. Try again.") : .done(result)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
