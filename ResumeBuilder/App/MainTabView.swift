import SwiftUI

/// The app's home: resumes, cover letters and the job tracker.
struct MainTabView: View {
    /// False until the first-run tour has been finished or skipped.
    @AppStorage("onboarding.completed") private var tourDone = false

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
        .fullScreenCover(isPresented: Binding(get: { !tourDone }, set: { if !$0 { tourDone = true } })) {
            OnboardingView { tourDone = true }
        }
    }
}
