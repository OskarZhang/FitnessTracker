import XCTest

final class CriticalPathUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOnboardingFlowSkipToHome() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_FORCE_ONBOARDING"])

        XCTAssertTrue(app.staticTexts["onboarding.title"].waitForExistence(timeout: 8))

        let notNowButton = app.buttons["onboarding.notNowButton"]
        XCTAssertTrue(notNowButton.waitForExistence(timeout: 8))
        notNowButton.tap()

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        if !addWorkoutButton.waitForExistence(timeout: 10) {
            if notNowButton.exists {
                notNowButton.tap()
            }
        }
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 10))
    }

    @MainActor
    func testTimerFlowStartsWhileLogging() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SKIP_FIRST_TIME_PROMPT"])

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        app.buttons["setLogging.repField.0"].tap()
        app.buttons["10 reps"].tap()
        app.buttons["setLogging.dismissEditorButton"].tap()

        let completeSetControl = app.descendants(matching: .any)["setLogging.completeSetButton.0"]
        XCTAssertTrue(completeSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(completeSetControl)

        let stopwatchStatus = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatchStatus.waitForExistence(timeout: 8))

        let runningPredicate = NSPredicate(format: "value != %@", "stopped")
        let stopwatchRunningExpectation = XCTNSPredicateExpectation(predicate: runningPredicate, object: stopwatchStatus)
        XCTAssertEqual(XCTWaiter().wait(for: [stopwatchRunningExpectation], timeout: 8), .completed)
    }

    @MainActor
    func testLiveActivityShowsExerciseAndSetCountOnSystemSurfaces() throws {
        try exerciseLiveActivitySystemSurfaces(exerciseName: "Shoulder Press")
    }

    @MainActor
    func testLiveActivityKeepsLongExerciseNameVisibleOnSystemSurfaces() throws {
        try exerciseLiveActivitySystemSurfaces(
            exerciseName: "Single Arm Dumbbell Shoulder Press",
            screenshotPrefix: "long-name-"
        )
    }

    @MainActor
    private func exerciseLiveActivitySystemSurfaces(
        exerciseName: String,
        screenshotPrefix: String = ""
    ) throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SKIP_FIRST_TIME_PROMPT"])
        openExerciseLogging(app, exerciseName: exerciseName, createNew: true)

        tapWhenInteractable(app.descendants(matching: .any)["setLogging.addSetButton"])
        tapWhenInteractable(app.buttons["setLogging.repField.0"])
        tapWhenInteractable(app.buttons["10 reps"])
        tapWhenInteractable(app.buttons["setLogging.dismissEditorButton"])
        tapWhenInteractable(app.descendants(matching: .any)["setLogging.completeSetButton.0"])

        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 8))
        let running = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", "stopped"),
            object: stopwatch
        )
        XCTAssertEqual(XCTWaiter().wait(for: [running], timeout: 8), .completed)

        // Saving at the end also removes the activity before another test runs.
        defer {
            XCUIDevice.shared.press(.home)
            app.activate()
            let save = app.descendants(matching: .any)["setLogging.saveButton"]
            if save.waitForExistence(timeout: 5), save.isHittable {
                save.tap()
            }
        }

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 8))
        let homeIcon = springboard.icons["FitnessTracker"].firstMatch
        XCTAssertTrue(homeIcon.waitForExistence(timeout: 8))
        XCTAssertTrue(waitForHittable(homeIcon, timeout: 8), "Home animation must finish before capture.")
        try captureLiveActivityScreenshot("\(screenshotPrefix)compact", springboard: springboard)

        // The system's compact Island has no stable public accessibility identifier.
        // This point is inside the Island on portrait Dynamic Island iPhones.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.045))
            .press(forDuration: 1.2)
        try assertLiveActivityContent(
            in: springboard,
            exerciseName: exerciseName,
            presentation: "\(screenshotPrefix)expanded-island"
        )

        XCUIDevice.shared.press(.home)
        let notificationCenterStart = springboard.coordinate(
            withNormalizedOffset: CGVector(dx: 0.15, dy: 0.005)
        )
        let notificationCenterEnd = springboard.coordinate(
            withNormalizedOffset: CGVector(dx: 0.15, dy: 0.75)
        )
        notificationCenterStart.press(forDuration: 0.1, thenDragTo: notificationCenterEnd)

        let allowLiveActivities = springboard.buttons.matching(
            NSPredicate(format: "label IN %@", ["Allow", "Always Allow"])
        ).firstMatch
        if allowLiveActivities.waitForExistence(timeout: 2) {
            allowLiveActivities.tap()
            let permissionDismissed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"),
                object: allowLiveActivities
            )
            XCTAssertEqual(XCTWaiter().wait(for: [permissionDismissed], timeout: 5), .completed)
        }
        try assertLiveActivityContent(
            in: springboard,
            exerciseName: exerciseName,
            presentation: "\(screenshotPrefix)lock-screen"
        )
    }

    @MainActor
    func testHealthKitSettingsFlowReachable() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING"])

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 8))

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8))
        settingsButton.tap()

        let statusLabel = app.staticTexts["settings.healthkitStatusLabel"]
        XCTAssertTrue(statusLabel.waitForExistence(timeout: 8))

        let accentMenu = app.descendants(matching: .any)["settings.accentColorMenu"]
        XCTAssertTrue(accentMenu.waitForExistence(timeout: 8))
        XCTAssertEqual(accentMenu.value as? String, "Form Vermilion")

        let allowedStatusValues: Set<String> = ["Unavailable", "Not enabled", "Authorized", "Denied", "Unknown"]
        XCTAssertTrue(allowedStatusValues.contains(statusLabel.label))

        let enableHealthKitButton = app.buttons["settings.enableHealthKitButton"]
        if enableHealthKitButton.exists, enableHealthKitButton.isEnabled {
            enableHealthKitButton.tap()
        }

        let doneButton = app.buttons["settings.doneButton"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 8))
        doneButton.tap()

        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 10))
    }

    private func launchApp(_ launchArguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = launchArguments
        app.launch()
        return app
    }

    private func openBenchPressLogging(_ app: XCUIApplication) {
        openExerciseLogging(app, exerciseName: "Bench Press")
    }

    private func openExerciseLogging(
        _ app: XCUIApplication,
        exerciseName: String,
        createNew: Bool = false
    ) {
        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))
        addWorkoutButton.tap()

        let exerciseInput = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(exerciseInput.waitForExistence(timeout: 5))
        exerciseInput.tap()
        exerciseInput.typeText(exerciseName)

        let selectionIdentifier = createNew
            ? "addWorkout.createExerciseButton"
            : "addWorkout.suggestion.\(exerciseName)"
        let suggestionButton = app.buttons[selectionIdentifier]
        XCTAssertTrue(suggestionButton.waitForExistence(timeout: 5))
        suggestionButton.tap()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 10))
        XCTAssertTrue(addSetControl.isHittable || waitForHittable(addSetControl, timeout: 6))
    }

    private func assertLiveActivityContent(
        in springboard: XCUIApplication,
        exerciseName: String,
        presentation: String
    ) throws {
        // WidgetKit may combine child accessibility elements in the host process,
        // so match displayed content instead of assuming individual child elements.
        let exercise = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", exerciseName)
        ).firstMatch
        let completedSets = springboard.descendants(matching: .any).matching(
            NSPredicate(
                format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@ OR label CONTAINS[c] %@",
                "1 set", "set 1", "set 01"
            )
        ).firstMatch
        let exerciseExists = exercise.waitForExistence(timeout: 12)
        let completedSetsExist = completedSets.waitForExistence(timeout: 5)
        try captureLiveActivityScreenshot(presentation, springboard: springboard)

        XCTAssertTrue(exerciseExists, "\(presentation) must show the full exercise name.")
        XCTAssertTrue(completedSetsExist, "\(presentation) must show one completed set.")
        XCTAssertGreaterThan(exercise.frame.width, 0, "Exercise content must receive visible layout space.")
    }

    private func captureLiveActivityScreenshot(
        _ name: String,
        springboard: XCUIApplication
    ) throws {
        let screenshot = XCUIScreen.main.screenshot()
        let directory = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_DIRECTORY"]
                ?? "/tmp/fitnesstracker-live-activity",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "live-activity-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)

        let accessibility = XCTAttachment(string: springboard.debugDescription)
        accessibility.name = "live-activity-\(name)-accessibility"
        accessibility.lifetime = .keepAlways
        add(accessibility)
    }

    private func tapWhenInteractable(_ element: XCUIElement, timeout: TimeInterval = 6) {
        _ = waitForHittable(element, timeout: timeout)

        if element.isHittable {
            element.tap()
            return
        }

        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND hittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
