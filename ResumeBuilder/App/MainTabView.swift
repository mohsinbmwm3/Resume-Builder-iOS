import SwiftUI
import SwiftData

/// The app's home: resumes, cover letters and the job tracker.
struct MainTabView: View {
    /// False until the first-run tour has been finished or skipped.
    @AppStorage("onboarding.completed") private var tourDone = false
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var sync = SyncEngine.shared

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
        // After a sync deletes or restructures something, rebuild so no screen points at a removed item.
        .id(sync.contentRevision)
        .task { SyncEngine.shared.attach(modelContext) }
        .fullScreenCover(isPresented: Binding(get: { !tourDone }, set: { if !$0 { tourDone = true } })) {
            OnboardingView { tourDone = true }
        }
    }
}
