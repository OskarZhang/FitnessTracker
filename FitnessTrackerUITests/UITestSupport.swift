import XCTest

extension XCTestCase {
    func launchApp(_ launchArguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = launchArguments
        app.launch()
        return app
    }

    func openBenchPressLogging(_ app: XCUIApplication, query: String = "Bench Press") {
        openExerciseLogging(app, exerciseName: "Bench Press", query: query)
    }

    func openExerciseLogging(
        _ app: XCUIApplication,
        exerciseName: String,
        query: String? = nil,
        createNew: Bool = false
    ) {
        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))
        addWorkoutButton.tap()

        let exerciseInput = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(exerciseInput.waitForExistence(timeout: 5))
        exerciseInput.tap()
        exerciseInput.typeText(query ?? exerciseName)

        let selectionIdentifier = createNew
            ? "addWorkout.createExerciseButton"
            : "addWorkout.suggestion.\(exerciseName)"
        let suggestionButton = app.buttons.matching(identifier: selectionIdentifier).firstMatch
        XCTAssertTrue(suggestionButton.waitForExistence(timeout: 5))
        suggestionButton.tap()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 10))
        XCTAssertTrue(addSetControl.isHittable || waitForHittable(addSetControl, timeout: 6))
    }

    func tapWhenInteractable(_ element: XCUIElement, timeout: TimeInterval = 6) {
        _ = waitForHittable(element, timeout: timeout)

        if element.isHittable {
            element.tap()
            return
        }

        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func waitForHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    func backgroundAndTerminate(_ app: XCUIApplication) {
        func waitForBackground(timeout: TimeInterval) -> Bool {
            let backgrounded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                app.state == .runningBackground || app.state == .runningBackgroundSuspended
            }, object: nil)
            return XCTWaiter.wait(for: [backgrounded], timeout: timeout) == .completed
        }

        XCUIDevice.shared.press(.home)
        var backgrounded = waitForBackground(timeout: 3)
        var usedSettingsFallback = false
        if !backgrounded {
            // Some Duo Simulator poses don't leave the active scene on Home.
            // Activate a real system app so the lifecycle under test occurs.
            usedSettingsFallback = true
            XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
            backgrounded = waitForBackground(timeout: 8)
        }
        let evidence = XCTAttachment(string: "Background confirmed: \(backgrounded). App state: \(app.state.rawValue). Used Settings fallback: \(usedSettingsFallback).")
        evidence.name = "Verified background state before termination"
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertTrue(backgrounded, "The app must enter the background before testing kill restoration.")
        guard backgrounded else { return }
        app.terminate()
    }

    /// Match the editor's semantic mode; SwiftUI may flatten same-size nested
    /// accessibility containers, so the outer surface is the stable contract.
    func repetitionEditor(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND value == %@",
            "setLogging.editorSurface", "reps"
        )).firstMatch
    }

    /// Log an existing set and return to the list after the keypad advances.
    func completeSet(_ index: Int, in app: XCUIApplication) {
        tapWhenInteractable(app.buttons["setLogging.repField.\(index)"])
        tapWhenInteractable(app.buttons["Complete set"])
        dismissLoggingEditor(app)
    }

    /// Pull from the input panel itself; the editor has no separate handle.
    /// Overflowing content first scrolls to its top, then hands the pull to dismissal.
    func dismissLoggingEditor(
        _ app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let pane = app.descendants(matching: .any)["setLogging.editorPane"]
        let editor = app.descendants(matching: .any)["setLogging.editorSurface"]
        XCTAssertTrue(pane.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(editor.isHittable, file: file, line: line)
        let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 8))
        let distance = min(140, app.frame.maxY - pane.frame.minY - 20)
        let end = start.withOffset(CGVector(dx: 0, dy: distance))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.18)
        XCTAssertTrue(
            editor.waitForNonExistence(timeout: 5),
            "Pulling the input panel down must dismiss the editor", file: file, line: line
        )
        XCTAssertTrue(app.buttons["setLogging.saveButton"].exists,
                      "Dismissing the editor must keep the workout open", file: file, line: line)
    }

    func outputURL(for defaultPath: String, allowPathOverride: Bool = false) throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        let defaultURL = URL(fileURLWithPath: defaultPath)
        let url: URL
        if allowPathOverride, let path = environment["UI_TEST_SCREENSHOT_PATH"], !path.isEmpty {
            url = URL(fileURLWithPath: path)
        } else if let directory = environment["UI_TEST_SCREENSHOT_DIRECTORY"], !directory.isEmpty {
            url = URL(fileURLWithPath: directory, isDirectory: true)
                .appendingPathComponent(defaultURL.lastPathComponent)
        } else {
            url = defaultURL
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return url
    }

    func writeScreenshot(
        to path: String = "/tmp/fitnesstracker-ui-test-screenshot.png",
        allowPathOverride: Bool = false,
        attachmentName: String? = nil
    ) throws {
        let url = try outputURL(for: path, allowPathOverride: allowPathOverride)
        let screenshot = XCUIScreen.main.screenshot()
        try screenshot.pngRepresentation.write(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        if let attachmentName {
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = attachmentName
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
