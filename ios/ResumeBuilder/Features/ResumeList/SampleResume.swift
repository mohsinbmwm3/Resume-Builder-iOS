import Foundation

/// Builds ready-to-insert resumes. The models are returned un-inserted; the caller adds them to a context.
enum SampleResume {

    /// Built once. Used to preview templates when the user's own resume is still empty.
    static let previewDocument: ResumeDocument = ResumeDocument(resume: SampleResume.make())

    static func make() -> Resume {
        let summary = ItemModel(
            headline: "Lead Mobile Engineer with 9+ years architecting secure, high-performance apps across productivity, fintech, and health. Ships user-facing features end to end, partners tightly with product, and keeps quality and observability top of mind. Comfortable leading teams through ambiguous roadmaps and mentoring engineers across platforms."
        )

        let mobile = ItemModel(
            headline: "Mobile development",
            bullets: [
                "iOS: Swift, SwiftUI, Objective-C, Combine, Core Data, SiriKit, AVFoundation, MapKit, Core ML",
                "Flutter: Dart, Bloc, Provider, Cupertino and Material libraries",
                "Android: Kotlin, Jetpack, Compose, Retrofit",
                "Architecture: MVVM, Clean Architecture, modularization"
            ]
        )
        let backend = ItemModel(
            headline: "Backend and microservices",
            bullets: ["Spring Boot, Spring Batch, RESTful APIs, GraphQL, Docker, Java"]
        )
        let cicd = ItemModel(
            headline: "CI/CD and observability",
            bullets: [
                "Jenkins, GitHub Actions, Fastlane, Docker, XCTest, Appium, Firebase",
                "Certified ScrumMaster (CSM) • AWS Solutions Architect training"
            ]
        )
        let security = ItemModel(
            headline: "Security and compliance",
            bullets: ["GDPR, OAuth2, PCI-DSS, SOC2"]
        )

        let experience = ItemModel(
            headline: "Nova Apps",
            subheadline: "Lead iOS engineer",
            startDate: Date(timeIntervalSince1970: 1640995200), // Jan 1, 2022. No end date reads as "Present".
            endDate: nil,
            bullets: [
                "Lead a multi-platform squad delivering quarterly releases of the Nova productivity suite, improving mobile MAU by 18% and sustaining 99% crash-free sessions.",
                "Own full-stack delivery across SwiftUI, Kotlin, and Spring Boot services, coordinating requirements with design, QA, and platform guilds.",
                "Designed secure sync APIs for file collaboration and permissions, partnering with infra teams to roll out zero-downtime migrations.",
                "Built an offline-first sync engine (Core Data + background tasks) that reduced failed writes in low-connectivity regions by 40%.",
                "Piloted on-device ML document tagging, compressing the model to under 40 MB while keeping inference latency below 50 ms."
            ],
            location: "Austin, TX"
        )

        let earlier = ItemModel(
            headline: "Pixel Harbor Studios",
            subheadline: "iOS engineer",
            startDate: Date(timeIntervalSince1970: 1396310400), // Apr 1, 2014
            endDate: Date(timeIntervalSince1970: 1640995200),   // Jan 1, 2022
            bullets: [
                "Shipped 14 releases of a consumer photo app with more than 2 million downloads and a 4.7 App Store rating.",
                "Moved the codebase from Objective-C to Swift module by module, cutting build times by 35%.",
                "Mentored 6 junior engineers and ran the team's code review practice."
            ],
            location: "Austin, TX"
        )

        let education = ItemModel(
            headline: "State University",
            subheadline: "B.S., Computer Science",
            startDate: Date(timeIntervalSince1970: 1280620800), // Aug 1, 2010
            endDate: Date(timeIntervalSince1970: 1398902400),   // May 1, 2014
            location: "Austin, TX"
        )

        let sections = [
            SectionModel(kind: .summary, title: "Summary", items: [summary]),
            SectionModel(kind: .skills, title: "Skills", items: [mobile, backend, cicd, security]),
            SectionModel(kind: .experience, title: "Experience", items: [experience, earlier]),
            SectionModel(kind: .education, title: "Education", items: [education])
        ]

        let person = Person(
            fullName: "Jordan Rivera",
            headline: "Lead Mobile Engineer",
            email: "jordan.rivera@example.com",
            phone: "+1 (512) 555-0109",
            location: "Austin, TX",
            links: [
                LinkItem(label: "Portfolio", url: "https://portfolio.example.com"),
                LinkItem(label: "GitHub", url: "https://github.example.com/jordan-rivera")
            ]
        )

        let resume = Resume(title: "Software engineer sample", person: person, sections: sections,
                            theme: ThemeModel.default, layoutMode: .structured)
        resume.photoData = PhotoImport.placeholderPortrait()
        resume.renumber()
        return resume
    }

    static func blank() -> Resume {
        let sections = [
            SectionModel(kind: .summary, title: "Summary", items: [ItemModel(headline: "")]),
            SectionModel(kind: .experience, title: "Experience", items: [ItemModel(headline: "")]),
            SectionModel(kind: .education, title: "Education", items: [ItemModel(headline: "")]),
            SectionModel(kind: .skills, title: "Skills", items: [ItemModel(headline: "")])
        ]

        let person = Person(fullName: "Your name", headline: "Your title", email: "", phone: "", location: "", links: [])

        let resume = Resume(title: "Untitled resume", person: person, sections: sections,
                            theme: ThemeModel.default, layoutMode: .structured)
        resume.renumber()
        return resume
    }
}
