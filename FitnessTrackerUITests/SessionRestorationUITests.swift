import XCTest

extension FitnessTrackerUITests {
    @MainActor
    func testRestoresPendingSessionAfterBackgroundKill() throws {
        // The cold launch below has no test flags. Persist onboarding just as a real user would.
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING"])

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        backgroundAndTerminate(app)

        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testRestoresPendingSessionAfterBackgroundKillForExistingExercise() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_EXISTING_BENCH_PRESS",
        ])

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        openBenchPressLogging(app, query: "Bench")
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.row.0"].waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        backgroundAndTerminate(app)

        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.row.1"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testDoesNotRestorePendingSessionAfterSaveAndKill() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING"])

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        app.buttons["setLogging.repField.0"].tap()
        app.buttons["10 reps"].tap()
        tapWhenInteractable(app.buttons["Complete set"])

        let saveControl = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        tapWhenInteractable(saveControl)

        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 5))

        backgroundAndTerminate(app)
        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 5))
    }
}
