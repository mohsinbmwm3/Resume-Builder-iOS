import SwiftUI

/// Choose how AI works: Apple's on-device model, a free cloud model with your own key, or both.
struct AISettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var mode = AISettings.mode
    @State private var provider = AISettings.provider
    @State private var key = ""
    @State private var model = ""
    @State private var testState: TestState = .idle

    private enum TestState: Equatable {
        case idle, testing, ok, failed(String)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Mode", selection: $mode) {
                        ForEach(AIMode.allCases) { Text($0.title).tag($0) }
                    }
                    Text(mode.detail).font(.footnote).foregroundStyle(.secondary)
                } header: { Text("How AI runs") }

                Section {
                    HStack {
                        Text("On-device (Apple)")
                        Spacer()
                        if OnDeviceAI.deviceAvailable {
                            Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Text("Not available").foregroundStyle(.secondary)
                        }
                    }
                    if case .unavailable(let why) = OnDeviceAI.deviceStatus {
                        Text(why).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: { Text("This device") }

                if mode != .onDeviceOnly {
                    cloudSection
                }

                Section {
                    Text("Cloud AI sends the text you are working on, such as a bullet, your summary or resume details for a cover letter, to the provider you pick. With your own key, the key is stored in the iOS Keychain on this phone. With the hosted option, the app's server forwards your text to its AI provider and keeps only anonymous usage counts, not your text. The app sends nothing to the cloud unless a cloud option is selected. Free tiers can use your text to improve their models, so check the provider's terms.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("Privacy") }
            }
            .navigationTitle("AI settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { save(); dismiss() } }
            }
            .onAppear(perform: load)
            .onChange(of: provider) { _, _ in load() }
        }
    }

    private var cloudSection: some View {
        Section {
            Picker("Provider", selection: $provider) {
                ForEach(CloudProvider.selectable) { Text($0.title).tag($0) }
            }
            if provider.usesKey {
                SecureField("API key", text: $key)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Model", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link(destination: provider.keyPage) {
                    Label("Get a free key from \(provider.title)", systemImage: "arrow.up.right.square")
                }
            } else {
                Text("No key needed. Free daily limits apply.").font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                Task { await test() }
            } label: {
                HStack {
                    Text("Test connection")
                    Spacer()
                    switch testState {
                    case .idle: EmptyView()
                    case .testing: ProgressView()
                    case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }
            .disabled((provider.usesKey && key.trimmingCharacters(in: .whitespaces).isEmpty) || testState == .testing)
            if case .failed(let message) = testState {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text("Free cloud AI") } footer: {
            Text(provider.usesKey
                 ? "Bring your own free key. Model names change over time, so edit the model if a provider retires one."
                 : "Requests go to this app's own server, which adds the key and limits use per device.")
        }
    }

    private func load() {
        if provider.usesKey {
            key = CloudAI.key(for: provider)
            model = AISettings.model(for: provider)
        }
        testState = .idle
    }

    private func save() {
        AISettings.mode = mode
        AISettings.provider = provider
        guard provider.usesKey else { return }
        CloudAI.setKey(key, for: provider)
        AISettings.setModel(model.isEmpty ? provider.defaultModel : model, for: provider)
    }

    private func test() async {
        save()
        testState = .testing
        do {
            _ = try await CloudAI.respond(instructions: "Reply with one word.", prompt: "Say OK.")
            testState = .ok
        } catch {
            testState = .failed(error.localizedDescription)
        }
    }
}
