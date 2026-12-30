import SwiftUI
import StoreKit

/// Where a support sheet opens.
enum SupportSheet: String, Identifiable {
    /// The "Enjoying Resume Builder?" check-in, shown at a good moment.
    case ask
    /// Straight to rating, from the menu.
    case rate
    /// Straight to the feedback form, from the menu.
    case feedback

    var id: String { rawValue }
}

/// Asks how the app is going. Happy people are pointed to a rating. Others can tell us what is wrong,
/// which is more useful to everyone than a one-star review.
struct ReviewPromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL

    private enum Step { case ask, rate, feedback, thanks }

    @State private var step: Step
    @State private var kind = "Idea"
    @State private var message = ""
    @State private var showMailProblem = false
    private let kinds = ["Idea", "Problem", "Other"]

    init(start: SupportSheet) {
        switch start {
        case .ask: _step = State(initialValue: .ask)
        case .rate: _step = State(initialValue: .rate)
        case .feedback: _step = State(initialValue: .feedback)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .ask: askView
                case .rate: rateView
                case .feedback: feedbackView
                case .thanks: thanksView
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appBackground.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } }
            }
        }
        .presentationDetents(step == .feedback ? [.large] : [.medium, .large])
        .onAppear {
            // Counts as asked as soon as it is shown, so it waits before coming back.
            if step == .ask { ReviewPrompter.markAsked() }
        }
    }

    // MARK: Steps

    private var askView: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 48)).foregroundStyle(Color.appAccent)
            Text("Enjoying Resume Builder?").font(.title2.bold())
            Text("It takes a minute and helps us a lot. Tell us honestly how it's going.")
                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Button("Yes, I like it") { step = .rate }.buttonStyle(.primary)
            Button("Not really") { step = .feedback }.buttonStyle(.soft)
            Button("Not now") { dismiss() }.font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var rateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.fill")
                .font(.system(size: 48)).foregroundStyle(.yellow)
            Text("Thank you!").font(.title2.bold())
            Text("A rating helps other job seekers find a free resume builder.")
                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Button("Rate on the App Store") {
                if let url = AppInfo.writeReviewURL {
                    openURL(url)
                } else {
                    requestReview()
                }
                dismiss()
            }
            .buttonStyle(.primary)
            Button("Send feedback instead") { step = .feedback }.buttonStyle(.soft)
            Button("Maybe later") { dismiss() }.font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var feedbackView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What could be better?").font(.title2.bold())
            Picker("Type", selection: $kind) {
                ForEach(kinds, id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)

            TextEditor(text: $message)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 160)
                .background(Color.appField, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if message.isEmpty {
                        Text("Tell us what happened or what you'd like to see")
                            .foregroundStyle(.tertiary).padding(16).allowsHitTesting(false)
                    }
                }

            Text(AppInfo.feedbackEmail.isEmpty
                 ? "This build has no feedback address set, so your message is copied instead."
                 : "Opens your email app with this message ready to send. We add your app version and phone model, nothing else. You can edit everything first.")
                .font(.footnote).foregroundStyle(.secondary)

            Button(AppInfo.feedbackEmail.isEmpty ? "Copy message" : "Write email") { send() }
                .buttonStyle(.primary)
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Couldn't open email", isPresented: $showMailProblem) {
            Button("Copy message") { UIPasteboard.general.string = fullText; step = .thanks }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("No email app is set up on this phone. You can copy your message instead.")
        }
    }

    private var thanksView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48)).foregroundStyle(.green)
            Text("Thanks for telling us").font(.title2.bold())
            Text("Every message is read and shapes what we build next.")
                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Button("Done") { dismiss() }.buttonStyle(.primary)
        }
    }

    // MARK: Sending

    private var fullText: String { "\(message)\n\n---\n\(AppInfo.deviceSummary)" }

    private func send() {
        guard let url = AppInfo.feedbackMailURL(kind: kind, message: message) else {
            UIPasteboard.general.string = fullText
            step = .thanks
            return
        }
        openURL(url) { accepted in
            if accepted { step = .thanks } else { showMailProblem = true }
        }
    }
}

/// Presents the tour and the support sheets, and checks at a calm moment whether to ask for a rating.
/// Kept as a modifier so the library screen's body stays easy for the compiler.
struct SupportPresentations: ViewModifier {
    @Binding var support: SupportSheet?
    @Binding var showTour: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: $support) { ReviewPromptSheet(start: $0) }
            .fullScreenCover(isPresented: $showTour) {
                OnboardingView { showTour = false }
            }
            .task {
                // Wait a moment so it never appears on top of what the person just did.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if support == nil, !showTour, ReviewPrompter.shouldAsk() { support = .ask }
            }
    }
}
