import XCTest
@testable import ResumeBuilder

final class AccountTests: XCTestCase {

    func testUserNameAndInitials() {
        let full = AccountStore.User(id: "1", email: "sam@example.com", name: "Sam Rivera")
        XCTAssertEqual(full.displayName, "Sam Rivera")
        XCTAssertEqual(full.initials, "SR")

        let emailOnly = AccountStore.User(id: "2", email: "sam@example.com", name: "")
        XCTAssertEqual(emailOnly.displayName, "sam@example.com")
        XCTAssertEqual(emailOnly.initials, "S")

        let empty = AccountStore.User(id: "3", email: "", name: "")
        XCTAssertEqual(empty.displayName, "Your account")
    }

    func testGoogleSignInIsOffWithoutAClientID() {
        // The unit test bundle has no GOOGLE_CLIENT_ID, so the button must stay disabled rather than crash.
        XCTAssertFalse(GoogleSignIn.isConfigured)
    }
}
