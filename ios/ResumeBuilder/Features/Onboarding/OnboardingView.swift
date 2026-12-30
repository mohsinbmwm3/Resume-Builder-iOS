import SwiftUI

/// The first-run tour. Also reachable later from the ⋯ menu.
struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0

    private let pages = OnboardingPage.all
    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if !isLast {
                    Button("Skip", action: onFinish)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 20)
                }
            }
            .frame(height: 48)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    OnboardingPageView(page: pages[index]).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if isLast {
                    onFinish()
                } else {
                    withAnimation { page += 1 }
                }
            } label: {
                Text(isLast ? "Get started" : "Next")
            }
            .buttonStyle(.primary)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .accessibilityIdentifier("onboarding-next")
        }
        .background(Color.appBackground.ignoresSafeArea())
    }
}

struct OnboardingPage {
    let symbol: String
    let title: String
    let text: String
    var points: [String] = []
    var showsMeter = false

    static let all: [OnboardingPage] = [
        OnboardingPage(
            symbol: "doc.text.fill",
            title: "A resume that gets read",
            text: "Pick a template, add your details and export a clean PDF. Free, with no account.",
            points: ["10 templates in color or black and white",
                     "Text-based PDFs that hiring software can read",
                     "Light and dark mode"]),
        OnboardingPage(
            symbol: "paintpalette.fill",
            title: "Make it yours",
            text: "Change the look without starting over.",
            points: ["Choose your accent color and gradient",
                     "Add a profile photo on templates that support one",
                     "Drag sections into any order",
                     "Switch to the free-form canvas to place things exactly where you want"]),
        OnboardingPage(
            symbol: "checkmark.seal.fill",
            title: "Check it before you send it",
            text: "See how well your resume fits a job.",
            points: ["Paste a job description to get an ATS check",
                     "Scan a printed resume to import it",
                     "Phone and email checks catch typos early"]),
        OnboardingPage(
            symbol: "sparkles",
            title: "Free AI that respects your privacy",
            text: "Get help with wording, turn spoken notes into bullets and draft cover letters.",
            points: ["On supported iPhones, AI runs on your phone with no limit, and your text never leaves it",
                     "On other phones, free cloud AI sends the text you're working on to our server and its AI providers",
                     "Cloud AI has a daily allowance. Open AI settings any time to see how much is left"],
            showsMeter: true),
        OnboardingPage(
            symbol: "briefcase.fill",
            title: "Everything for the job hunt",
            text: "Go from resume to offer in one place.",
            points: ["Write cover letters in your tone",
                     "Track applications, statuses and interviews",
                     "Back up all your resumes as a file you own"]),
        OnboardingPage(
            symbol: "party.popper.fill",
            title: "You're ready",
            text: "Create your first resume with the plus button. You can replay this tour from the ⋯ menu.")
    ]
}

private struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: page.symbol)
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(
                        LinearGradient(colors: [Color.appAccent, Color.appAccent.opacity(0.65)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.top, 12)
                    .accessibilityHidden(true)

                Text(page.title)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)

                Text(page.text)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if !page.points.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(page.points, id: \.self) { point in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.appAccent)
                                    .accessibilityHidden(true)
                                Text(point).font(.subheadline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.appField, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                if page.showsMeter {
                    SampleMeter()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

/// A picture of the usage meter shown in AI settings. The numbers are an example.
private struct SampleMeter: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Free cloud AI today").font(.subheadline.weight(.semibold))
                Spacer()
                Text("Example: 28 left").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: 12, total: 40).tint(Color.appAccent)
            Text("The meter turns orange when you're running low and tells you when it refills.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.appField, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
