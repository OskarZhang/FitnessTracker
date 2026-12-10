import XCTest

extension FitnessTrackerUITests {
    @MainActor
    func testInteractiveShadowsFollowHeldFingerWithoutTakingTheGesture() {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SHADOW_PROBE",
        ])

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
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SHADOW_PROBE",
        ])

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
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SHADOW_PROBE",
        ])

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
        XCTAssertFalse(app.buttons["workoutDetail.editButton"].exists)
    }

    @MainActor
    func testCaptureInteractiveShadowLighting() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_ORDERING",
            "UI_TEST_SHADOW_PROBE",
        ]
        app.launchEnvironment["UI_TEST_SHADOW_OVERRIDE"] = "0.82,0.24"
        app.launch()

        let probe = app.descendants(matching: .any)["app.shadowInteractionProbe"]
        XCTAssertTrue(probe.waitForExistence(timeout: 8))
        XCTAssertTrue((probe.value as? String ?? "").hasPrefix("active;"))
        try writeScreenshot(to: "/tmp/fitnesstracker-interactive-shadows.png", allowPathOverride: true)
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
}
