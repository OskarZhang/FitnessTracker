import XCTest
import UIKit

final class NavigationCoverageUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNavigateHomeSettingsAddAndSetLoggingScreens() throws {
        let app = launchApp(["UI_TEST_RESET"])

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()

        let settingsDoneButton = app.buttons["settings.doneButton"]
        XCTAssertTrue(settingsDoneButton.waitForExistence(timeout: 5))
        settingsDoneButton.tap()

        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 6))

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.endTimePicker"].exists)
        tapWhenInteractable(addSetControl)

        let repsField = app.buttons["setLogging.repField.0"]
        tapWhenInteractable(repsField)
        tapWhenInteractable(app.buttons["10 reps"])
        let repsEntered = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "10 reps"), object: repsField
        )
        XCTAssertEqual(XCTWaiter.wait(for: [repsEntered], timeout: 5), .completed)
        tapWhenInteractable(app.buttons["Complete set"])
        dismissLoggingEditor(app)
        let completion = app.staticTexts["setLogging.setStatus.0"]
        let completed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Completed"), object: completion
        )
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 5), .completed)

        let saveControl = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        let saveEnabled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: saveControl
        )
        XCTAssertEqual(XCTWaiter.wait(for: [saveEnabled], timeout: 5), .completed)
        tapWhenInteractable(saveControl)

        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForHittable(addWorkoutButton, timeout: 5), "Saving must dismiss the logging sheet.")
        XCTAssertTrue(app.buttons["home.workoutRow.Bench Press"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testNavigateWorkoutDetailAndEditSetLoggingScreens() throws {
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_SEED_ORDERING"])

        let workoutRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workoutRow.waitForExistence(timeout: 8))
        workoutRow.tap()

        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"].waitForExistence(timeout: 5))

        let editButton = app.buttons["workoutDetail.editButton"]
        XCTAssertTrue(editButton.waitForExistence(timeout: 5))
        editButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.saveButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLoggingDraftAndRestStopwatchSurviveResizing() throws {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launchApp([
            "UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_DISABLE_ANIMATIONS",
        ])
        openBenchPressLogging(app)

        tapWhenInteractable(app.buttons["setLogging.addSetButton"])
        tapWhenInteractable(app.buttons["setLogging.weightField.0"])
        let plate = app.descendants(matching: .any)["setLogging.weightPicker.plate.45"]
        XCTAssertTrue(plate.waitForExistence(timeout: 5))
        tapWhenInteractable(plate)
        tapWhenInteractable(app.buttons["setLogging.repField.0"])
        tapWhenInteractable(app.buttons["10 reps"])
        tapWhenInteractable(app.buttons["Complete set"])
        tapWhenInteractable(app.buttons["setLogging.repField.1"])
        tapWhenInteractable(app.buttons["12 reps"])

        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 5))
        XCTAssertNotEqual(stopwatch.value as? String, "stopped")
        let beforeResize = stopwatchSeconds(stopwatch)

        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            rotate(to: orientation, app: app)
            XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "45 pounds")
            XCTAssertEqual(app.buttons["setLogging.repField.0"].value as? String, "10 reps")
            XCTAssertEqual(app.staticTexts["setLogging.setStatus.0"].value as? String, "Completed")
            XCTAssertEqual(app.buttons["setLogging.repField.1"].value as? String, "12 reps")
            XCTAssertEqual(app.staticTexts["setLogging.setStatus.1"].value as? String, "Not completed")
            XCTAssertTrue(repetitionEditor(in: app).exists,
                          "Resizing must preserve the active rep editor.")
            XCTAssertTrue(app.buttons["12 reps"].isHittable)
            XCTAssertFalse(app.descendants(matching: .any)["setLogging.editorGrabber"].exists)
            XCTAssertTrue(repetitionEditor(in: app).isHittable)
            XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
            XCTAssertNotEqual(stopwatch.value as? String, "stopped")
            XCTAssertGreaterThanOrEqual(stopwatchSeconds(stopwatch), beforeResize,
                                        "Resizing must not restart the rest stopwatch.")
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = orientation == .portrait ? "Logging after portrait resize" : "Logging after landscape resize"
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        tapWhenInteractable(app.buttons["setLogging.saveButton"])
        let workout = app.buttons["home.workoutRow.Bench Press"].firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 8))
        tapWhenInteractable(workout)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.45x10"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["workoutDetail.setRow.2.45x12"].exists,
                       "Resizing must not complete an unfinished draft set.")
    }

    @MainActor
    func testSelectedWorkoutAndEditDraftSurviveResizing() throws {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launchApp([
            "UI_TEST_RESET", "UI_TEST_SEED_ORDERING", "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_DISABLE_ANIMATIONS",
        ])
        let workout = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workout.waitForExistence(timeout: 8))
        tapWhenInteractable(workout)
        let savedSet = app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"]
        XCTAssertTrue(savedSet.waitForExistence(timeout: 5))

        rotate(to: .landscapeLeft, app: app)
        XCTAssertTrue(savedSet.waitForExistence(timeout: 5), "The selected workout must remain open after resizing.")
        tapWhenInteractable(app.buttons["workoutDetail.editButton"])
        tapWhenInteractable(app.buttons["setLogging.repField.0"])
        tapWhenInteractable(app.buttons["12 reps"])

        rotate(to: .portrait, app: app)
        XCTAssertEqual(app.buttons["setLogging.repField.0"].value as? String, "12 reps")
        XCTAssertTrue(repetitionEditor(in: app).exists)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].exists)
        tapWhenInteractable(app.buttons["setLogging.saveButton"])
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x12"].waitForExistence(timeout: 8))
    }

    private func rotate(to orientation: UIDeviceOrientation, app: XCUIApplication) {
        let previousSize = app.frame.size
        XCUIDevice.shared.orientation = orientation
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            XCUIDevice.shared.orientation == orientation
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 5), .completed)

        // A Duo display or an adaptive presentation can keep the same scene
        // dimensions after device rotation. Wait for stable, valid geometry
        // without requiring a width/height swap; the caller verifies continuity.
        var lastSize: CGSize?
        var stableSamples = 0
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let size = app.frame.size
            guard size.width > 0, size.height > 0 else { return false }
            stableSamples = size == lastSize ? stableSamples + 1 : 0
            lastSize = size
            return stableSamples >= 1
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 5), .completed)

        let currentSize = app.frame.size
        let geometry = XCTAttachment(string: "Requested orientation: \(orientation.rawValue). Scene before: \(previousSize). Scene after: \(currentSize). This checks rotation, not a fold transition.")
        geometry.name = currentSize == previousSize ? "Rotation with unchanged scene size" : "Rotation resized the scene"
        geometry.lifetime = .keepAlways
        add(geometry)
        if currentSize == previousSize {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Scene after rotation with unchanged dimensions"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }

    private func stopwatchSeconds(_ stopwatch: XCUIElement) -> Int {
        let components = (stopwatch.value as? String ?? "").split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(components.count, 2, "A running stopwatch must expose minutes and seconds.")
        guard components.count == 2 else { return 0 }
        return components[0] * 60 + components[1]
    }
}
