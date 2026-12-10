import XCTest

/// End-to-end checks driven by the same mock history used for the design audit.
final class UIRefinementUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testKeypadCompletionCanBeUndoneWithoutLosingReps() throws {
        let app = launch(seed: true)
        openExerciseLogging(app, exerciseName: "Back Squat")
        let save = app.buttons["setLogging.saveButton"]
        let status = app.staticTexts["setLogging.setStatus.0"]
        XCTAssertEqual(save.label, "Save workout")
        XCTAssertFalse(save.isEnabled)
        XCTAssertEqual(status.value as? String, "Not completed")
        let row = app.descendants(matching: .any)["setLogging.row.0"]
        let initialHeight = row.frame.height
        let weight = app.buttons["setLogging.weightField.0"]
        let initialWeightX = weight.frame.minX
        tapWhenInteractable(app.buttons["setLogging.repField.0"])
        tapWhenInteractable(app.buttons["Complete set"])
        XCTAssertEqual(status.value as? String, "Completed")
        try capture("set-completed-next-focused")
        dismissLoggingEditor(app)
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(status.label, "Set 1")
        XCTAssertEqual(status.value as? String, "Completed")
        XCTAssertEqual(row.frame.height, initialHeight, accuracy: 1)
        XCTAssertEqual(weight.frame.minX, initialWeightX, accuracy: 1)
        try capture("set-status")

        tap("setLogging.repField.0", app)
        XCTAssertTrue(app.buttons["Complete set"].isHittable)
        try capture("set-status-keypad")
        XCTAssertTrue(save.isHittable)
        let more = app.buttons["setLogging.moreButton"].frame
        let minimize = app.buttons["setLogging.minimizeButton"].frame
        if more.minY > minimize.maxY {
            XCTAssertEqual(save.frame.midX, more.midX, accuracy: 2)
            XCTAssertGreaterThan(save.frame.minY, more.maxY)
        }
        tap("setLogging.repField.0", app)

        row.swipeRight()
        if app.buttons["Undo"].exists { app.buttons["Undo"].tap() }
        XCTAssertEqual(status.value as? String, "Not completed")
        XCTAssertEqual(app.buttons["setLogging.repField.0"].value as? String, "10 reps")
        XCTAssertFalse(save.isEnabled)
    }

    @MainActor
    func testLoggingJourneyAndCapture() throws {
        let app = launch(seed: true)
        try capture("01-home")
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
        try capture("06-logging")

        tap("setLogging.weightField.0", app)
        let plate = app.descendants(matching: .any)["setLogging.weightPicker.plate.10"]
        XCTAssertTrue(plate.waitForExistence(timeout: 5))
        plate.tap()
        Thread.sleep(forTimeInterval: 0.5)
        plate.tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "155 pounds")
        try capture("07-plate-picker")
        dismissLoggingEditor(app)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.editorSurface"].waitForNonExistence(timeout: 5))

        tap("setLogging.repField.0", app)
        tap("8", app)
        try capture("08-rep-editor")
        dismissLoggingEditor(app)
        XCTAssertFalse(save.isEnabled, "Editing values must not silently complete a set")
        completeSet(0, in: app)
        completeSet(1, in: app)
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["setLogging.stopwatchStatus"].exists)
        try capture("09-completed-sets")
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Bench Press", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.155x8"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.2.155x8"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["workoutDetail.setRow.3.155x8"].exists)
        try capture("10-saved-workout")

        tap("workoutDetail.editButton", app)
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.6)
        dismissLoggingEditor(app)
        tap("setLogging.saveButton", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.160x8"].waitForExistence(timeout: 5))
        // A fresh edit gets saved data; cancelling a later edit must not leak its changes.
        tap("workoutDetail.editButton", app)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "160 pounds")
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.5)
        dismissLoggingEditor(app)
        tap("setLogging.cancelEditButton", app)
        tap("workoutDetail.editButton", app)
        XCTAssertEqual(app.buttons["setLogging.weightField.0"].value as? String, "160 pounds")
    }

    @MainActor
    func testEmptyCustomExerciseAndValidation() throws {
        let app = launch(seed: false)
        XCTAssertTrue(app.staticTexts["home.emptyStateText"].waitForExistence(timeout: 5))
        try capture("12-empty-home")
        tap("home.emptyStateAddButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Tempo Split Squat")
        tap("addWorkout.createExerciseButton", app)
        let save = app.buttons["setLogging.saveButton"]
        XCTAssertFalse(save.isEnabled)
        try capture("13-new-exercise")
        tap("setLogging.addSetButton", app)
        tap("setLogging.repField.0", app)
        XCTAssertTrue(repetitionEditor(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete set"].isEnabled)
        XCTAssertFalse(save.isEnabled, "A set with zero reps must not complete")
        tap("8", app)
        tap("Complete set", app)
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Tempo Split Squat", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.0x8"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.chartEmptyState"].exists)
    }

    @MainActor
    func testWeeklyCardsSnapToSameBoundsAndStopAtCurrentWeek() throws {
        let app = launch(seed: true, animations: true)
        let elements = app.descendants(matching: .any)
        let pager = elements["home.weekPager"]
        let current = elements["home.weekCard.0"]
        let workout = app.buttons["home.workoutRow.Bench Press"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 5))
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertTrue(workout.waitForExistence(timeout: 5))
        let initial = current.frame
        XCTAssertGreaterThan(initial.width, 0)
        try capture("week-current")
        // On Duo the list's accessibility frame extends under the vertical toolbar.
        let row = workout.frame
        let viewport = pager.frame
        XCTAssertEqual(initial.minX, max(row.minX, viewport.minX), accuracy: 1)
        XCTAssertEqual(initial.maxX, min(row.maxX, viewport.maxX), accuracy: 1)

        // Stay inside the pager, clear of the screen edge and Duo's action bar.
        let left = pager.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let right = pager.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        func swipe(_ start: XCUICoordinate, to end: XCUICoordinate, expecting offset: Int,
                   velocity: XCUIGestureVelocity = .default, hold: TimeInterval = 0) {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: hold)
            let card = elements["home.weekCard.\(offset)"]
            let snapped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard card.exists else { return false }
                let frame = card.frame
                return abs(frame.minX - initial.minX) <= 1 && abs(frame.maxX - initial.maxX) <= 1
                    && abs(frame.width - initial.width) <= 1
            }, object: nil)
            let result = XCTWaiter.wait(for: [snapped], timeout: 5)
            if result != .completed {
                try? capture("week-misaligned")
            }
            XCTAssertEqual(result, .completed,
                           "Week \(offset) must settle at \(initial). Actual frame \(card.exists ? card.frame : .zero)")
        }

        swipe(left, to: right, expecting: -1)
        try capture("week-previous")
        swipe(left, to: right, expecting: -2, velocity: .fast)
        let partial = pager.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.5))
        swipe(left, to: partial, expecting: -2, velocity: .slow, hold: 0.25)
        swipe(right, to: left, expecting: -1)
        swipe(right, to: left, expecting: 0)
        swipe(right, to: left, expecting: 0) // A future week must never become the selected page.
    }

    @MainActor
    func testWeeklyPagingKeepsSelectedWeekAcrossRotation() throws {
        let app = launch(seed: true, animations: true)
        defer { XCUIDevice.shared.orientation = .portrait }
        let elements = app.descendants(matching: .any)
        let current = elements["home.weekCard.0"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        let initial = current.frame
        current.swipeRight()
        let previous = elements["home.weekCard.-1"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertEqual(previous.frame.minX, initial.minX, accuracy: 1)

        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: nil)
        guard XCTWaiter.wait(for: [landscape], timeout: 5) == .completed else {
            throw XCTSkip("This check requires a landscape viewport")
        }
        try capture("week-landscape")
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertTrue(previous.isHittable, "Expected last week in view. Card \(previous.frame), screen \(app.frame)")
        XCTAssertGreaterThanOrEqual(previous.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(previous.frame.maxX, app.frame.maxX)

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertEqual(previous.frame.minX, initial.minX, accuracy: 1)
        XCTAssertEqual(previous.frame.maxX, initial.maxX, accuracy: 1)
    }

    @MainActor
    func testHistoryMetricsAndAppearance() throws {
        let app = launch(seed: true)
        XCTAssertTrue(app.staticTexts["4 sets · Top 155 lb × 8"].waitForExistence(timeout: 5))
        tap("home.workoutRow.Incline Dumbbell Press", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.42.5x12"].waitForExistence(timeout: 5))
        try capture("14-fractional-weights")
        showHistory(app)
        tap("home.workoutRow.Pull Up", app)
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.0x8"].waitForExistence(timeout: 5))
        try capture("15-bodyweight")
        showHistory(app)
        tap("home.settingsButton", app)
        tap("settings.accent.ocean_blue", app)
        XCTAssertEqual(app.buttons["settings.accentColorMenu"].value as? String, "Ocean Blue")
        tap("settings.doneButton", app)
        tap("home.settingsButton", app)
        XCTAssertEqual(app.buttons["settings.accentColorMenu"].value as? String, "Ocean Blue")
        tap("settings.accent.form_vermilion", app)
    }

    @MainActor
    func testExerciseIconOverridePersistsAndCanReset() throws {
        let app = launch(seed: true, extra: ["UI_TEST_ICON_MODEL_UNAVAILABLE"])
        let icon = app.buttons["workoutDetail.iconButton"]

        tap("home.workoutRow.Bench Press", app)
        expectIcon("Barbell", in: app)
        icon.tap()
        XCTAssertTrue(app.buttons["exerciseIcon.dumbbell"].waitForExistence(timeout: 5))
        try capture("exercise-icon-chooser")
        tap("exerciseIcon.dumbbell", app)
        expectIcon("Dumbbell", in: app)
        showHistory(app)
        try capture("exercise-icon-history")

        relaunchWithoutIconModel(app)
        tap("home.workoutRow.Bench Press", app)
        expectIcon("Dumbbell", in: app)
        icon.tap()
        tap("exerciseIcon.automatic", app)
        expectIcon("Barbell", in: app)
    }

    @MainActor
    func testModelIconPersistsAcrossRelaunchAndManualOverride() {
        let app = launch(seed: true, extra: ["UI_TEST_ICON_MODEL_KETTLEBELL"])
        tap("home.workoutRow.Bench Press", app)
        // The catalog suggests a barbell, so only the model can supply this choice.
        expectIcon("Kettlebell", in: app)

        relaunchWithoutIconModel(app)
        tap("home.workoutRow.Bench Press", app)
        expectIcon("Kettlebell", in: app)
        tap("workoutDetail.iconButton", app)
        tap("exerciseIcon.dumbbell", app)
        expectIcon("Dumbbell", in: app)
        tap("workoutDetail.iconButton", app)
        tap("exerciseIcon.automatic", app)
        expectIcon("Kettlebell", in: app)
    }

    @MainActor
    private func relaunchWithoutIconModel(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = ["UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_DISABLE_ANIMATIONS", "UI_TEST_ICON_MODEL_UNAVAILABLE"]
        app.launch()
    }

    @MainActor
    private func expectIcon(_ name: String, in app: XCUIApplication) {
        let expected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", name),
            object: app.buttons["workoutDetail.iconButton"]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 5), .completed, "Expected exercise icon \(name)")
    }

    @MainActor
    func testDarkAndLargeTextScreens() throws {
        var app = launch(seed: true, extra: ["UI_TEST_DARK_MODE"])
        try capture("16-dark-home")
        tap("home.workoutRow.Bench Press", app)
        try capture("17-dark-detail")
        app.terminate()
        app = launch(seed: true, extra: ["UI_TEST_ACCESSIBILITY_TEXT"])
        try capture("18-large-text-home")
        tap("home.settingsButton", app)
        try capture("19-large-text-settings")
        tap("settings.doneButton", app)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap(); input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        try capture("20-large-text-logging")
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
        tap("setLogging.weightField.0", app)
        try capture("dock-large-weight")
        let panel = app.otherElements["setLogging.editorPane"]
        XCTAssertFalse(app.buttons["setLogging.weightField.0"].frame.insetBy(dx: 1, dy: 1).intersects(panel.frame))
        tap("setLogging.repField.0", app)
        try capture("dock-large-reps")
        XCTAssertTrue(app.buttons["Complete set"].isHittable)
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
        XCTAssertTrue(app.frame.contains(app.buttons["Complete set"].frame))
    }

    @MainActor
    func testLongNameCardioAndOnboardingScreens() throws {
        var app = launch(seed: true)
        let longName = app.buttons["home.workoutRow.Bulgarian Split Squat — Dumbbells"]
        for _ in 0..<4 where !longName.isHittable { app.swipeUp() }
        XCTAssertTrue(longName.isHittable)
        try capture("21-long-name-history")
        longName.tap()
        XCTAssertTrue(app.descendants(matching: .any)["workoutDetail.setRow.1.30x12"].waitForExistence(timeout: 5))
        showHistory(app)
        let run = app.buttons["home.workoutRow.Morning Run"]
        for _ in 0..<10 where !run.isHittable { app.swipeUp() }
        XCTAssertTrue(run.isHittable)
        run.tap()
        XCTAssertTrue(app.staticTexts["miles"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["workoutDetail.editButton"].exists)
        try capture("22-cardio-detail")
        app.terminate()
        app = launch(seed: false, extra: ["UI_TEST_FORCE_ONBOARDING"])
        XCTAssertTrue(app.buttons["onboarding.notNowButton"].waitForExistence(timeout: 5))
        try capture("23-onboarding")
        tap("onboarding.notNowButton", app)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 5))
    }

    func launch(seed: Bool, extra: [String] = [], animations: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["UI_TEST_RESET"]
            + (animations ? [] : ["UI_TEST_DISABLE_ANIMATIONS"])
            + (extra.contains("UI_TEST_FORCE_ONBOARDING") ? [] : ["UI_TEST_COMPLETE_ONBOARDING"])
            + (seed ? ["UI_TEST_SEED_DESIGN_AUDIT"] : []) + extra
        app.launch()
        return app
    }

    func tap(_ identifier: String, _ app: XCUIApplication) {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        let exists = element.waitForExistence(timeout: 8)
        if !exists { print(app.debugDescription) }
        XCTAssertTrue(exists, "Missing \(identifier)")
        XCTAssertTrue(element.isHittable, "Unreachable \(identifier)")
        element.tap()
    }

    private func showHistory(_ app: XCUIApplication) {
        // Expanded layouts already show the history beside the selected workout.
        let addWorkout = app.buttons["home.addWorkoutButton"]
        if addWorkout.isHittable { return }

        let back = app.buttons.matching(NSPredicate(
            format: "identifier IN %@ OR label IN %@",
            ["Back", "BackButton"], ["Back", "Workout Log"]
        )).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable)
        back.tap()
        let historyVisible = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true"),
            object: addWorkout
        )
        XCTAssertEqual(XCTWaiter.wait(for: [historyVisible], timeout: 5), .completed)
    }

    func capture(_ name: String) throws {
        Thread.sleep(forTimeInterval: 0.5)
        try writeScreenshot(to: "/tmp/fitness-ui-review/\(name).png", attachmentName: name)
    }

    @MainActor
    func testDemoInteractionRecording() throws {
        XCUIDevice.shared.orientation = .portrait
        let stageURL = try outputURL(for: "/tmp/fitness-ui-review/demo-stages.txt")
        try Data().write(to: stageURL)
        func stage(_ title: String) throws {
            let line = "\(Date().timeIntervalSince1970)|\(title)\n"
            let handle = try FileHandle(forWritingTo: stageURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
            Thread.sleep(forTimeInterval: 0.9)
        }
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING", "UI_TEST_SEED_DESIGN_AUDIT"])
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        try stage("Workout history")
        tap("home.workoutRow.Bench Press", app)
        try stage("Sets and progress")
        app.segmentedControls["workoutDetail.historyRange"].buttons["3M"].tap()
        Thread.sleep(forTimeInterval: 0.6)
        app.segmentedControls["workoutDetail.historyRange"].buttons["1M"].tap()
        showHistory(app)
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
        dismissLoggingEditor(app)
        tap("setLogging.repField.0", app)
        try stage("Set reps")
        tap("8", app)
        dismissLoggingEditor(app)
        completeSet(0, in: app)
        completeSet(1, in: app)
        try stage("Complete sets and save")
        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Bench Press", app)
        tap("workoutDetail.editButton", app)
        try stage("Edit a saved workout")
        tap("setLogging.weightField.0", app)
        tap("setLogging.weightPicker.plate.5", app)
        Thread.sleep(forTimeInterval: 0.6)
        dismissLoggingEditor(app)
        tap("setLogging.saveButton", app)
        showHistory(app)
        tap("home.settingsButton", app)
        try stage("Choose an accent")
        tap("settings.accent.ocean_blue", app)
        Thread.sleep(forTimeInterval: 0.7)
        tap("settings.accent.form_vermilion", app)
        tap("settings.doneButton", app)
        try stage("Workout saved")
        try stage("END")
    }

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
        try capture("24-recommendations-unavailable")
        alert.buttons["OK"].tap()
        tap("setLogging.addSetButton", app)
        XCTAssertTrue(app.buttons["setLogging.repField.0"].waitForExistence(timeout: 5))
    }
}
