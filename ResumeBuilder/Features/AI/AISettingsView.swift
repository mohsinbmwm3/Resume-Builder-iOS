import SwiftUI

/// Choose how AI works: Apple's on-device model, a free cloud model with your own key, or both.
struct AISettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var mode = AISettings.mode
    @State private var provider = AISettings.provider
    @State private var key = ""
    @State private var model = ""
    @State private var testState: TestState = .idle
    @State private var serverUsage = AIUsage.server
    @State private var onDeviceToday = AIUsage.todayOnDevice
    @State private var cloudToday = AIUsage.todayCloud
    @State private var lifetime = AIUsage.lifetime

    private enum TestState: Equatable {
        case idle, testing, ok, failed(String)
    }

    var body: some View {
        NavigationStack {
            Form {
                usageSection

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
            .onAppear {
                load()
                reloadUsage()
            }
            .task { await refreshServerUsage() }
            .onChange(of: provider) { _, _ in load() }
        }
    }

    // MARK: Usage

    private var usesHostedAI: Bool { provider == .hosted && HostedAI.isConfigured && mode != .onDeviceOnly }

    private var usageSection: some View {
        Section {
            if usesHostedAI {
                hostedMeter
            }
            if OnDeviceAI.deviceAvailable && mode != .cloudOnly {
                HStack {
                    Label("On-device AI", systemImage: "iphone")
                    Spacer()
                    Text("No limit").foregroundStyle(.secondary)
                }
            }
            LabeledContent("Used today on this phone", value: "\(onDeviceToday + cloudToday)")
            LabeledContent("Used in total", value: "\(lifetime)")
        } header: {
            Text("Your AI use")
        } footer: {
            Text("Counts stay on this phone. The free cloud allowance is shared fairly: each phone gets a daily amount, and a request that gets no answer isn't counted.")
        }
    }

    @ViewBuilder
    private var hostedMeter: some View {
        if let usage = serverUsage {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Free cloud AI today").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(usage.remaining) of \(usage.limit) left")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(meterColor(usage))
                }
                ProgressView(value: Double(usage.limit - usage.remaining), total: Double(max(usage.limit, 1)))
                    .tint(meterColor(usage))
                Text(meterMessage(usage))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } else {
            HStack {
                Text("Free cloud AI today")
                Spacer()
                ProgressView()
            }
        }
    }

    private func meterColor(_ usage: ServerUsage) -> Color {
        if usage.isExhausted { return .red }
        if usage.isLow { return .orange }
        return Color.appAccent
    }

    private func meterMessage(_ usage: ServerUsage) -> String {
        let reset = usage.resetsAt.formatted(date: .omitted, time: .shortened)
        if usage.isExhausted {
            let fallback = OnDeviceAI.deviceAvailable
                ? "On-device AI still works."
                : "You can add your own free key below to keep going."
            return "You've used today's free cloud AI. It refills at \(reset). \(fallback)"
        }
        if usage.isLow {
            return "Running low: \(usage.remaining) left. It refills at \(reset)."
        }
        if usage.used == 0 {
            return "Your full daily allowance is ready. It refills at \(reset)."
        }
        return "Refills at \(reset)."
    }

    private func reloadUsage() {
        serverUsage = AIUsage.server
        onDeviceToday = AIUsage.todayOnDevice
        cloudToday = AIUsage.todayCloud
        lifetime = AIUsage.lifetime
    }

    private func refreshServerUsage() async {
        guard HostedAI.isConfigured else { return }
        if let fresh = await HostedAI.refreshUsage() { serverUsage = fresh }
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
            reloadUsage()
        } catch {
            testState = .failed(error.localizedDescription)
            reloadUsage()
        }
    }
}
