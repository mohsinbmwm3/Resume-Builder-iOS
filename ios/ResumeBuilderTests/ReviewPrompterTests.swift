import XCTest
@testable import ResumeBuilder

final class ReviewPrompterTests: XCTestCase {
    private var defaults: UserDefaults!
    private let day: TimeInterval = 86_400

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "ReviewPrompterTests")!
        defaults.removePersistentDomain(forName: "ReviewPrompterTests")
    }

    private func ready(now: Date) {
        defaults.set(true, forKey: "onboarding.completed")
        ReviewPrompter.registerLaunch(defaults: defaults, now: now.addingTimeInterval(-3 * day))
        for _ in 0..<ReviewPrompter.momentsNeeded { ReviewPrompter.recordHappyMoment(defaults: defaults) }
    }

    func testAsksWhenEverythingIsMet() {
        let now = Date()
        ready(now: now)
        XCTAssertTrue(ReviewPrompter.shouldAsk(defaults: defaults, now: now))
    }

    func testWaitsForTourMomentsAndTime() {
        let now = Date()
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now))

        ready(now: now)
        defaults.set(false, forKey: "onboarding.completed")
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now))

        defaults.set(true, forKey: "onboarding.completed")
        defaults.set(1, forKey: "review.moments")
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now))

        defaults.set(5, forKey: "review.moments")
        defaults.set(now.addingTimeInterval(-day), forKey: "review.firstLaunch")
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now))
    }

    func testDoesNotAskAgainSoon() {
        let now = Date()
        ready(now: now)
        ReviewPrompter.markAsked(defaults: defaults, now: now)
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now.addingTimeInterval(30 * day)))
        XCTAssertTrue(ReviewPrompter.shouldAsk(defaults: defaults, now: now.addingTimeInterval(91 * day)))
    }

    func testStopsAfterThreeAsks() {
        let now = Date()
        ready(now: now)
        for i in 0..<ReviewPrompter.maxAsks {
            ReviewPrompter.markAsked(defaults: defaults, now: now.addingTimeInterval(Double(i) * 100 * day))
        }
        XCTAssertFalse(ReviewPrompter.shouldAsk(defaults: defaults, now: now.addingTimeInterval(1000 * day)))
    }

    func testFeedbackMailIsBuiltOnlyWhenAnAddressIsSet() {
        // The test bundle has no FeedbackEmail, so there is nothing to send to.
        if AppInfo.feedbackEmail.isEmpty {
            XCTAssertNil(AppInfo.feedbackMailURL(kind: "Idea", message: "Hi"))
        } else {
            XCTAssertEqual(AppInfo.feedbackMailURL(kind: "Idea", message: "Hi")?.scheme, "mailto")
        }
        XCTAssertNil(AppInfo.writeReviewURL)   // no App Store ID in this build yet
    }
}
