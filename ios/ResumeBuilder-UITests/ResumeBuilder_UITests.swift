//
//  ResumeBuilder_UITests.swift
//  ResumeBuilder-UITests
//
//  Created by Mohsin Khan on 23/11/25.
//

import XCTest

final class ResumeBuilder_UITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["UI-TESTING"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    func testCreatingSampleResumeShowsEditor() throws {
        let editor = openSampleResumeFromList()

        XCTAssertTrue(app.navigationBars["Software engineer sample"].waitForExistence(timeout: 5))
        XCTAssertTrue(editor.staticTexts["Profile"].exists)
        XCTAssertTrue(app.buttons["template-add-section"].exists)
    }

    func testSwitchingToPreviewShowsTemplate() throws {
        _ = openSampleResumeFromList()

        let previewButton = app.buttons["Preview"]
        XCTAssertTrue(previewButton.waitForExistence(timeout: 3))
        previewButton.tap()

        // The preview is a PDF viewer showing the exported file.
        let preview = app.descendants(matching: .any)["template-preview-scroll"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
    }

    func testDesignTabShowsTemplates() throws {
        _ = openSampleResumeFromList()

        let designButton = app.buttons["Design"]
        XCTAssertTrue(designButton.waitForExistence(timeout: 3))
        designButton.tap()

        XCTAssertTrue(app.scrollViews["design-panel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Modern"].exists)
    }

    func testAddingProjectsSectionFromDialog() throws {
        let editor = openSampleResumeFromList()

        let addSectionButton = app.buttons["template-add-section"]
        XCTAssertTrue(addSectionButton.waitForExistence(timeout: 3))
        addSectionButton.tap()

        let projectsOption = app.buttons["Projects"]
        XCTAssertTrue(projectsOption.waitForExistence(timeout: 3))
        projectsOption.tap()

        let titleField = editor.textFields.matching(NSPredicate(format: "value == 'Projects'")).firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 3))
    }

    @discardableResult
    private func openSampleResumeFromList() -> XCUIElement {
        let emptyState = app.descendants(matching: .any)["resume-empty-state"]
        XCTAssertTrue(emptyState.waitForExistence(timeout: 5))

        let addButton = app.buttons["add-resume-menu"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 3))
        addButton.tap()

        let sampleOption = app.buttons["add-sample-resume"]
        XCTAssertTrue(sampleOption.waitForExistence(timeout: 3))
        sampleOption.tap()

        let createButton = app.buttons["create-resume"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 3))
        createButton.tap()

        let editor = app.scrollViews["template-editor-list"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))

        return editor
    }
}
