import SwiftUI
import SwiftData

@main
struct ResumeBuilderApp: App {
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw: String = AppearanceMode.system.rawValue

    private let container: ModelContainer
    /// Set when the saved library could not be opened and a temporary in-memory one is used instead.
    private let storeFailed: Bool

    init() {
        ExportFiles.purgeOld()
        ReviewPrompter.registerLaunch()
        // UI tests start past the first-run tour.
        if CommandLine.arguments.contains("UI-TESTING") {
            UserDefaults.standard.set(true, forKey: "onboarding.completed")
        }
        let schema = Schema([Resume.self, SectionModel.self, ItemModel.self, ThemeModel.self,
                             CoverLetter.self, JobApplication.self,
                             CareerProfile.self, CareerItem.self, Achievement.self, CareerSkill.self])
        do {
            container = try ModelContainer(for: schema)
            storeFailed = false
        } catch {
            // Never crash on launch and never delete the user's data: fall back to a
            // temporary store so the app still opens, and tell the user.
            let memory = ModelConfiguration(isStoredInMemoryOnly: true)
            do {
                container = try ModelContainer(for: schema, configurations: memory)
            } catch {
                fatalError("Unable to create any data store: \(error)")
            }
            storeFailed = true
        }
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .tint(Color.appAccent)
                .preferredColorScheme((AppearanceMode(rawValue: appearanceRaw) ?? .system).colorScheme)
                .alert("Couldn't open your saved resumes", isPresented: .constant(storeFailed)) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Your data is untouched, but changes made in this session won't be saved. Restart the app, or update it if the problem continues.")
                }
        }
        .modelContainer(container)
    }
}
