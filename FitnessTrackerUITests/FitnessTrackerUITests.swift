import XCTest
import Foundation

final class FitnessTrackerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAddWorkoutFlow() throws {
        let app = XCUIApplication()
        app.launchArguments += ["UI_TEST_RESET"]
        app.launch()

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        tapWhenInteractable(app.buttons["setLogging.repField.0"])
        tapWhenInteractable(app.buttons["10 reps"])
        XCTAssertEqual(app.buttons["setLogging.repField.0"].value as? String, "10 reps")
        tapWhenInteractable(app.buttons["Complete set"])

        let saveControl = app.buttons["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        XCTAssertTrue(saveControl.isEnabled)
        tapWhenInteractable(saveControl)

        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home.workoutRow.Bench Press"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["home.emptyStateText"].exists)

        app.terminate()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SEED_ORDERING"]
        app.launch()
        assertSetOrderingAndDeletionReindexBehavior(app)
    }

    @MainActor
    func testHomeAddWorkoutToolbarActionRemainsReachable() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
        ])

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 8))

        XCTAssertTrue(addWorkoutButton.isEnabled)
        XCTAssertTrue(addWorkoutButton.isHittable || waitForHittable(addWorkoutButton, timeout: 5))
        XCTAssertGreaterThan(addWorkoutButton.frame.width, 0)
        XCTAssertGreaterThan(addWorkoutButton.frame.height, 0)
        XCTAssertTrue(app.frame.contains(addWorkoutButton.frame))
        try writeScreenshot(to: "/tmp/fitnesstracker-home-toolbar.png")
        addWorkoutButton.tap()
        XCTAssertTrue(app.textFields["addWorkout.exerciseInput"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeDisplaysWorkoutDurationGroups() throws {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_SEED_WORKOUT_DURATION_GROUPS",
        ])

        XCTAssertTrue(app.staticTexts["51 min · 4 exercises"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["10 min · 1 exercise"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["home.workoutRow.Evening Row"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.workoutRow.Lat Pulldown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.workoutRow.Cable Fly"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func assertSetOrderingAndDeletionReindexBehavior(_ app: XCUIApplication) {
        let seededRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(seededRow.waitForExistence(timeout: 8))
        seededRow.tap()

        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.40x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"].waitForExistence(timeout: 5))

        app.buttons["workoutDetail.editButton"].tap()
        let secondSetRow = app.cells.containing(.any, identifier: "setLogging.row.1").firstMatch
        XCTAssertTrue(secondSetRow.waitForExistence(timeout: 5))
        secondSetRow.swipeLeft()

        let deleteButton = app.buttons["Delete"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))
        deleteButton.tap()

        let saveControl = app.buttons["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        tapWhenInteractable(saveControl)

        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.50x10"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"].exists)
    }
}
