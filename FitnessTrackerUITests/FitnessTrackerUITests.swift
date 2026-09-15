import XCTest
import Foundation

final class FitnessTrackerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testDesignAuditScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SEED_DESIGN_AUDIT", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SKIP_FIRST_TIME_PROMPT", "UI_TEST_DISABLE_ANIMATIONS"]
        app.launch()
        let bench = app.buttons["home.workoutRow.Bench Press"].firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 10))
        try writeScreenshot(to: "/tmp/fitness-ui-review/01-home.png")
        bench.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/02-detail.png")
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitness-ui-review/03-edit.png")
        app.terminate()
        app.launchArguments = ["UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SKIP_FIRST_TIME_PROMPT", "UI_TEST_DISABLE_ANIMATIONS"]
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
    func testAddWorkoutFlow() throws {
        let app = XCUIApplication()
        app.launchArguments += ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))
        addWorkoutButton.tap()

        let exerciseInput = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(exerciseInput.waitForExistence(timeout: 5))
        exerciseInput.tap()
        exerciseInput.typeText("Bench Press")

        let suggestionButton = app.buttons.matching(identifier: "addWorkout.suggestion.Bench Press").firstMatch
        XCTAssertTrue(suggestionButton.waitForExistence(timeout: 5))
        suggestionButton.tap()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        app.buttons["setLogging.repField.0"].tap()
        app.buttons["10 reps"].tap()
        app.buttons["setLogging.dismissEditorButton"].tap()
        app.descendants(matching: .any)["setLogging.completeSetButton.0"].tap()

        let saveControl = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        tapWhenInteractable(saveControl)

        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["home.emptyStateText"].exists)

        app.terminate()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SEED_ORDERING", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()
        assertSetOrderingAndDeletionReindexBehavior(app)
    }

    @MainActor
    func testHomeAddWorkoutButtonRemainsBottomRightAndCircular() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 8))

        let buttonFrame = addWorkoutButton.frame
        let appFrame = app.frame
        XCTAssertGreaterThanOrEqual(buttonFrame.width, 56)
        XCTAssertLessThanOrEqual(buttonFrame.width, 80)
        XCTAssertEqual(buttonFrame.width, buttonFrame.height, accuracy: 4)
        XCTAssertGreaterThan(buttonFrame.midX, appFrame.midX)
        XCTAssertGreaterThan(buttonFrame.midY, appFrame.height * 0.72)
        XCTAssertLessThanOrEqual(appFrame.maxX - buttonFrame.maxX, 28)
        XCTAssertLessThanOrEqual(appFrame.maxY - buttonFrame.maxY, 54)
        try writeScreenshot(to: "/tmp/fitnesstracker-home-transparent-fab.png")
    }

    @MainActor
    func testInteractiveShadowsFollowHeldFingerWithoutTakingTheGesture() {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_SHADOW_PROBE",
        ]
        app.launch()

        let probe = app.descendants(matching: .any)["app.shadowInteractionProbe"]
        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(probe.waitForExistence(timeout: 8))
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 8))

        let initialValue = probe.value as? String ?? ""
        XCTAssertTrue(initialValue.hasPrefix("idle;"))

        let start = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.22, dy: 0.17)
        )
        let end = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.76, dy: 0.27)
        )
        start.press(
            forDuration: 0.30,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0.18
        )

        let changedExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", initialValue),
            object: probe
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [changedExpectation], timeout: 4),
            .completed
        )

        let finalValue = probe.value as? String ?? ""
        XCTAssertTrue(finalValue.hasPrefix("idle;"))
        XCTAssertGreaterThan(component(named: "revision", in: finalValue), 0)
        XCTAssertGreaterThan(component(named: "x", in: finalValue), 60)
        XCTAssertLessThan(component(named: "x", in: finalValue), 90)
        XCTAssertGreaterThan(component(named: "y", in: finalValue), 10)
        XCTAssertLessThan(component(named: "y", in: finalValue), 45)

        // The observer is visual-only: the underlying screen and its primary
        // action must remain unchanged after the hold-and-drag.
        XCTAssertTrue(addWorkoutButton.exists)
        XCTAssertFalse(app.textFields["addWorkout.exerciseInput"].exists)
    }

    @MainActor
    func testExercisePickerScrollDoesNotActivateInteractiveLighting() {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_SHADOW_PROBE",
        ]
        app.launch()

        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 8))
        addWorkoutButton.tap()

        let list = app.descendants(matching: .any)["addWorkout.suggestionsList"]
        let firstSuggestion = app.buttons["addWorkout.suggestion.Bench Press"]
        let probe = app.descendants(matching: .any)["app.shadowInteractionProbe"]
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        XCTAssertTrue(firstSuggestion.waitForExistence(timeout: 8))
        XCTAssertTrue(probe.waitForExistence(timeout: 8))

        let initialValue = probe.value as? String ?? ""
        XCTAssertTrue(initialValue.hasPrefix("idle;"))
        let initialRevision = component(named: "revision", in: initialValue)

        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.20))
        start.press(
            forDuration: 0.02,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )

        XCTAssertFalse(firstSuggestion.isHittable)
        let finalValue = probe.value as? String ?? ""
        XCTAssertTrue(finalValue.hasPrefix("idle;"))
        XCTAssertEqual(component(named: "revision", in: finalValue), initialRevision)
    }

    @MainActor
    func testHomeWorkoutRowRespondsToHeldFingerWithoutNavigating() {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_SHADOW_PROBE",
        ]
        app.launch()

        let row = app.buttons["home.workoutRow.Order Check Bench"]
        let probe = app.descendants(matching: .any)["app.shadowInteractionProbe"]
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        XCTAssertTrue(probe.waitForExistence(timeout: 8))

        let initialFrame = row.frame
        let initialValue = probe.value as? String ?? ""
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.45))
        let end = app.coordinate(
            withNormalizedOffset: CGVector(
                dx: 0.99,
                dy: initialFrame.midY / app.frame.height
            )
        )
        start.press(
            forDuration: 0.30,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0.18
        )

        let changedExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", initialValue),
            object: probe
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [changedExpectation], timeout: 4),
            .completed
        )

        let finalValue = probe.value as? String ?? ""
        XCTAssertTrue(finalValue.hasPrefix("idle;"))
        XCTAssertGreaterThan(component(named: "revision", in: finalValue), 0)
        XCTAssertEqual(row.frame.minX, initialFrame.minX, accuracy: 1)
        XCTAssertEqual(row.frame.minY, initialFrame.minY, accuracy: 1)
        XCTAssertEqual(row.frame.width, initialFrame.width, accuracy: 1)
        XCTAssertEqual(row.frame.height, initialFrame.height, accuracy: 1)
        XCTAssertTrue(row.exists)
        XCTAssertFalse(app.buttons["Edit"].exists)
    }

    @MainActor
    func testCaptureInteractiveShadowLighting() throws {
        let screenshotPath = ProcessInfo.processInfo.environment[
            "UI_TEST_SCREENSHOT_PATH"
        ] ?? "/tmp/fitnesstracker-interactive-shadows.png"

        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_SHADOW_PROBE",
        ]
        app.launchEnvironment["UI_TEST_SHADOW_OVERRIDE"] = "0.82,0.24"
        app.launch()

        let probe = app.descendants(matching: .any)["app.shadowInteractionProbe"]
        XCTAssertTrue(probe.waitForExistence(timeout: 8))
        XCTAssertTrue((probe.value as? String ?? "").hasPrefix("active;"))
        try writeScreenshot(to: screenshotPath)
    }

    @MainActor
    func testSwipeDownDismissesWeightPickerAndNumberPadWithoutBreakingPlateDrag() {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_ENFORCE_COMPLETION_REQUIREMENT",
        ]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        let picker = app.descendants(matching: .any)["setLogging.weightPicker"]
        let editorSurface = app.descendants(matching: .any)["setLogging.editorSurface"]
        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        let total = app.descendants(matching: .any)["setLogging.weightPicker.total"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))

        let weightEditorFrame = editorSurface.frame
        pullDownAndRelease(
            from: editorSurface,
            distance: 38
        )
        XCTAssertTrue(picker.exists, "A short pull must cancel instead of dismissing")
        Thread.sleep(forTimeInterval: 0.45)
        XCTAssertEqual(editorSurface.frame.minY, weightEditorFrame.minY, accuracy: 2)

        drag(
            app.descendants(matching: .any)["setLogging.weightPicker.plate.45"],
            to: dropZone
        )
        XCTAssertTrue(waitForValue("45", on: total, timeout: 5))
        XCTAssertTrue(picker.exists, "A plate drag must not dismiss the picker")

        swipeDownToDismiss(from: editorSurface)
        XCTAssertTrue(waitForDisappearance(picker, timeout: 5))
        XCTAssertEqual(weightField.value as? String, "45 pounds")

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)

        let numberPad = app.descendants(matching: .any)["setLogging.numberPad"]
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 5))
        XCTAssertEqual(repsField.value as? String, "0 reps")
        XCTAssertEqual(editorSurface.frame.height, weightEditorFrame.height, accuracy: 1)
        XCTAssertEqual(editorSurface.frame.width, weightEditorFrame.width, accuracy: 2)

        let initialNumberPadFrame = editorSurface.frame
        pullDownAndRelease(
            from: editorSurface,
            distance: 38
        )
        XCTAssertTrue(numberPad.exists, "A short pull must spring the keypad back")
        Thread.sleep(forTimeInterval: 0.45)
        XCTAssertEqual(editorSurface.frame.minY, initialNumberPadFrame.minY, accuracy: 2)

        swipeDownToDismiss(from: editorSurface)
        XCTAssertTrue(waitForDisappearance(numberPad, timeout: 5))
        XCTAssertEqual(repsField.value as? String, "0 reps")

        tapWhenInteractable(repsField)
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))
        let quickRepsButton = app.buttons["10 reps"]
        XCTAssertTrue(quickRepsButton.waitForExistence(timeout: 5))
        tapWhenInteractable(quickRepsButton)
        XCTAssertEqual(repsField.value as? String, "10 reps")

        tapWhenInteractable(weightField)
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("45", on: total, timeout: 5))
    }

    @MainActor
    func testSetLoggingEditorsRemainReachableInLandscape() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_ENFORCE_COMPLETION_REQUIREMENT",
            "UI_TEST_DISABLE_ANIMATIONS",
        ]
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        XCUIDevice.shared.orientation = .landscapeLeft
        let landscapeExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.width > app.frame.height },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [landscapeExpectation], timeout: 5), .completed)

        let picker = app.descendants(matching: .any)["setLogging.weightPicker"]
        let editorSurface = app.descendants(matching: .any)["setLogging.editorSurface"]
        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.isHittable)
        XCTAssertLessThanOrEqual(dropZone.frame.maxY, app.frame.maxY + 2)
        XCTAssertGreaterThanOrEqual(editorSurface.frame.minY, app.navigationBars.firstMatch.frame.maxY - 2)
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
        XCTAssertLessThanOrEqual(app.buttons["setLogging.saveButton"].frame.maxY, app.frame.maxY - 4)
        let weightEditorFrame = editorSurface.frame
        try writeScreenshot(to: "/tmp/fitnesstracker-landscape-weight.png")

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)

        let numberPad = app.descendants(matching: .any)["setLogging.numberPad"]
        let quickRepsButton = app.buttons["10 reps"]
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 5))
        XCTAssertTrue(quickRepsButton.waitForExistence(timeout: 5))
        XCTAssertTrue(quickRepsButton.isHittable)
        XCTAssertLessThanOrEqual(numberPad.frame.maxY, app.frame.maxY + 2)
        XCTAssertEqual(editorSurface.frame.height, weightEditorFrame.height, accuracy: 1)
        XCTAssertEqual(editorSurface.frame.width, weightEditorFrame.width, accuracy: 2)
        try writeScreenshot(to: "/tmp/fitnesstracker-landscape-reps.png")

        XCUIDevice.shared.orientation = .portrait
        let portraitExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.height > app.frame.width },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [portraitExpectation], timeout: 5), .completed)
    }

    @MainActor
    func testWeightPlatePickerInteractions() throws {
        let screenshotPath = ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_PATH"]
            ?? resolvedScreenshotPath(for: "/tmp/fitnesstracker-weight-plate-picker.png")

        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_ENFORCE_COMPLETION_REQUIREMENT",
            "UI_TEST_DISABLE_ANIMATIONS",
            "UI_TEST_ENABLE_PLATE_ANIMATIONS",
        ]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        let picker = app.descendants(matching: .any)["setLogging.weightPicker"]
        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        let total = app.descendants(matching: .any)["setLogging.weightPicker.total"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))
        XCTAssertTrue(total.waitForExistence(timeout: 8))

        let setRow = app.descendants(matching: .any)["setLogging.row.0"]
        XCTAssertTrue(setRow.waitForExistence(timeout: 5))
        let geometryRepsField = app.descendants(matching: .any)["setLogging.repField.0"]
        let completionButton = app.descendants(matching: .any)["setLogging.completeSetButton.0"]
        XCTAssertGreaterThanOrEqual(weightField.frame.minX, addSetControl.frame.minX)
        XCTAssertLessThanOrEqual(completionButton.frame.maxX, addSetControl.frame.maxX)
        XCTAssertGreaterThanOrEqual(geometryRepsField.frame.width, 44)

        for value in ["45", "25", "10", "5"] {
            let trayPlate = app.descendants(matching: .any)["setLogging.weightPicker.plate.\(value)"]
            XCTAssertTrue(trayPlate.waitForExistence(timeout: 5))
            XCTAssertEqual(trayPlate.label, "Add \(value) pounds")
            XCTAssertGreaterThanOrEqual(trayPlate.frame.width, 44)
            XCTAssertGreaterThanOrEqual(trayPlate.frame.height, 44)
        }

        let clearButton = app.descendants(matching: .any)[
            "setLogging.weightPicker.clearButton"
        ]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5))
        XCTAssertEqual(clearButton.label, "Clear weight")
        XCTAssertGreaterThanOrEqual(clearButton.frame.width, 44)
        XCTAssertGreaterThanOrEqual(clearButton.frame.height, 44)
        XCTAssertFalse(clearButton.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.weightPicker.menu"].exists)

        let tapPlate = app.descendants(matching: .any)["setLogging.weightPicker.plate.5"]
        tapWhenInteractable(tapPlate)
        XCTAssertEqual(total.value as? String, "5")
        XCTAssertTrue(clearButton.isEnabled)
        XCTAssertTrue(
            app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.0"]
                .waitForExistence(timeout: 2)
        )

        tapWhenInteractable(clearButton)
        XCTAssertTrue(waitForValue("0", on: total, timeout: 2))
        XCTAssertTrue(waitForValue("0 pounds, 0 plates", on: dropZone, timeout: 2))
        XCTAssertFalse(clearButton.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.0"].exists)

        drag(
            app.descendants(matching: .any)["setLogging.weightPicker.plate.45"],
            to: dropZone
        )
        XCTAssertTrue(waitForValue("45", on: total, timeout: 5))

        drag(
            app.descendants(matching: .any)["setLogging.weightPicker.plate.25"],
            to: dropZone
        )
        XCTAssertTrue(waitForValue("70", on: total, timeout: 5))

        let secondStackPlate = app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.1"]
        let trayTarget = app.descendants(matching: .any)["setLogging.weightPicker.plate.5"]
        XCTAssertTrue(secondStackPlate.waitForExistence(timeout: 5))
        drag(secondStackPlate, to: trayTarget)
        XCTAssertTrue(waitForValue("45", on: total, timeout: 5))

        drag(
            app.descendants(matching: .any)["setLogging.weightPicker.plate.25"],
            to: dropZone
        )
        XCTAssertTrue(waitForValue("70", on: total, timeout: 5))

        drag(
            app.descendants(matching: .any)["setLogging.weightPicker.plate.10"],
            to: dropZone
        )
        XCTAssertTrue(waitForValue("80", on: total, timeout: 5))

        let smallestPlate = app.descendants(matching: .any)["setLogging.weightPicker.plate.5"]
        XCTAssertTrue(smallestPlate.waitForExistence(timeout: 5))
        tapWhenInteractable(smallestPlate)
        XCTAssertTrue(waitForValue("85", on: total, timeout: 5))
        XCTAssertTrue(waitForValue("85 pounds, 4 plates", on: dropZone, timeout: 5))

        for (index, expectedLabel) in [
            "Remove 25 pounds",
            "Remove 10 pounds",
            "Remove 5 pounds",
        ].enumerated() {
            let visiblePlate = app.descendants(matching: .any)[
                "setLogging.weightPicker.stackPlate.\(index)"
            ]
            XCTAssertTrue(visiblePlate.waitForExistence(timeout: 5))
            XCTAssertEqual(visiblePlate.label, expectedLabel)
        }
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.3"].exists)
        XCTAssertFalse(app.staticTexts["DRAG PLATES HERE TO BUILD YOUR WEIGHT"].exists)
        XCTAssertFalse(
            app.staticTexts[
                "Tip: Drag multiple plates to build your weight. Drag one back to remove it."
            ].exists
        )

        let screenshotData = XCUIScreen.main.screenshot().pngRepresentation
        let screenshotURL = URL(fileURLWithPath: screenshotPath)
        try FileManager.default.createDirectory(
            at: screenshotURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try screenshotData.write(to: screenshotURL)

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.numberPad"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["10 reps"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitnesstracker-number-pad.png")

        tapWhenInteractable(weightField)
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("85", on: total, timeout: 5))
    }

    @MainActor
    func testCaptureWeightPlatePickerAnimation() {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
            "UI_TEST_ENFORCE_COMPLETION_REQUIREMENT",
        ]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        let total = app.descendants(matching: .any)["setLogging.weightPicker.total"]
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))
        XCTAssertTrue(total.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.8)

        for value in ["45", "25", "10"] {
            drag(
                app.descendants(matching: .any)["setLogging.weightPicker.plate.\(value)"],
                to: dropZone
            )
        }

        let fivePlate = app.descendants(matching: .any)["setLogging.weightPicker.plate.5"]
        tapWhenInteractable(fivePlate)
        XCTAssertTrue(waitForValue("85", on: total, timeout: 8))

        let topPlate = app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.2"]
        XCTAssertTrue(topPlate.waitForExistence(timeout: 5))
        drag(topPlate, to: fivePlate)
        XCTAssertTrue(waitForValue("80", on: total, timeout: 8))

        drag(fivePlate, to: dropZone)
        XCTAssertTrue(waitForValue("85", on: total, timeout: 8))

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)

        let tenReps = app.buttons["10 reps"]
        XCTAssertTrue(tenReps.waitForExistence(timeout: 5))
        tapWhenInteractable(tenReps)
        tapWhenInteractable(repsField)

        let completeSet = app.descendants(matching: .any)["setLogging.completeSetButton.0"]
        XCTAssertTrue(completeSet.waitForExistence(timeout: 5))
        tapWhenInteractable(completeSet)

        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.2)

        let save = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        tapWhenInteractable(save)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.8)
    }

    @MainActor
    func testRestoresPendingSessionAfterBackgroundKill() throws {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        XCUIDevice.shared.press(.home)
        app.terminate()

        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testRestoresPendingSessionAfterBackgroundKillForExistingExercise() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_SEED_EXISTING_BENCH_PRESS",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        openBenchPressLoggingForExistingExercise(app)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.row.0"].waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        XCUIDevice.shared.press(.home)
        app.terminate()

        app.launchArguments = ["UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.row.1"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testDoesNotRestorePendingSessionAfterSaveAndKill() throws {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        app.buttons["setLogging.repField.0"].tap()
        app.buttons["10 reps"].tap()
        app.buttons["setLogging.dismissEditorButton"].tap()
        app.descendants(matching: .any)["setLogging.completeSetButton.0"].tap()

        let saveControl = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        tapWhenInteractable(saveControl)

        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()

        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.addSetButton"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeDisplaysWorkoutDurationGroups() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_SEED_WORKOUT_DURATION_GROUPS",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["51 min · 4 exercises"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["10 min · 1 exercise"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["home.workoutRow.Evening Row"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.workoutRow.Lat Pulldown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.workoutRow.Cable Fly"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCaptureSetLoggingEmptyStateScreenshot() throws {
        let screenshotPath = ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_PATH"]
            ?? resolvedScreenshotPath(for: "/tmp/fitnesstracker-ui-test-screenshot.png")

        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        openBenchPressLogging(app)

        let screenshotData = XCUIScreen.main.screenshot().pngRepresentation
        let screenshotURL = URL(fileURLWithPath: screenshotPath)
        let screenshotDirectory = screenshotURL.deletingLastPathComponent()

        try FileManager.default.createDirectory(
            at: screenshotDirectory,
            withIntermediateDirectories: true
        )
        try screenshotData.write(to: screenshotURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: screenshotPath))
    }

    @MainActor
    func testCaptureSetLoggingStopwatchScreenshot() throws {
        let screenshotPath = ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_PATH"]
            ?? resolvedScreenshotPath(for: "/tmp/fitnesstracker-ui-test-screenshot.png")

        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let completeSetControl = app.descendants(matching: .any)["setLogging.completeSetButton.0"]
        XCTAssertTrue(completeSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(completeSetControl)

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].waitForExistence(timeout: 8))
        sleep(2)

        let screenshotData = XCUIScreen.main.screenshot().pngRepresentation
        let screenshotURL = URL(fileURLWithPath: screenshotPath)
        let screenshotDirectory = screenshotURL.deletingLastPathComponent()

        try FileManager.default.createDirectory(
            at: screenshotDirectory,
            withIntermediateDirectories: true
        )
        try screenshotData.write(to: screenshotURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: screenshotPath))
    }

    @MainActor
    func testCaptureHomeWorkoutDurationGroupsScreenshot() throws {
        let screenshotPath = ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_PATH"]
            ?? resolvedScreenshotPath(for: "/tmp/fitnesstracker-ui-test-screenshot.png")

        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_SEED_WORKOUT_DURATION_GROUPS",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["51 min · 4 exercises"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["10 min · 1 exercise"].waitForExistence(timeout: 8))

        let screenshotData = XCUIScreen.main.screenshot().pngRepresentation
        let screenshotURL = URL(fileURLWithPath: screenshotPath)
        let screenshotDirectory = screenshotURL.deletingLastPathComponent()

        try FileManager.default.createDirectory(
            at: screenshotDirectory,
            withIntermediateDirectories: true
        )
        try screenshotData.write(to: screenshotURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: screenshotPath))
    }

    @MainActor
    func testCaptureEditSetLoggingScreenshot() throws {
        let screenshotPath = ProcessInfo.processInfo.environment["UI_TEST_SCREENSHOT_PATH"]
            ?? resolvedScreenshotPath(for: "/tmp/fitnesstracker-ui-test-screenshot.png")

        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        let workoutRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workoutRow.waitForExistence(timeout: 8))
        workoutRow.tap()

        let editButton = app.buttons["Edit"]
        XCTAssertTrue(editButton.waitForExistence(timeout: 5))
        editButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["setLogging.endTimePicker"].waitForExistence(timeout: 8))

        let screenshotData = XCUIScreen.main.screenshot().pngRepresentation
        let screenshotURL = URL(fileURLWithPath: screenshotPath)
        let screenshotDirectory = screenshotURL.deletingLastPathComponent()

        try FileManager.default.createDirectory(
            at: screenshotDirectory,
            withIntermediateDirectories: true
        )
        try screenshotData.write(to: screenshotURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: screenshotPath))
    }

    @MainActor
    func testCaptureSkeuomorphicSettingsScreenshot() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        let settingsButton = app.buttons["home.settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8))
        settingsButton.tap()
        XCTAssertTrue(app.staticTexts["settings.healthkitStatusLabel"].waitForExistence(timeout: 8))
        try writeScreenshot(to: "/tmp/fitnesstracker-skeuomorphic-settings.png")
    }

    @MainActor
    func testCaptureSkeuomorphicExercisePickerScreenshot() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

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
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SKIP_FIRST_TIME_PROMPT",
        ]
        app.launch()

        let workoutRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(workoutRow.waitForExistence(timeout: 8))
        workoutRow.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"]
                .waitForExistence(timeout: 8)
        )
        try writeScreenshot(to: "/tmp/fitnesstracker-skeuomorphic-workout-detail.png")
    }

    @MainActor
    private func assertSetOrderingAndDeletionReindexBehavior(_ app: XCUIApplication) {
        let seededRow = app.buttons["home.workoutRow.Order Check Bench"]
        XCTAssertTrue(seededRow.waitForExistence(timeout: 8))
        seededRow.tap()

        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.40x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"].waitForExistence(timeout: 5))

        app.buttons["Edit"].tap()
        let secondSetRow = app.cells.containing(.any, identifier: "setLogging.row.1").firstMatch
        XCTAssertTrue(secondSetRow.waitForExistence(timeout: 5))
        secondSetRow.swipeLeft()

        let deleteButton = app.buttons["Delete"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))
        deleteButton.tap()

        let saveControl = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(saveControl.waitForExistence(timeout: 8))
        tapWhenInteractable(saveControl)

        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.35x10"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.50x10"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["workoutDetail.setRow.3.50x10"].exists)
    }

    private func openBenchPressLogging(_ app: XCUIApplication) {
        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))
        addWorkoutButton.tap()

        let exerciseInput = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(exerciseInput.waitForExistence(timeout: 5))
        exerciseInput.tap()
        exerciseInput.typeText("Bench Press")

        let suggestionButton = app.buttons.matching(identifier: "addWorkout.suggestion.Bench Press").firstMatch
        XCTAssertTrue(suggestionButton.waitForExistence(timeout: 5))
        suggestionButton.tap()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 10))
        XCTAssertTrue(addSetControl.isHittable || waitForHittable(addSetControl, timeout: 6))
    }

    private func openBenchPressLoggingForExistingExercise(_ app: XCUIApplication) {
        let addWorkoutButton = app.buttons["home.addWorkoutButton"]
        XCTAssertTrue(addWorkoutButton.waitForExistence(timeout: 5))
        addWorkoutButton.tap()

        let exerciseInput = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(exerciseInput.waitForExistence(timeout: 5))
        exerciseInput.tap()
        exerciseInput.typeText("Bench")

        let suggestionButton = app.buttons.matching(identifier: "addWorkout.suggestion.Bench Press").firstMatch
        XCTAssertTrue(suggestionButton.waitForExistence(timeout: 5))
        suggestionButton.tap()

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 10))
        XCTAssertTrue(addSetControl.isHittable || waitForHittable(addSetControl, timeout: 6))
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

    private func drag(_ source: XCUIElement, to destination: XCUIElement) {
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertTrue(destination.waitForExistence(timeout: 5))

        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = destination.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0.35, thenDragTo: end)
    }

    private func waitForValue(
        _ value: String,
        on element: XCUIElement,
        timeout: TimeInterval
    ) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func swipeDownToDismiss(
        from element: XCUIElement,
        startX: CGFloat = 0.35,
        startY: CGFloat = 0.04
    ) {
        pullDownAndRelease(
            from: element,
            distance: 120,
            startX: startX,
            startY: startY
        )
    }

    private func pullDownAndRelease(
        from element: XCUIElement,
        distance: CGFloat,
        startX: CGFloat = 0.35,
        startY: CGFloat = 0.04
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        let start = element.coordinate(
            withNormalizedOffset: CGVector(dx: startX, dy: startY)
        )
        let end = start.withOffset(CGVector(dx: 0, dy: distance))
        start.press(
            forDuration: 0.08,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0.18
        )
    }

    private func waitForDisappearance(
        _ element: XCUIElement,
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func component(named name: String, in value: String) -> Int {
        let prefix = "\(name)="
        guard let component = value
            .split(separator: ";")
            .first(where: { $0.hasPrefix(prefix) })
        else {
            return -1
        }
        return Int(component.dropFirst(prefix.count)) ?? -1
    }

    private func writeScreenshot(to path: String) throws {
        let resolvedPath = resolvedScreenshotPath(for: path)
        let screenshotURL = URL(fileURLWithPath: resolvedPath)
        try FileManager.default.createDirectory(
            at: screenshotURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: screenshotURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: resolvedPath))
    }

    private func resolvedScreenshotPath(for defaultPath: String) -> String {
        guard let outputDirectory = ProcessInfo.processInfo.environment[
            "UI_TEST_SCREENSHOT_DIRECTORY"
        ], !outputDirectory.isEmpty else {
            return defaultPath
        }

        return URL(fileURLWithPath: outputDirectory, isDirectory: true)
            .appendingPathComponent(URL(fileURLWithPath: defaultPath).lastPathComponent)
            .path
    }

}

/// End-to-end checks driven by the same mock history used for the design audit.
final class UIRefinementUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testEditorDockKeepsActiveSetVisible() throws {
        let app = launch(seed: true, animations: true)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)

        let panel = app.otherElements["setLogging.inputAndSavePanel"]
        let editor = app.otherElements["setLogging.editorSurface"]
        let save = app.buttons["setLogging.saveButton"]
        func assertVisible(_ index: Int) {
            let row = app.otherElements["setLogging.row.\(index)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                row.frame.maxY <= panel.frame.minY + 1
                    && row.frame.minY >= app.navigationBars.firstMatch.frame.maxY
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed,
                           "The selected set must stay above the input panel")
            XCTAssertTrue(save.isHittable)
            XCTAssertGreaterThan(save.frame.minY, editor.frame.maxY)
            XCTAssertLessThanOrEqual(save.frame.maxY, panel.frame.maxY)
        }

        tap("setLogging.weightField.3", app)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        try capture("dock-weight", app)
        assertVisible(3)

        // Keeping the active row visible must not prevent manual list scrolling.
        let previousY = app.buttons["setLogging.weightField.3"].frame.minY
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: app.frame.midX, dy: app.navigationBars.firstMatch.frame.maxY + 60))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: app.frame.midX, dy: panel.frame.minY - 20))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertGreaterThan(app.buttons["setLogging.weightField.3"].frame.minY, previousY + 24)
        end.press(forDuration: 0.1, thenDragTo: start)

        tap("setLogging.repField.3", app)
        assertVisible(3)
        tap("12 reps", app)
        try capture("dock-reps", app)

        // Completing the last set creates the next one and scrolls it into view.
        tap("Complete set", app)
        assertVisible(4)
        try capture("dock-next-set", app)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        tap("home.workoutRow.Bench Press", app)
        XCTAssertTrue(app.otherElements["workoutDetail.setRow.1.145x12"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLoggingJourneyAndCapture() throws {
        let app = launch(seed: true)
        try capture("01-home", app)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        // Exact names must remain selectable, including names already in history.
        tap("addWorkout.suggestion.Bench Press", app)
        let save = app.buttons["setLogging.saveButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        try capture("06-logging", app)

        tap("setLogging.weightField.0", app)
        let plate = app.descendants(matching: .any)["setLogging.weightPicker.plate.10"]
        XCTAssertTrue(plate.waitForExistence(timeout: 5))
        plate.tap()
        Thread.sleep(forTimeInterval: 0.5)
        plate.tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "155 pounds")
        try capture("07-plate-picker", app)
        tap("setLogging.dismissEditorButton", app)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.editorSurface"].waitForNonExistence(timeout: 5))

        tap("setLogging.repField.0", app)
        tap("8", app)
        try capture("08-rep-editor", app)
        tap("setLogging.dismissEditorButton", app)
        XCTAssertFalse(save.isEnabled, "Editing values must not silently complete a set")
        tap("setLogging.completeSetButton.0", app)
        tap("setLogging.completeSetButton.1", app)
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].exists)
        try capture("09-completed-sets", app)
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Bench Press", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.155x8"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.155x8"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["workoutDetail.setRow.3.155x8"].exists)
        try capture("10-saved-workout", app)

        tap("workoutDetail.editButton", app)
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.6)
        tap("setLogging.dismissEditorButton", app)
        tap("setLogging.saveButton", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.160x8"].waitForExistence(timeout: 5))
        // A fresh edit gets saved data; cancelling a later edit must not leak its changes.
        tap("workoutDetail.editButton", app)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "160 pounds")
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.5)
        tap("setLogging.dismissEditorButton", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("workoutDetail.editButton", app)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "160 pounds")
    }

    @MainActor
    func testEmptyCustomExerciseAndValidation() throws {
        let app = launch(seed: false)
        XCTAssertTrue(app.staticTexts["home.emptyStateText"].waitForExistence(timeout: 5))
        try capture("12-empty-home", app)
        tap("home.emptyStateAddButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Tempo Split Squat")
        tap("addWorkout.createExerciseButton", app)
        let save = app.buttons["setLogging.saveButton"]
        XCTAssertFalse(save.isEnabled)
        try capture("13-new-exercise", app)
        tap("setLogging.addSetButton", app)
        tap("setLogging.completeSetButton.0", app)
        XCTAssertFalse(save.isEnabled, "A set with zero reps must not complete")
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.numberPad"].waitForExistence(timeout: 5))
        tap("8", app)
        tap("setLogging.dismissEditorButton", app)
        tap("setLogging.completeSetButton.0", app)
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Tempo Split Squat", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.0x8"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.chartEmptyState"].exists)
    }

    @MainActor
    func testHistoryMetricsAndAppearance() throws {
        let app = launch(seed: true)
        XCTAssertTrue(app.staticTexts["4 sets · Top 155 lb × 8"].waitForExistence(timeout: 5))
        tap("home.previousWeekButton", app)
        XCTAssertTrue(app.buttons["home.nextWeekButton"].isEnabled)
        tap("home.nextWeekButton", app)
        XCTAssertFalse(app.buttons["home.nextWeekButton"].isEnabled)
        tap("home.workoutRow.Incline Dumbbell Press", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.42.5x12"].waitForExistence(timeout: 5))
        try capture("14-fractional-weights", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("home.workoutRow.Pull Up", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.0x8"].waitForExistence(timeout: 5))
        try capture("15-bodyweight", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("home.settingsButton", app)
        tap("settings.accent.ocean_blue", app)
        XCTAssertEqual(app.buttons["settings.accentColorMenu"].value as? String, "Ocean Blue")
        tap("settings.doneButton", app)
        tap("home.settingsButton", app)
        XCTAssertEqual(app.buttons["settings.accentColorMenu"].value as? String, "Ocean Blue")
        tap("settings.accent.form_vermilion", app)
    }

    @MainActor
    func testDarkAndLargeTextScreens() throws {
        var app = launch(seed: true, extra: ["UI_TEST_DARK_MODE"])
        try capture("16-dark-home", app)
        tap("home.workoutRow.Bench Press", app)
        try capture("17-dark-detail", app)
        app.terminate()
        app = launch(seed: true, extra: ["UI_TEST_ACCESSIBILITY_TEXT"])
        try capture("18-large-text-home", app)
        tap("home.settingsButton", app)
        try capture("19-large-text-settings", app)
        tap("settings.doneButton", app)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap(); input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        try capture("20-large-text-logging", app)
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
        tap("setLogging.weightField.0", app)
        try capture("dock-large-weight", app)
        let panel = app.otherElements["setLogging.inputAndSavePanel"]
        XCTAssertLessThanOrEqual(app.buttons["setLogging.weightField.0"].frame.maxY, panel.frame.minY)
        tap("setLogging.repField.0", app)
        try capture("dock-large-reps", app)
        XCTAssertTrue(app.buttons["Complete set"].isHittable)
        XCTAssertLessThanOrEqual(app.buttons["Complete set"].frame.maxY, app.buttons["setLogging.saveButton"].frame.minY)
    }

    @MainActor
    func testLongNameCardioAndOnboardingScreens() throws {
        var app = launch(seed: true)
        let longName = app.buttons["home.workoutRow.Bulgarian Split Squat — Dumbbells"]
        for _ in 0..<4 where !longName.isHittable { app.swipeUp() }
        XCTAssertTrue(longName.isHittable)
        try capture("21-long-name-history", app)
        longName.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.30x12"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let run = app.buttons["home.workoutRow.Morning Run"]
        for _ in 0..<10 where !run.isHittable { app.swipeUp() }
        XCTAssertTrue(run.isHittable)
        run.tap()
        XCTAssertTrue(app.staticTexts["miles"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["workoutDetail.editButton"].exists)
        try capture("22-cardio-detail", app)
        app.terminate()
        app = launch(seed: false, extra: ["UI_TEST_FORCE_ONBOARDING"])
        XCTAssertTrue(app.buttons["onboarding.notNowButton"].waitForExistence(timeout: 5))
        try capture("23-onboarding", app)
        tap("onboarding.notNowButton", app)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 5))
    }

    private func launch(seed: Bool, extra: [String] = [], animations: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
            + (animations ? [] : ["UI_TEST_DISABLE_ANIMATIONS"])
            + (extra.contains("UI_TEST_FORCE_ONBOARDING") ? [] : ["UI_TEST_COMPLETE_ONBOARDING"])
            + (seed ? ["UI_TEST_SEED_DESIGN_AUDIT"] : []) + extra
        app.launch()
        return app
    }

    private func tap(_ identifier: String, _ app: XCUIApplication) {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        let exists = element.waitForExistence(timeout: 8)
        if !exists { print(app.debugDescription) }
        XCTAssertTrue(exists, "Missing \(identifier)")
        XCTAssertTrue(element.isHittable, "Unreachable \(identifier)")
        element.tap()
    }

    private func capture(_ name: String, _ app: XCUIApplication) throws {
        Thread.sleep(forTimeInterval: 0.5)
        let directory = URL(fileURLWithPath: "/tmp/fitness-ui-review")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension UIRefinementUITests {
    @MainActor
    func testDemoInteractionRecording() throws {
        XCUIDevice.shared.orientation = .portrait
        let stageURL = URL(fileURLWithPath: "/tmp/fitness-ui-review/demo-stages.txt")
        try Data().write(to: stageURL)
        func stage(_ title: String) throws {
            let line = "\(Date().timeIntervalSince1970)|\(title)\n"
            let handle = try FileHandle(forWritingTo: stageURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
            Thread.sleep(forTimeInterval: 0.9)
        }
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SEED_DESIGN_AUDIT", "UI_TEST_SKIP_FIRST_TIME_PROMPT"]
        app.launch()
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        try stage("Workout history")
        tap("home.workoutRow.Bench Press", app)
        try stage("Sets and progress")
        app.segmentedControls["workoutDetail.historyRange"].buttons["3M"].tap()
        Thread.sleep(forTimeInterval: 0.6)
        app.segmentedControls["workoutDetail.historyRange"].buttons["1M"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("home.addWorkoutButton", app)
        try stage("Find an exercise")
        let input = app.textFields["addWorkout.exerciseInput"]
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        tap("setLogging.weightField.0", app)
        try stage("Adjust weight with plates")
        let plate = app.descendants(matching: .any)["setLogging.weightPicker.plate.10"]
        plate.tap()
        Thread.sleep(forTimeInterval: 0.5)
        plate.tap()
        Thread.sleep(forTimeInterval: 0.8)
        tap("setLogging.dismissEditorButton", app)
        tap("setLogging.repField.0", app)
        try stage("Set reps")
        tap("8", app)
        tap("setLogging.dismissEditorButton", app)
        tap("setLogging.completeSetButton.0", app)
        tap("setLogging.completeSetButton.1", app)
        try stage("Complete sets and save")
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Bench Press", app)
        tap("workoutDetail.editButton", app)
        try stage("Edit a saved workout")
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.6)
        tap("setLogging.dismissEditorButton", app)
        tap("setLogging.saveButton", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("home.settingsButton", app)
        try stage("Choose an accent")
        tap("settings.accent.ocean_blue", app)
        Thread.sleep(forTimeInterval: 0.7)
        tap("settings.accent.form_vermilion", app)
        tap("settings.doneButton", app)
        try stage("Workout saved")
        try stage("END")
    }
}

extension UIRefinementUITests {
    @MainActor
    func testUnavailableRecommendationsOfferManualLogging() throws {
        let app = launch(seed: false)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap(); input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        tap("setLogging.aiEmptyStateGenerateButton", app)
        // Apple Intelligence is unavailable in this simulator; the failure must be actionable.
        let alert = app.alerts["Couldn't create sets"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        try capture("24-recommendations-unavailable", app)
        alert.buttons["OK"].tap()
        tap("setLogging.addSetButton", app)
        XCTAssertTrue(app.buttons["setLogging.repField.0"].waitForExistence(timeout: 5))
    }
}
