import SwiftUI

/// The sign-in screen. Dark, with slow drifting colour behind a glass card.
struct SignInView: View {
    @ObservedObject private var account = AccountStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ZStack {
            AuroraBackground(animated: !reduceMotion)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    Spacer(minLength: 24)
                    logo
                    VStack(spacing: 10) {
                        Text("Your career, on every device")
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("Sign in to keep your profile and resumes safe, and get more free AI every day.")
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                    }
                    benefits
                    actions
                    Text("Signing in is optional. Without an account, everything stays on this device.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 12)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 18)
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.16), in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                .padding(16)
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { appeared = true } }
    }

    // MARK: Pieces

    private var logo: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.55, blue: 1.0), Color(red: 0.62, green: 0.38, blue: 0.95)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 92, height: 92)
                .shadow(color: Color(red: 0.45, green: 0.4, blue: 1.0).opacity(0.55), radius: 28, y: 12)
            Image(systemName: "doc.text.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.white)
            Image(systemName: "sparkles")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .offset(x: 30, y: -30)
        }
        .accessibilityHidden(true)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 16) {
            BenefitRow(symbol: "icloud.and.arrow.up", title: "Back up and sync",
                       text: "Your career profile and resumes follow you to a new phone.")
            BenefitRow(symbol: "sparkles", title: "More free AI",
                       text: "Signed-in accounts get a bigger daily allowance.")
            BenefitRow(symbol: "lock.shield", title: "Yours alone",
                       text: "We never sell your data, and you can delete your account any time.")
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.16), lineWidth: 1))
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                Task { await account.signInWithGoogle() }
            } label: {
                HStack(spacing: 12) {
                    if account.isWorking {
                        ProgressView().tint(.black)
                    } else {
                        GoogleMark()
                    }
                    Text(account.isWorking ? "Signing in…" : "Continue with Google")
                        .font(.headline)
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
            }
            .disabled(account.isWorking || !account.canSignIn)
            .opacity(account.canSignIn ? 1 : 0.55)
            .accessibilityIdentifier("sign-in-google")

            if !account.canSignIn {
                Text("Sign-in isn't set up in this build yet.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
            if let message = account.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color(red: 1.0, green: 0.6, blue: 0.6))
                    .multilineTextAlignment(.center)
            }

            Button("Maybe later") { dismiss() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(minHeight: 44)
        }
    }
}

private struct BenefitRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(.white.opacity(0.72))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A simple four colour "G". Swap in Google's official asset before you ship.
private struct GoogleMark: View {
    var body: some View {
        Text("G")
            .font(.system(size: 22, weight: .heavy, design: .rounded))
            .foregroundStyle(AngularGradient(
                colors: [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.2, green: 0.66, blue: 0.33),
                         Color(red: 0.98, green: 0.74, blue: 0.02), Color(red: 0.92, green: 0.26, blue: 0.21),
                         Color(red: 0.26, green: 0.52, blue: 0.96)],
                center: .center))
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
    }
}

/// Soft blurred colour that drifts slowly.
struct AuroraBackground: View {
    var animated = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                ZStack {
                    LinearGradient(colors: [Color(red: 0.04, green: 0.05, blue: 0.14), Color(red: 0.08, green: 0.06, blue: 0.2)],
                                   startPoint: .top, endPoint: .bottom)
                    blob(Color(red: 0.25, green: 0.4, blue: 1.0), size: w * 0.9,
                         x: w * (0.25 + 0.08 * sin(t / 6)), y: h * (0.18 + 0.05 * cos(t / 7)))
                    blob(Color(red: 0.62, green: 0.3, blue: 0.95), size: w * 0.8,
                         x: w * (0.8 + 0.07 * cos(t / 5)), y: h * (0.42 + 0.06 * sin(t / 8)))
                    blob(Color(red: 0.1, green: 0.7, blue: 0.75), size: w * 0.75,
                         x: w * (0.3 + 0.09 * sin(t / 9)), y: h * (0.85 + 0.04 * cos(t / 6)))
                }
            }
        }
    }

    private func blob(_ color: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(color.opacity(0.55))
            .frame(width: size, height: size)
            .blur(radius: 70)
            .position(x: x, y: y)
    }
}
