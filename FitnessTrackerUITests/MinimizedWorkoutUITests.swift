import XCTest

final class MinimizedWorkoutUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testSwipeDownMinimizesAndResumingPreservesSetsAndRestTime() throws {
        let app = launchFreshApp()
        openLogger("Bench Press", in: app)
        tap("setLogging.repField.0", in: app)
        tap("12 reps", in: app)
        tap("Complete set", in: app)
        dismissLoggingEditor(app)

        let rest = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        let restBefore = try restSeconds(rest)
        let leavingAt = Date()

        // Exercise the native presentation gesture, independently of the
        // toolbar's accessible minimize action and the keypad's own drag.
        let navigationBar = app.navigationBars["Bench Press"]
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
        let start = navigationBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.1)

        let bubble = resumeButton("Bench Press", in: app)
        XCTAssertTrue(bubble.waitForExistence(timeout: 8), "Swiping down must park the workout")
        assertHittable(bubble, message: "The minimized workout must be tappable after the sheet closes")
        XCTAssertTrue(app.buttons["setLogging.saveButton"].waitForNonExistence(timeout: 5))
        assertCircularLauncher(bubble, in: app)
        XCTAssertFalse(workoutPicker(in: app).exists)
        try capture("single-minimized-workout")

        bubble.tap()
        assertValue("12 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("135 pounds", of: app.buttons["setLogging.weightField.0"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        assertValue("Not completed", of: app.staticTexts["setLogging.setStatus.1"])
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        let elapsedAway = Int(Date().timeIntervalSince(leavingAt))
        XCTAssertGreaterThanOrEqual(
            try restSeconds(rest), restBefore + max(0, elapsedAway - 2),
            "The rest stopwatch must continue while the workout is minimized"
        )
        try capture("resumed-workout")
    }

    @MainActor
    func testMinimizedWorkoutResumesFromWorkoutDetail() throws {
        let app = launchFreshApp()
        openLogger("Back Squat", in: app)
        completeSet(0, in: app)
        tap("setLogging.minimizeButton", in: app)
        assertParkedExercises(["Back Squat"], in: app)

        app.buttons["home.workoutRow.Bench Press"].firstMatch.tap()
        assertHittable(app.buttons["workoutDetail.editButton"], message: "History detail must retain Edit")
        assertHittable(resumeButton("Back Squat", in: app), message: "The parked workout must remain available in detail")
        try capture("single-minimized-workout-detail")
        tapResume("Back Squat", in: app)
        XCTAssertTrue(app.staticTexts["Back Squat"].waitForExistence(timeout: 5))
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
    }

    @MainActor
    func testSupersetDraftsSurviveRelaunchAndSaveOrDiscardIndependently() throws {
        let app = launchFreshApp()

        // Closing an untouched picker should not leave a meaningless bubble.
        tap("home.addWorkoutButton", in: app)
        tap("addWorkout.closeButton", in: app)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 5))
        assertNoParkedExercises(in: app)

        openLogger("Bench Press", in: app)
        completeSet(0, in: app)
        tap("setLogging.minimizeButton", in: app)
        XCTAssertTrue(resumeButton("Bench Press", in: app).waitForExistence(timeout: 8))

        openLogger("Back Squat", in: app)
        tap("setLogging.repField.0", in: app)
        tap("15 reps", in: app)
        tap("Complete set", in: app)
        dismissLoggingEditor(app)
        tap("setLogging.minimizeButton", in: app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)
        try capture("superset-collapsed-icon")
        openWorkoutPicker(["Bench Press", "Back Squat"], in: app)
        try capture("superset-inline-picker")

        // A second tap closes the picker without resuming an exercise or
        // navigating away from the current workout history view.
        tap("home.workoutSwitcherButton", in: app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)

        openWorkoutPicker(["Bench Press", "Back Squat"], in: app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)

        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let launcher = app.buttons["home.workoutSwitcherButton"]
            return XCUIDevice.shared.orientation == .landscapeLeft
                && launcher.isHittable && app.frame.contains(launcher.frame)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 8), .completed,
                       "The collapsed icon must stay visible and tappable after rotation")
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)
        try capture("superset-collapsed-icon-landscape")
        openWorkoutPicker(["Bench Press", "Back Squat"], in: app)
        try capture("superset-inline-picker-landscape")

        XCUIDevice.shared.orientation = .portrait
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            XCUIDevice.shared.orientation == .portrait
                && ["Bench Press", "Back Squat"].allSatisfy { name in
                    let row = self.resumeButton(name, in: app)
                    return row.isHittable && app.frame.contains(row.frame)
                }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 8), .completed,
                       "The inline choices must remain reachable when rotating with the picker open")
        tap("home.workoutSwitcherButton", in: app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)

        relaunchPreservingData(app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)
        XCTAssertFalse(app.buttons["setLogging.saveButton"].exists, "Minimized drafts must remain minimized on launch")

        tapResume("Back Squat", in: app)
        assertValue("15 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].waitForExistence(timeout: 5))
        tap("setLogging.minimizeButton", in: app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)

        tapResume("Bench Press", in: app)
        assertValue("10 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        tap("setLogging.saveButton", in: app)
        assertParkedExercises(["Back Squat"], in: app)
        XCTAssertTrue(resumeButton("Bench Press", in: app).waitForNonExistence(timeout: 5),
                      "Saving one exercise must remove only that draft")

        relaunchPreservingData(app)
        assertParkedExercises(["Back Squat"], in: app)
        XCTAssertFalse(resumeButton("Bench Press", in: app).exists, "A saved workout must not reappear as a draft")

        let squat = resumeButton("Back Squat", in: app)
        squat.press(forDuration: 1)
        let discard = app.buttons["Discard workout"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        let confirm = app.buttons["Discard workout"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(squat.waitForNonExistence(timeout: 5))
        assertNoParkedExercises(in: app)

        relaunchPreservingData(app)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        XCTAssertFalse(resumeButton("Back Squat", in: app).exists, "Discarded drafts must stay removed after relaunch")
        XCTAssertFalse(app.buttons["setLogging.saveButton"].exists)
    }

    @MainActor
    func testActiveWorkoutRestoresWithoutLosingMinimizedSupersetDraft() throws {
        let app = launchFreshApp()
        openLogger("Bench Press", in: app)
        completeSet(0, in: app)
        tap("setLogging.minimizeButton", in: app)
        XCTAssertTrue(resumeButton("Bench Press", in: app).waitForExistence(timeout: 8))

        openLogger("Back Squat", in: app)
        tap("setLogging.repField.0", in: app)
        tap("15 reps", in: app)
        dismissLoggingEditor(app)
        relaunchPreservingData(app, expectsActiveLogger: true)

        XCTAssertTrue(app.staticTexts["Back Squat"].waitForExistence(timeout: 8))
        assertValue("15 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("Not completed", of: app.staticTexts["setLogging.setStatus.0"])
        tap("setLogging.minimizeButton", in: app)
        assertParkedExercises(["Bench Press", "Back Squat"], in: app)

        tapResume("Bench Press", in: app)
        assertValue("10 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDiscardActiveWorkoutKeepsOtherDraftAndDoesNotRestore() throws {
        let app = launchFreshApp()
        let originalSquatHistoryCount = app.buttons.matching(identifier: "home.workoutRow.Back Squat").count

        openLogger("Bench Press", in: app)
        tap("setLogging.repField.0", in: app)
        tap("12 reps", in: app)
        tap("Complete set", in: app)
        dismissLoggingEditor(app)
        let rest = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        let benchRestBefore = try restSeconds(rest)
        let leavingBenchAt = Date()
        tap("setLogging.minimizeButton", in: app)
        assertParkedExercises(["Bench Press"], in: app)

        openLogger("Back Squat", in: app)
        completeSet(0, in: app)
        tap("setLogging.repField.1", in: app)
        tap("15 reps", in: app)
        let editor = repetitionEditor(in: app)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))

        // Discard stays available while an input editor is open. Cancelling
        // its confirmation must preserve both the edits and the editor focus.
        tap("setLogging.moreButton", in: app)
        tap("setLogging.discardButton", in: app)
        let discardAlert = app.alerts["Discard this workout?"]
        // Native alerts can expose a button and its child with the same ID.
        let keepLogging = discardAlert.buttons.matching(identifier: "setLogging.keepLoggingButton").firstMatch
        let confirmDiscard = discardAlert.buttons.matching(identifier: "setLogging.confirmDiscardButton").firstMatch
        XCTAssertTrue(discardAlert.waitForExistence(timeout: 5))
        try capture("active-workout-discard-confirmation")
        assertHittable(keepLogging, message: "Keep logging must be reachable in the discard alert")
        keepLogging.tap()
        XCTAssertTrue(discardAlert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        assertHittable(app.buttons["15 reps"], message: "Keep logging must leave the current editor usable")
        assertValue("15 reps", of: app.buttons["setLogging.repField.1"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        assertValue("Not completed", of: app.staticTexts["setLogging.setStatus.1"])

        tap("setLogging.moreButton", in: app)
        tap("setLogging.discardButton", in: app)
        assertHittable(confirmDiscard, message: "Discard workout must be reachable in the discard alert")
        confirmDiscard.tap()
        XCTAssertTrue(app.buttons["setLogging.saveButton"].waitForNonExistence(timeout: 8),
                      "Discard must close the entire logging sheet")
        XCTAssertFalse(app.textFields["addWorkout.exerciseInput"].exists,
                       "Discard must return home instead of returning to the exercise picker")
        assertParkedExercises(["Bench Press"], in: app)
        XCTAssertFalse(resumeButton("Back Squat", in: app).exists,
                       "A discarded active logger must not be parked by sheet dismissal")
        XCTAssertEqual(app.buttons.matching(identifier: "home.workoutRow.Back Squat").count,
                       originalSquatHistoryCount, "Discard must not save its completed sets to history")
        relaunchPreservingData(app)
        assertParkedExercises(["Bench Press"], in: app)
        XCTAssertFalse(app.buttons["setLogging.saveButton"].exists,
                       "The discarded workout must not restore as an active logger")
        XCTAssertFalse(resumeButton("Back Squat", in: app).exists)
        XCTAssertEqual(app.buttons.matching(identifier: "home.workoutRow.Back Squat").count,
                       originalSquatHistoryCount)

        tapResume("Bench Press", in: app)
        assertValue("12 reps", of: app.buttons["setLogging.repField.0"])
        assertValue("135 pounds", of: app.buttons["setLogging.weightField.0"])
        assertValue("Completed", of: app.staticTexts["setLogging.setStatus.0"])
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(
            try restSeconds(rest), benchRestBefore + max(0, Int(Date().timeIntervalSince(leavingBenchAt)) - 2),
            "Discarding another workout must not stop or reset the parked workout's rest timer"
        )
    }

    @MainActor
    private func launchFreshApp() -> XCUIApplication {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_SEED_DESIGN_AUDIT",
            "UI_TEST_DISABLE_ANIMATIONS",
            "UI_TEST_DARK_MODE",
        ])
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 10))
        return app
    }

    private func openLogger(_ name: String, in app: XCUIApplication) {
        tap("home.addWorkoutButton", in: app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText(name)
        tap("addWorkout.suggestion.\(name)", in: app)
        XCTAssertTrue(app.buttons["setLogging.repField.0"].waitForExistence(timeout: 8))
    }

    private func tap(_ identifier: String, in app: XCUIApplication) {
        let element = app.buttons[identifier]
        assertHittable(element, message: "Unreachable \(identifier)")
        element.tap()
    }

    private func assertHittable(_ element: XCUIElement, message: String) {
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true"),
            object: element
        )
        let result = XCTWaiter.wait(for: [hittable], timeout: 8)
        if result != .completed {
            print(XCUIApplication().debugDescription)
        }
        XCTAssertEqual(result, .completed, message)
    }

    private func resumeButton(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["home.resumeWorkout.\(name)"]
    }

    private func workoutPicker(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["home.workoutSwitcherPicker"]
    }

    private func tapResume(_ name: String, in app: XCUIApplication) {
        let switcher = app.buttons["home.workoutSwitcherButton"]
        if switcher.exists && !workoutPicker(in: app).exists {
            tap("home.workoutSwitcherButton", in: app)
        }
        tap("home.resumeWorkout.\(name)", in: app)
        XCTAssertTrue(app.buttons["setLogging.repField.0"].waitForExistence(timeout: 8))
    }

    private func assertNoParkedExercises(in app: XCUIApplication) {
        let launcher = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier == %@", "home.resumeWorkout.", "home.workoutSwitcherButton"
        )).firstMatch
        XCTAssertTrue(launcher.waitForNonExistence(timeout: 5))
    }

    private func assertParkedExercises(_ names: [String], in app: XCUIApplication) {
        XCTAssertTrue(workoutPicker(in: app).waitForNonExistence(timeout: 5),
                      "Minimized workouts must default to one collapsed icon")
        XCTAssertFalse(app.buttons["home.addSupersetExerciseButton"].exists,
                       "The add-exercise action belongs inside the expanded picker")
        if names.count == 1, let name = names.first {
            let launcher = resumeButton(name, in: app)
            assertHittable(launcher, message: "A single minimized exercise must resume directly")
            assertCircularLauncher(launcher, in: app)
            XCTAssertFalse(app.buttons["home.workoutSwitcherButton"].exists)
        } else {
            let launcher = app.buttons["home.workoutSwitcherButton"]
            assertHittable(launcher, message: "Multiple minimized exercises must share one launcher")
            XCTAssertEqual(app.buttons.matching(identifier: "home.workoutSwitcherButton").count, 1)
            XCTAssertEqual(launcher.value as? String, "\(names.count) workouts in progress")
            assertCircularLauncher(launcher, in: app)
            for name in names {
                XCTAssertFalse(resumeButton(name, in: app).exists,
                               "Individual exercise rows must stay hidden until the picker opens")
            }
        }
        assertHittable(app.buttons["home.addWorkoutButton"], message: "The home add button must be reachable after minimization")
    }

    private func assertCircularLauncher(_ launcher: XCUIElement, in app: XCUIApplication) {
        XCTAssertEqual(launcher.frame.width, launcher.frame.height, accuracy: 8,
                       "The minimized launcher should be a circular icon, not an expanded card")
        XCTAssertGreaterThanOrEqual(min(launcher.frame.width, launcher.frame.height), 44,
                                    "The icon must retain an accessible touch target")
        XCTAssertTrue(app.frame.contains(launcher.frame), "The launcher must fit within the current view")

        // Detect the current toolbar orientation from its actions, including after rotation.
        let add = app.buttons["home.addWorkoutButton"].frame
        let settings = app.buttons["home.settingsButton"].frame
        if abs(add.midY - settings.midY) > abs(add.midX - settings.midX) {
            XCTAssertEqual(launcher.frame.width, 48, accuracy: 4)
            XCTAssertEqual(launcher.frame.midX, add.midX, accuracy: 3)
            XCTAssertGreaterThan(launcher.frame.midY, app.frame.minY + app.frame.height * 0.75,
                                 "The launcher belongs near the bottom of the vertical toolbar")
        } else {
            XCTAssertEqual(launcher.frame.width, 64, accuracy: 4)
        }
    }

    private func openWorkoutPicker(_ names: [String], in app: XCUIApplication) {
        tap("home.workoutSwitcherButton", in: app)
        XCTAssertTrue(workoutPicker(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setLogging.saveButton"].exists,
                       "Opening the picker must not start a logger before an exercise is chosen")
        XCTAssertFalse(app.textFields["addWorkout.exerciseInput"].exists,
                       "Choosing an existing workout should stay in the current view")
        for name in names {
            let row = resumeButton(name, in: app)
            assertHittable(row, message: "The inline picker must offer \(name)")
            XCTAssertTrue(app.frame.contains(row.frame), "Each choice must fit within the current view")
        }
        assertHittable(app.buttons["home.addSupersetExerciseButton"],
                       message: "The expanded picker must keep the add-exercise action available")
    }

    private func assertValue(_ value: String, of element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        XCTAssertEqual(element.value as? String, value)
    }

    private func restSeconds(_ element: XCUIElement) throws -> Int {
        let text = try XCTUnwrap(element.value as? String)
        let components = text.split(separator: ":").compactMap { Int($0) }
        XCTAssertTrue((2...3).contains(components.count), "Unexpected rest time: \(text)")
        return components.reduce(0) { $0 * 60 + $1 }
    }

    @MainActor
    private func relaunchPreservingData(_ app: XCUIApplication, expectsActiveLogger: Bool = false) {
        backgroundAndTerminate(app)
        app.launchArguments = [
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_DISABLE_ANIMATIONS",
            "UI_TEST_DARK_MODE",
        ]
        app.launch()
        if expectsActiveLogger {
            XCTAssertTrue(app.buttons["setLogging.repField.0"].waitForExistence(timeout: 12))
        } else {
            XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 10))
        }
    }

    private func capture(_ name: String) throws {
        try writeScreenshot(to: "/tmp/fitness-minimized-review/\(name).png", attachmentName: name)
    }
}
