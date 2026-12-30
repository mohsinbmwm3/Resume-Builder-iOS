import SwiftUI

/// A mic button that opens the voice sheet. `onUse` receives the finished lines.
struct VoiceButton: View {
    enum Style { case icon, labeled(String) }

    let target: SpeechTarget
    var style: Style = .icon
    /// Extra detail for the AI, such as the job title and company. Called when processing starts.
    let context: () -> String
    let onUse: ([String]) -> Void

    @State private var showSheet = false

    var body: some View {
        Button { showSheet = true } label: {
            switch style {
            case .icon:
                Image(systemName: "mic.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 32, height: 32)
            case .labeled(let title):
                Label(title, systemImage: "mic.fill")
                    .font(.subheadline)
            }
        }
        .buttonStyle(.borderless)
        .tint(Color.appAccent)
        .accessibilityLabel("Speak instead of typing")
        .sheet(isPresented: $showSheet) {
            VoiceInputSheet(target: target, context: context(), onUse: onUse)
        }
    }
}

/// Record, review, and use. The text is editable before it's added to the resume.
struct VoiceInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let target: SpeechTarget
    let context: String
    let onUse: ([String]) -> Void

    @StateObject private var dictation = SpeechDictation()

    private enum Phase { case recording, processing, review }
    @State private var phase: Phase = .recording
    @State private var resultText = ""
    @State private var usedAI = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    switch phase {
                    case .recording: recordingView
                    case .processing: processingView
                    case .review: reviewView
                    }
                }
                .padding(16)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dictation.reset(); dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onDisappear { dictation.reset() }
    }

    private var title: String {
        switch target {
        case .bullets: return "Describe what you did"
        case .summary: return "Tell me about yourself"
        case .title: return "Say your job title"
        }
    }

    private var prompt: String {
        switch target {
        case .bullets: return "Talk about this role in your own words. For example: what you built, who it helped, and any numbers you remember."
        case .summary: return "Say a few sentences about your experience and what you're looking for."
        case .title: return "Say the job title, for example \"senior iOS engineer\"."
        }
    }

    // MARK: Recording

    private var recordingView: some View {
        VStack(spacing: 18) {
            Text(prompt)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await toggle() }
            } label: {
                Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 88, height: 88)
                    .background(dictation.isListening ? Color.red : Color.appAccent, in: Circle())
                    .overlay(
                        Circle()
                            .stroke((dictation.isListening ? Color.red : Color.appAccent).opacity(0.3), lineWidth: 8)
                            .scaleEffect(dictation.isListening ? 1.2 : 1)
                            .animation(dictation.isListening ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default,
                                       value: dictation.isListening)
                    )
            }
            .accessibilityLabel(dictation.isListening ? "Stop recording" : "Start recording")

            Text(dictation.isListening ? "Listening… tap to stop" : "Tap to start")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if !dictation.transcript.isEmpty {
                CardSection(title: "What I heard", symbol: "waveform") {
                    Text(dictation.transcript).font(.body)
                }
            }

            stateMessage

            if !dictation.isListening, !dictation.transcript.isEmpty {
                Button("Continue") { Task { await process() } }
                    .buttonStyle(.primary)
            }

            Text(dictation.isOnDevice
                 ? "Speech is recognized on your device."
                 : "This device may send audio to Apple to recognize speech.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var stateMessage: some View {
        switch dictation.state {
        case .denied(let message):
            VStack(spacing: 8) {
                Label(message, systemImage: "lock.fill").font(.subheadline).foregroundStyle(.orange)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.soft)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange)
        default:
            EmptyView()
        }
    }

    private func toggle() async {
        if dictation.isListening {
            dictation.stop()
        } else {
            await dictation.start()
        }
    }

    // MARK: Processing and review

    private var processingView: some View {
        CardSection(title: "Writing it up", symbol: "sparkles") {
            HStack(spacing: 12) {
                ProgressView()
                Text(OnDeviceAI.isAvailable ? "Turning your words into resume text…" : "Cleaning up your words…")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var reviewView: some View {
        VStack(spacing: 16) {
            CardSection(title: target == .bullets ? "Bullet points" : "Result", symbol: usedAI ? "sparkles" : "text.quote") {
                TextEditor(text: $resultText)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: target == .title ? 60 : 140)
                    .padding(8)
                    .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button("Record again") {
                    dictation.reset()
                    phase = .recording
                }
                .buttonStyle(.soft)
                Button("Use this") {
                    let lines = resultText.components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    if !lines.isEmpty { onUse(lines) }
                    dismiss()
                }
                .buttonStyle(.primary)
                .disabled(resultText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var footnote: String {
        let base = target == .bullets ? "One bullet per line. Edit anything before you use it." : "Edit anything before you use it."
        return usedAI ? base + " Check that numbers and facts are right." : base + " AI wasn't available, so I only tidied the wording."
    }

    private func process() async {
        phase = .processing
        let outcome = await OnDeviceAI.structure(speech: dictation.transcript, target: target, context: context)
        resultText = outcome.lines.joined(separator: "\n")
        usedAI = outcome.usedAI
        phase = .review
    }
}
