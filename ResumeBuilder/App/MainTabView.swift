import SwiftUI

/// The app's home: resumes, cover letters and the job tracker.
struct MainTabView: View {
    var body: some View {
        TabView {
            RootView()
                .tabItem { Label("Resumes", systemImage: "doc.text") }
            CoverLettersView()
                .tabItem { Label("Cover letters", systemImage: "envelope") }
            ApplicationsView()
                .tabItem { Label("Applications", systemImage: "briefcase") }
        }
    }
}
