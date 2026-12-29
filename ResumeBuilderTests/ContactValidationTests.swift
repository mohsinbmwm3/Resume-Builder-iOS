import XCTest
@testable import ResumeBuilder

final class ContactValidationTests: XCTestCase {

    func testValidEmails() {
        for e in ["a@b.co", "first.last+tag@mail.example.com", " me@site.io "] {
            XCTAssertTrue(ContactValidation.isValidEmail(e), e)
        }
    }

    func testInvalidEmails() {
        for e in ["plain", "a@b", "@b.com", "a@@b.com", "a b@c.com", "a@b..com", "a@b.c"] {
            XCTAssertFalse(ContactValidation.isValidEmail(e), e)
        }
    }

    func testEmptyIsNotAnError() {
        XCTAssertNil(ContactValidation.emailError(""))
        XCTAssertNil(ContactValidation.phoneError("  "))
        XCTAssertNil(ContactValidation.urlError(""))
    }

    func testEmailSanitizeStripsWhitespace() {
        XCTAssertEqual(ContactValidation.sanitizeEmail(" a b@c.com\n"), "ab@c.com")
    }

    func testPhoneSanitize() {
        XCTAssertEqual(ContactValidation.sanitizePhone("+1 (415) 555-0100 ext"), "+1 (415) 555-0100 ")
        XCTAssertEqual(ContactValidation.sanitizePhone("12+34"), "1234")
        XCTAssertLessThanOrEqual(ContactValidation.sanitizePhone(String(repeating: "1", count: 60)).count, 24)
    }

    func testPhoneValidity() {
        XCTAssertTrue(ContactValidation.isValidPhone("+91 98765 43210"))
        XCTAssertTrue(ContactValidation.isValidPhone("(415) 555-0100"))
        XCTAssertFalse(ContactValidation.isValidPhone("12345"))
        XCTAssertFalse(ContactValidation.isValidPhone("1234567890123456"))
    }

    func testURLNormalization() {
        XCTAssertEqual(ContactValidation.normalizedURL("github.com/me")?.absoluteString, "https://github.com/me")
        XCTAssertEqual(ContactValidation.normalizedURL("http://example.com")?.scheme, "http")
        XCTAssertNil(ContactValidation.normalizedURL("not a url"))
        XCTAssertNil(ContactValidation.normalizedURL("localhost"))
        XCTAssertNil(ContactValidation.normalizedURL("javascript:alert(1)"))
        XCTAssertNil(ContactValidation.normalizedURL("ftp://example.com"))
    }

    func testMenuPlaceholdersAreNotErrors() {
        XCTAssertNil(ContactValidation.urlError("https://"))
        XCTAssertNil(ContactValidation.urlError("https://github.com/"))
    }

    func testDocumentDropsInvalidEmailLinkButKeepsText() {
        let resume = Resume(person: Person(fullName: "A", headline: "", email: "bad", phone: "", location: "", links: []))
        let doc = ResumeDocument(resume: resume)
        XCTAssertNil(doc.email)
        XCTAssertEqual(doc.contactParts, ["bad"])
    }

    func testDocumentNormalizesLinks() {
        let link = LinkItem(label: "", url: "github.com/me")
        let resume = Resume(person: Person(fullName: "A", headline: "", email: "", phone: "", location: "", links: [link]))
        let doc = ResumeDocument(resume: resume)
        XCTAssertEqual(doc.links.first?.url.absoluteString, "https://github.com/me")
        XCTAssertEqual(doc.links.first?.label, "github.com")
    }
}
