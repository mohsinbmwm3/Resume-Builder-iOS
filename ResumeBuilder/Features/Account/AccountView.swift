import SwiftUI

/// What you see after signing in.
struct AccountView: View {
    @ObservedObject private var account = AccountStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        List {
            if let user = account.user {
                Section {
                    HStack(spacing: 14) {
                        Text(user.initials)
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(LinearGradient(colors: [Color.appAccent, Color.purple],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.displayName).font(.headline)
                            if !user.email.isEmpty, user.email != user.displayName {
                                Text(user.email).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Label("Signed in with Google", systemImage: "checkmark.seal.fill")
                                .font(.caption).foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let usage = account.usage {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Free AI today")
                                Spacer()
                                Text("\(usage.used) of \(usage.limit)").monospacedDigit().foregroundStyle(.secondary)
                            }
                            ProgressView(value: Double(min(usage.used, max(usage.limit, 1))), total: Double(max(usage.limit, 1)))
                                .tint(Color.appAccent)
                        }
                        HStack {
                            Text("All time")
                            Spacer()
                            Text("\(usage.lifetime) \(usage.lifetime == 1 ? "use" : "uses")")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("AI usage")
                    } footer: {
                        Text("Your daily allowance resets at midnight UTC.")
                    }
                }

                Section {
                    Button("Sign out") {
                        Task { await account.signOut(); dismiss() }
                    }
                    Button("Delete account…", role: .destructive) { confirmDelete = true }
                } footer: {
                    Text("Signing out keeps everything on this device. Deleting your account removes what we store on our server.")
                }
            }

            if let message = account.errorMessage {
                Section { Text(message).font(.footnote).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .task { await account.refreshProfile() }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                Task { if await account.deleteAccount() { dismiss() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes your account and everything we store for it on our server. Resumes and your career profile on this device are not deleted. This can't be undone.")
        }
        .disabled(account.isWorking)
    }
}

/// Shows the sign-in screen, or the account once signed in.
struct AccountSheet: View {
    @ObservedObject private var account = AccountStore.shared

    var body: some View {
        if account.isSignedIn {
            NavigationStack { AccountView() }
        } else {
            SignInView()
        }
    }
}
