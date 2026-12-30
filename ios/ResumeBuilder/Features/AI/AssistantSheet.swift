import SwiftUI
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Entry point. Shows the chat on supported devices and a short explanation elsewhere.
struct AssistantSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let resume: Resume

    var body: some View {
        NavigationStack {
            content
                .background(Color.appBackground.ignoresSafeArea())
                .navigationTitle("Assistant")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var content: some View {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), OnDeviceAI.deviceAvailable {
            AssistantChat(resume: resume, context: context)
        } else {
            unavailable
        }
        #else
        unavailable
        #endif
    }

    private var unavailable: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(Color.appAccent)
            Text("Assistant isn't available").font(.headline)
            Text("The assistant changes your resume directly, so it needs Apple's on-device model. Writing help, voice input and cover letters also work with a free cloud key in AI settings.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if case .unavailable(let why) = OnDeviceAI.deviceStatus {
                Text(why).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if canImport(FoundationModels)

@available(iOS 26.0, *)
private struct ChatMessage: Identifiable {
    enum Role { case user, assistant, system }
    let id = UUID()
    let role: Role
    var text: String
}

@available(iOS 26.0, *)
@MainActor
private struct AssistantChat: View {
    let resume: Resume
    let context: ModelContext

    @State private var actions: AssistantActions
    @State private var session: LanguageModelSession
    @State private var messages: [ChatMessage] = [
        ChatMessage(role: .assistant, text: "Tell me what to change. I can switch templates, change the accent color, adjust text size and margins, edit your profile fields, rewrite the summary, and hide sections. Every change can be undone.")
    ]
    @State private var input = ""
    @State private var isWorking = false
    @State private var changeCount = 0
    @FocusState private var focused: Bool

    private let suggestions = [
        "Make the accent color teal",
        "Switch to the Sidebar template",
        "Use A4 paper",
        "Make the text a bit bigger",
        "Hide the projects section"
    ]

    init(resume: Resume, context: ModelContext) {
        self.resume = resume
        self.context = context
        let actions = AssistantActions(resume: resume, context: context)
        _actions = State(initialValue: actions)
        let instructions = """
        You are the assistant inside a resume builder app. Make the changes the user asks for by calling the tools. \
        Do not describe changes you did not make with a tool. If a tool reports a problem, tell the user plainly. \
        Never invent facts for the user's resume. Keep replies to one or two short sentences.
        """
        _session = State(initialValue: LanguageModelSession(
            tools: [
                SetAccentColorTool(actions: actions),
                SetTemplateTool(actions: actions),
                SetLayoutTool(actions: actions),
                SetGradientTool(actions: actions),
                SetProfileFieldTool(actions: actions),
                SetSummaryTool(actions: actions),
                SetSectionVisibilityTool(actions: actions)
            ],
            instructions: instructions
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(messages) { message in
                            bubble(message).id(message.id)
                        }
                        if isWorking {
                            HStack(spacing: 8) { ProgressView(); Text("Working on your device…").font(.footnote).foregroundStyle(.secondary) }
                        }
                        if messages.count == 1 { suggestionChips }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            if changeCount > 0 { undoBar }
            inputBar
        }
    }

    // MARK: Pieces

    private func bubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            Text(message.text)
                .font(.body)
                .padding(12)
                .foregroundStyle(message.role == .user ? Color.white : Color.primary)
                .background(
                    message.role == .user ? Color.appAccent : (message.role == .system ? Color.green.opacity(0.15) : Color.appCard),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
            if message.role != .user { Spacer(minLength: 40) }
        }
    }

    private var suggestionChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(suggestions, id: \.self) { s in
                Button(s) { send(s) }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.appAccent.opacity(0.12), in: Capsule())
            }
        }
    }

    private var undoBar: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text("\(changeCount) change\(changeCount == 1 ? "" : "s") applied").font(.footnote)
            Spacer()
            Button("Undo last") {
                actions.undoLast()
                changeCount = actions.changes.count
                messages.append(ChatMessage(role: .system, text: "Undid the last change."))
            }
            Button("Undo all") {
                actions.undoAll()
                changeCount = 0
                messages.append(ChatMessage(role: .system, text: "Undid all changes."))
            }
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Ask for a change", text: $input, axis: .vertical)
                .lineLimit(1...3)
                .focused($focused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .submitLabel(.send)
                .onSubmit { send(input) }
            Button {
                send(input)
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(isWorking || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(12)
        .background(.bar)
    }

    // MARK: Sending

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isWorking else { return }
        input = ""
        focused = false
        messages.append(ChatMessage(role: .user, text: trimmed))
        isWorking = true

        let prompt = "\(actions.stateDescription)\n\nUser request: \(trimmed)"
        Task {
            do {
                let response = try await session.respond(to: prompt)
                let reply = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                messages.append(ChatMessage(role: .assistant, text: reply.isEmpty ? "Done." : reply))
            } catch {
                print("Assistant error: \(error)")
                messages.append(ChatMessage(role: .assistant, text: "I couldn't do that one. Try rephrasing it, or make the change by hand.\n\nDetails: \(error.localizedDescription)"))
            }
            changeCount = actions.changes.count
            isWorking = false
        }
    }
}

#endif
