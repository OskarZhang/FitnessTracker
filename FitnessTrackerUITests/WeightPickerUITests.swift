import XCTest

extension FitnessTrackerUITests {
    @MainActor
    func testSwipeDownDismissesWeightPickerAndNumberPadWithoutBreakingPlateDrag() {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
        ])

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        let picker = app.descendants(matching: .any)["setLogging.weightPicker"]
        let editorSurface = app.descendants(matching: .any)["setLogging.editorSurface"]
        let editorPane = app.descendants(matching: .any)["setLogging.editorPane"]
        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        let total = app.descendants(matching: .any)["setLogging.weightPicker.total"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))

        XCTAssertFalse(app.buttons["setLogging.dismissEditorButton"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.editorGrabber"].exists)
        let weightEditorFrame = editorSurface.frame
        XCTAssertTrue(editorPane.waitForExistence(timeout: 5))
        let weightEditorPaneFrame = editorPane.frame
        pullDownAndRelease(
            from: editorSurface,
            distance: 38,
            startX: 0.35,
            startY: 0.02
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

        let numberPad = repetitionEditor(in: app)
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 5))
        XCTAssertEqual(repsField.value as? String, "0 reps")
        // Content accessibility bounds differ between editors; the pane is
        // the fixed viewport that must retain its size when switching inputs.
        XCTAssertEqual(editorPane.frame.height, weightEditorPaneFrame.height, accuracy: 1)
        XCTAssertEqual(editorPane.frame.width, weightEditorPaneFrame.width, accuracy: 2)

        let initialNumberPadFrame = editorSurface.frame
        pullDownAndRelease(
            from: editorSurface,
            distance: 38,
            startX: 0.35,
            startY: 0.02
        )
        XCTAssertTrue(numberPad.exists, "A short pull must spring the keypad back")
        Thread.sleep(forTimeInterval: 0.45)
        XCTAssertEqual(editorSurface.frame.minY, initialNumberPadFrame.minY, accuracy: 2)

        // A gesture may begin on a key, which moves underneath the finger as
        // the panel tracks it. Releasing must never also enter that digit.
        let fiveKey = app.buttons["5"]
        XCTAssertTrue(fiveKey.waitForExistence(timeout: 5))
        pullDownAndRelease(from: fiveKey, distance: 38, startX: 0.5, startY: 0.5)
        XCTAssertTrue(numberPad.exists, "A short pull on a key must return the keypad")
        Thread.sleep(forTimeInterval: 0.45)
        XCTAssertEqual(editorSurface.frame.minY, initialNumberPadFrame.minY, accuracy: 2)
        XCTAssertEqual(repsField.value as? String, "0 reps",
                       "A cancelled drag starting on a key must not enter its digit")

        pullDownAndRelease(from: fiveKey, distance: 120, startX: 0.5, startY: 0.5)
        XCTAssertTrue(waitForDisappearance(numberPad, timeout: 5))
        XCTAssertEqual(repsField.value as? String, "0 reps",
                       "Dismissing from a key must not enter its digit")
        tapWhenInteractable(repsField)
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))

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
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_DISABLE_ANIMATIONS",
        ])
        defer { XCUIDevice.shared.orientation = .portrait }

        openBenchPressLogging(app)

        let addSetControl = app.descendants(matching: .any)["setLogging.addSetButton"]
        XCTAssertTrue(addSetControl.waitForExistence(timeout: 8))
        tapWhenInteractable(addSetControl)

        let weightField = app.descendants(matching: .any)["setLogging.weightField.0"]
        XCTAssertTrue(weightField.waitForExistence(timeout: 8))
        tapWhenInteractable(weightField)

        let picker = app.descendants(matching: .any)["setLogging.weightPicker"]
        let editorSurface = app.descendants(matching: .any)["setLogging.editorSurface"]
        let editorPane = app.descendants(matching: .any)["setLogging.editorPane"]
        let dropZone = app.descendants(matching: .any)["setLogging.weightPicker.dropZone"]
        let total = app.descendants(matching: .any)["setLogging.weightPicker.total"]
        let list = app.descendants(matching: .any)["setLogging.setList"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 8))
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        let portraitSceneSize = app.frame.size
        let portraitEditorFrame = editorSurface.frame
        let portraitListFrame = list.frame

        XCUIDevice.shared.orientation = .landscapeLeft
        let landscapeExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in XCUIDevice.shared.orientation == .landscapeLeft },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [landscapeExpectation], timeout: 5), .completed)

        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.waitForExistence(timeout: 8))
        XCTAssertTrue(dropZone.isHittable)
        XCTAssertLessThanOrEqual(dropZone.frame.maxY, app.frame.maxY + 2)
        XCTAssertGreaterThanOrEqual(editorSurface.frame.minY, app.frame.minY)
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable)
        XCTAssertTrue(app.frame.contains(app.buttons["setLogging.saveButton"].frame))
        let weightEditorFrame = editorSurface.frame
        XCTAssertTrue(editorPane.waitForExistence(timeout: 5))
        let weightEditorPaneFrame = editorPane.frame
        let landscapeSceneSize = app.frame.size
        if landscapeSceneSize != portraitSceneSize {
            XCTAssertTrue(weightEditorFrame != portraitEditorFrame || list.frame != portraitListFrame,
                          "The set list or editor must adapt when the scene changes size.")
        }
        let geometry = XCTAttachment(string: """
            Portrait scene: \(portraitSceneSize), set list: \(portraitListFrame), editor: \(portraitEditorFrame).
            Landscape scene: \(landscapeSceneSize), set list: \(list.frame), editor: \(weightEditorFrame).
            Scene resized: \(landscapeSceneSize != portraitSceneSize).
            These measurements verify rotation layout; they do not simulate a fold.
            """)
        geometry.name = "Measured portrait and landscape logging layout"
        geometry.lifetime = .keepAlways
        add(geometry)

        // The pane can scroll on short displays. Its scrolling must not consume
        // the plate's drag gesture or the drag used to remove a stacked plate.
        let trayPlate = app.descendants(matching: .any)["setLogging.weightPicker.plate.45"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(trayPlate.waitForExistence(timeout: 5))
        drag(trayPlate, to: dropZone)
        XCTAssertTrue(waitForValue("45", on: total, timeout: 5))
        XCTAssertTrue(waitForValue("45 pounds", on: weightField, timeout: 5))
        XCTAssertTrue(picker.exists)
        try writeScreenshot(to: "/tmp/fitnesstracker-landscape-weight.png")
        let plateScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        plateScreenshot.name = "Landscape plate dragged into weight stack"
        plateScreenshot.lifetime = .keepAlways
        add(plateScreenshot)

        let stackedPlate = app.descendants(matching: .any)["setLogging.weightPicker.stackPlate.0"]
        XCTAssertTrue(stackedPlate.waitForExistence(timeout: 5))
        drag(stackedPlate, to: trayPlate)
        XCTAssertTrue(waitForValue("0", on: total, timeout: 5))
        XCTAssertTrue(waitForValue("0 pounds", on: weightField, timeout: 5))
        XCTAssertTrue(waitForValue("0 pounds, 0 plates", on: dropZone, timeout: 5))
        XCTAssertTrue(picker.exists, "Removing a plate must keep the weight editor open.")

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)

        let numberPad = repetitionEditor(in: app)
        let quickRepsButton = app.buttons["10 reps"]
        XCTAssertTrue(numberPad.waitForExistence(timeout: 5))
        XCTAssertTrue(editorSurface.waitForExistence(timeout: 5))
        XCTAssertTrue(quickRepsButton.waitForExistence(timeout: 5))
        XCTAssertTrue(quickRepsButton.isHittable)
        XCTAssertLessThanOrEqual(numberPad.frame.maxY, app.frame.maxY + 2)
        // Content accessibility bounds differ between editors; the pane is
        // the fixed viewport that must retain its size when switching inputs.
        XCTAssertEqual(editorPane.frame.height, weightEditorPaneFrame.height, accuracy: 1)
        XCTAssertEqual(editorPane.frame.width, weightEditorPaneFrame.width, accuracy: 2)
        try writeScreenshot(to: "/tmp/fitnesstracker-landscape-reps.png")
        let repsScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        repsScreenshot.name = "Landscape repetition editor after plate drag and removal"
        repsScreenshot.lifetime = .keepAlways
        add(repsScreenshot)

        XCUIDevice.shared.orientation = .portrait
        let portraitExpectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in XCUIDevice.shared.orientation == .portrait },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [portraitExpectation], timeout: 5), .completed)
    }

    @MainActor
    func testWeightPlatePickerInteractions() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
            "UI_TEST_DISABLE_ANIMATIONS",
            "UI_TEST_ENABLE_PLATE_ANIMATIONS",
        ])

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
        XCTAssertGreaterThanOrEqual(weightField.frame.minX, addSetControl.frame.minX)
        XCTAssertLessThanOrEqual(geometryRepsField.frame.maxX, addSetControl.frame.maxX)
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

        try writeScreenshot(to: "/tmp/fitnesstracker-weight-plate-picker.png", allowPathOverride: true)

        let repsField = app.descendants(matching: .any)["setLogging.repField.0"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5))
        tapWhenInteractable(repsField)
        XCTAssertTrue(repetitionEditor(in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["10 reps"].waitForExistence(timeout: 5))
        try writeScreenshot(to: "/tmp/fitnesstracker-number-pad.png")

        tapWhenInteractable(weightField)
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("85", on: total, timeout: 5))
    }

    @MainActor
    func testDumbbellPlateDragReturnsShortPullAndCommitsDrops() {
        XCUIDevice.shared.orientation = .portrait
        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING"])
        openExerciseLogging(app, exerciseName: "Dumbbell Fly")
        tapWhenInteractable(app.buttons["setLogging.addSetButton"])
        let weight = app.buttons["setLogging.weightField.0"]
        tapWhenInteractable(weight)

        let picker = app.descendants(matching: .any)
        let total = picker["setLogging.weightPicker.total"]
        let target = picker["setLogging.weightPicker.dropZone"]
        let twentyFive = picker["setLogging.weightPicker.plate.25"]
        let ten = picker["setLogging.weightPicker.plate.10"]
        XCTAssertTrue(waitForValue("0", on: total, timeout: 5))

        func move(_ plate: XCUIElement, to destination: XCUICoordinate, expected: String) {
            XCTAssertTrue(plate.waitForExistence(timeout: 5))
            let start = plate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: destination,
                        withVelocity: .slow, thenHoldForDuration: 0.12)
            XCTAssertTrue(waitForValue(expected, on: total, timeout: 5))
            XCTAssertEqual(weight.value as? String, "\(expected) pounds")
            XCTAssertTrue(target.isHittable)
        }

        let stack = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        move(twentyFive, to: stack, expected: "25")
        let tray = ten.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        move(ten, to: tray.withOffset(CGVector(dx: -36, dy: 28)), expected: "25")
        XCTAssertFalse(picker["setLogging.weightPicker.stackPlate.1"].exists)
        move(ten, to: stack, expected: "35")
        move(picker["setLogging.weightPicker.stackPlate.1"], to: tray, expected: "25")
        XCTAssertFalse(picker["setLogging.weightPicker.stackPlate.1"].exists)
    }

    @MainActor
    func testCaptureDumbbellWeightAnimation() throws {
        XCUIDevice.shared.orientation = .portrait
        let stages = try outputURL(for: "/tmp/fitness-ui-review/dumbbell-stages.txt")
        try Data().write(to: stages)
        let file = try FileHandle(forWritingTo: stages)
        defer { try? file.close() }
        func mark(_ event: String) throws {
            try file.write(contentsOf: Data("\(Date().timeIntervalSince1970)|\(event)\n".utf8))
        }

        let app = launchApp(["UI_TEST_RESET", "UI_TEST_COMPLETE_ONBOARDING"])
        openExerciseLogging(app, exerciseName: "Dumbbell Fly")
        tapWhenInteractable(app.buttons["setLogging.addSetButton"])
        let weight = app.buttons["setLogging.weightField.0"]
        tapWhenInteractable(weight)
        let picker = app.descendants(matching: .any)
        let total = picker["setLogging.weightPicker.total"]
        XCTAssertTrue(waitForValue("0", on: total, timeout: 5))
        try mark("START")
        for (target, pounds) in [
            ("plate.25", "25"), ("plate.10", "35"), ("plate.5", "40"),
            ("stackPlate.2", "35"), ("plate.5", "40"),
        ] {
            let plate = picker["setLogging.weightPicker.\(target)"]
            XCTAssertTrue(plate.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.8)
            try mark(target)
            plate.tap()
            XCTAssertTrue(waitForValue(pounds, on: total, timeout: 5))
            XCTAssertEqual(weight.value as? String, "\(pounds) pounds")
        }
        Thread.sleep(forTimeInterval: 1.2)
        try mark("END")
    }

    @MainActor
    func testCaptureWeightPlatePickerAnimation() {
        let app = launchApp([
            "UI_TEST_RESET",
            "UI_TEST_COMPLETE_ONBOARDING",
        ])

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
        tapWhenInteractable(app.buttons["Complete set"])

        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.2)

        let save = app.descendants(matching: .any)["setLogging.saveButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        tapWhenInteractable(save)
        XCTAssertTrue(app.buttons["home.addWorkoutButton"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.8)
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
}
