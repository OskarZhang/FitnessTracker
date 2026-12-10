import XCTest

extension FitnessTrackerUITests {
    @MainActor
    func testDesignAuditScreens() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_SEED_DESIGN_AUDIT", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_DISABLE_ANIMATIONS"])
        let bench = app.buttons["home.workoutRow.Bench Press"].firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 10))
        try writeScreenshot(to: "/tmp/fitness-ui-review/01-home.png")
        bench.tap()
        XCTAssertTrue(app.buttons["workoutDetail.editButton"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/02-detail.png")
        app.buttons["workoutDetail.editButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/03-edit.png")
        app.terminate()
        app.launchArguments = ["UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_DISABLE_ANIMATIONS"]
        app.launch()
        XCTAssertTrue(app.buttons["home.settingsButton"].waitForExistence(timeout: 8))
        app.buttons["home.settingsButton"].tap()
        XCTAssertTrue(app.buttons["settings.doneButton"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/04-settings.png")
        app.buttons["settings.doneButton"].tap()
        app.buttons["home.addWorkoutButton"].tap()
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/05-picker.png")
        input.tap()
        input.typeText("Bench")
        let suggestion = app.buttons["addWorkout.suggestion.Bench Press"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        suggestion.tap()
        XCTAssertTrue(app.buttons["setLogging.addSetButton"].waitForExistence(timeout: 8))
        try writeScreenshot(to: "/tmp/fitness-ui-review/06-logging.png")
    }

    @MainActor
    func testCaptureSetLoggingEmptyStateScreenshot() throws {
        let app = launchApp(["UI_TEST_RESET"])

        openBenchPressLogging(app)

        try writeScreenshot(allowPathOverride: true)
    }

    @MainActor
    func testCaptureSetLoggingStopwatchScreenshot() throws {
        let app = launchApp(["UI_TEST_RESET"])

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        app.buttons["setLogging.repField.0"].tap()
        app.buttons["10 reps"].tap()
        tapWhenInteractable(app.buttons["Complete set"])
        dismissLoggingEditor(app)

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].waitForExistence(timeout: 8))
        sleep(2)

        try writeScreenshot(allowPathOverride: true)
    }

    @MainActor
    func testCaptureHomeWorkoutDurationGroupsScreenshot() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_SEED_WORKOUT_DURATION_GROUPS",
        ])

        XCTAssertTrue(app.staticTexts["51 min · 4 exercises"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["10 min · 1 exercise"].waitForExistence(timeout: 8))

        try writeScreenshot(allowPathOverride: true)
    }

    @MainActor
    func testCaptureEditSetLoggingScreenshot() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_SEED_ORDERING",
        ])

        let workoutRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workoutRow.waitForExistence(timeout: 8))
        workoutRow.tap()

        let editButton = app.buttons["workoutDetail.editButton"]
        XCTAssertTrue(editButton.waitForExistence(timeout: 5))
        editButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].waitForExistence(timeout: 8))

        try writeScreenshot(allowPathOverride: true)
    }

    @MainActor
    func testCaptureSkeuomorphicSettingsScreenshot() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
        ])

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8))
        settingsButton.tap()
        XCTAssertTrue(app.staticTexts["settings.healthkitStatusLabel"].waitForExistence(timeout: 8))
        try writeScreenshot(to: "/tmp/fitnesstracker-skeuomorphic-settings.png")
    }

    @MainActor
    func testCaptureSkeuomorphicExercisePickerScreenshot() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
        ])

        let addButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 8))
        addButton.tap()

        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        input.tap()
        input.typeText("Bench")
        XCTAssertTrue(app.buttons["addWorkout.suggestion.Bench Press"].waitForExistence(timeout: 8))
        try writeScreenshot(to: "/tmp/fitnesstracker-skeuomorphic-exercise-picker.png")
    }

    @MainActor
    func testCaptureSkeuomorphicWorkoutDetailScreenshot() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
        ])

        let workoutRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workoutRow.waitForExistence(timeout: 8))
        workoutRow.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"]
                .waitForExistence(timeout: 8)
        )
        try writeScreenshot(to: "/tmp/fitnesstracker-skeuomorphic-workout-detail.png")
    }
}
