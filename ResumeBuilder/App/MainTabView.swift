import SwiftUI
import SwiftData

/// The app's home: resumes, cover letters and the job tracker.
struct MainTabView: View {
    /// False until the first-run tour has been finished or skipped.
    @AppStorage("onboarding.completed") private var tourDone = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var account = AccountStore.shared

    var body: some View {
        TabView {
            RootView()
                .tabItem { Label("Resumes", systemImage: "doc.text") }
            CareerView()
                .tabItem { Label("Career", systemImage: "person.text.rectangle") }
            CoverLettersView()
                .tabItem { Label("Cover letters", systemImage: "envelope") }
            ApplicationsView()
                .tabItem { Label("Applications", systemImage: "briefcase") }
        }
        .task {
            SyncEngine.shared.attach(modelContext)
            await SyncEngine.shared.syncNow()
        }
        // While the app is open, check for changes from other devices every 45 seconds.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard !Task.isCancelled else { return }
                if account.isSignedIn { await SyncEngine.shared.syncNow() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { SyncEngine.shared.syncSoon(after: 1) }
        }
        .onChange(of: account.user?.id) { _, id in
            if id != nil { Task { await SyncEngine.shared.syncNow() } }
        }
        .fullScreenCover(isPresented: Binding(get: { !tourDone }, set: { if !$0 { tourDone = true } })) {
            OnboardingView { tourDone = true }
        }
    }
}
