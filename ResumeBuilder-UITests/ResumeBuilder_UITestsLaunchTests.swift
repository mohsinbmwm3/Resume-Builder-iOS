//
//  ResumeBuilder_UITestsLaunchTests.swift
//  ResumeBuilder-UITests
//
//  Created by Mohsin Khan on 23/11/25.
//

import XCTest

final class ResumeBuilder_UITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLaunch() throws {
        let app = XCUIApplication()
        app.launchArguments += ["UI-TESTING"]
        app.launch()

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
