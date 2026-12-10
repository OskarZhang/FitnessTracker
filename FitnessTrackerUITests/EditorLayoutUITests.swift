import XCTest

extension UIRefinementUITests {
    @MainActor
    func testLoggingStatusStaysVisibleWhileEditingInDarkMode() throws {
        try exerciseLoggingStatus(
            accent: "sunset_orange",
            extra: ["UI_TEST_DARK_MODE"],
            screenshotPrefix: "status-dark-orange"
        )
    }

    @MainActor
    func testLoggingStatusStaysVisibleWithAlternateAccent() throws {
        try exerciseLoggingStatus(
            accent: "ocean_blue",
            screenshotPrefix: "status-light-blue"
        )
    }

    @MainActor
    func testLoggingStatusStaysVisibleWithAccessibilityText() throws {
        let app = launch(seed: true, extra: ["UI_TEST_ACCESSIBILITY_TEXT"])
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        assertLoggingStatus(app, completed: 0, total: 4, expectsTimer: false)

        let reps = app.buttons["setLogging.repField.0"]
        let list = app.descendants(matching: .any)["setLogging.setList"]
        for _ in 0..<3 where !reps.isHittable { list.swipeUp() }
        completeSet(0, in: app)
        assertLoggingStatus(app, completed: 1, total: 4, expectsTimer: true)
        try capture("status-large-text-partial")
        tap("setLogging.repField.0", app)
        XCTAssertTrue(app.otherElements["setLogging.editorSurface"].waitForExistence(timeout: 5))
        assertLoggingStatus(app, completed: 1, total: 4, expectsTimer: true)
        try capture("status-large-text-reps")
    }

    @MainActor
    func testListPullDismissesOnlyAfterCrossingKeypadEdge() throws {
        let app = launch(seed: true, animations: true)
        openExerciseLogging(app, exerciseName: "Back Squat")
        let reps = app.buttons["setLogging.repField.0"]
        let originalValue = reps.value as? String
        tapWhenInteractable(reps)
        let editor = repetitionEditor(in: app)
        let pane = app.descendants(matching: .any)["setLogging.editorPane"]
        let list = app.descendants(matching: .any)["setLogging.setList"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        tapWhenInteractable(app.buttons["5"])
        let editedValue = try XCTUnwrap(reps.value as? String)
        XCTAssertNotEqual(editedValue, originalValue)

        // The list can extend under Duo's action bar. Aim down the center
        // of the keypad and measure travel from its resting top edge.
        let frame = pane.frame
        let edge = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        let runUp = min(126, frame.minY - list.frame.minY - 18)
        XCTAssertGreaterThan(runUp, 50)
        let start = edge.withOffset(CGVector(dx: 0, dy: -runUp))
        func pull(toDepth depth: CGFloat) {
            let end = edge.withOffset(CGVector(dx: 0, dy: depth))
            start.press(forDuration: 0.08, thenDragTo: end,
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }

        // Both gestures travel a long way in the list. Only the second
        // contacts the keypad, and that shallow pull should spring back.
        for depth: CGFloat in [-22, 32] {
            pull(toDepth: depth)
            let atRest = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                editor.exists && pane.exists && abs(pane.frame.minY - frame.minY) < 2
                    && app.buttons["Complete set"].isHittable
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [atRest], timeout: 5), .completed,
                           "The keypad should stay open after a pull ending \(depth) points past its edge")
            XCTAssertEqual(reps.value as? String, editedValue)
        }

        pull(toDepth: frame.height * 0.65)
        XCTAssertTrue(pane.waitForNonExistence(timeout: 5))
        XCTAssertFalse(editor.exists)
        XCTAssertTrue(reps.isHittable, "Dismissing the keypad must leave the workout open")
        XCTAssertEqual(reps.value as? String, editedValue)
        XCTAssertEqual(app.staticTexts["setLogging.setStatus.0"].value as? String, "Not completed")
        XCTAssertFalse(app.buttons["setLogging.saveButton"].isEnabled)
    }

    @MainActor
    func testScrollableEditorHandsDownwardDragToDismissal() throws {
        let app = launch(seed: true, extra: ["UI_TEST_ACCESSIBILITY_TEXT"], animations: true)
        defer { XCUIDevice.shared.orientation = .portrait }
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)
        tap("setLogging.repField.0", app)
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: nil)
        guard XCTWaiter.wait(for: [landscape], timeout: 5) == .completed else {
            throw XCTSkip("This check requires a short landscape viewport")
        }

        let scroll = app.scrollViews["setLogging.editorScrollView"]
        let editor = repetitionEditor(in: app)
        let quickReps = app.buttons["10 reps"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(quickReps.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setLogging.dismissEditorButton"].exists)
        let initialY = quickReps.frame.minY
        // The scroll view's frame can include the landscape safe-area edges.
        // Use the visible gutter beside the keypad, inside the panel itself.
        let gestureX = min(editor.frame.maxX + 8, scroll.frame.maxX - 24)
        let relativeX = (gestureX - scroll.frame.minX) / scroll.frame.width

        // Move only partway through the overflowing keypad. A downward pull
        // must first scroll this content back, then move/dismiss the panel.
        let scrollStart = scroll.coordinate(withNormalizedOffset: CGVector(dx: relativeX, dy: 0.75))
        let scrollEnd = scrollStart.withOffset(CGVector(dx: 0, dy: -min(60, scroll.frame.height * 0.3)))
        scrollStart.press(forDuration: 0.08, thenDragTo: scrollEnd,
                          withVelocity: .slow, thenHoldForDuration: 0.18)
        let scrolled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            quickReps.frame.minY < initialY - 24
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [scrolled], timeout: 5), .completed,
                       "The keypad must scroll when larger text exceeds its viewport")
        XCTAssertTrue(editor.exists, "Scrolling up must keep the keypad open")
        let scrolledY = quickReps.frame.minY

        let shortStart = scroll.coordinate(withNormalizedOffset: CGVector(dx: relativeX, dy: 0.3))
        shortStart.press(forDuration: 0.08, thenDragTo: shortStart.withOffset(CGVector(dx: 0, dy: 18)),
                         withVelocity: .slow, thenHoldForDuration: 0.18)
        XCTAssertTrue(editor.exists, "A downward scroll away from the top must not close the editor")
        XCTAssertGreaterThan(quickReps.frame.minY, scrolledY + 5)
        try capture("gesture-scrollable-keypad")

        let pullStart = scroll.coordinate(withNormalizedOffset: CGVector(dx: relativeX, dy: 0.05))
        let pullEnd = scroll.coordinate(withNormalizedOffset: CGVector(dx: relativeX, dy: 0.95))
        pullStart.press(forDuration: 0.08, thenDragTo: pullEnd,
                        withVelocity: .slow, thenHoldForDuration: 0.18)
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5),
                      "Pulling down through the top edge must hand off from scrolling to dismissal")
        XCTAssertEqual(app.buttons["setLogging.repField.0"].value as? String, "10 reps")
        XCTAssertTrue(app.buttons["setLogging.saveButton"].exists,
                      "Gesture dismissal must preserve the workout")
    }

    @MainActor
    private func exerciseLoggingStatus(
        accent: String,
        extra: [String] = [],
        screenshotPrefix: String
    ) throws {
        let app = launch(seed: true, extra: extra)
        tap("home.settingsButton", app)
        tap("settings.accent.\(accent)", app)
        try capture("\(screenshotPrefix)-settings")
        tap("settings.doneButton", app)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)

        assertLoggingStatus(app, completed: 0, total: 4, expectsTimer: false)
        completeSet(0, in: app)
        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        XCTAssertTrue(stopwatch.waitForExistence(timeout: 5))
        let initialRestTime = try XCTUnwrap(stopwatch.value as? String)
        let restTimeAdvances = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", initialRestTime),
            object: stopwatch
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [restTimeAdvances], timeout: 5), .completed,
            "The rest timer's accessible value must advance with the displayed time"
        )
        completeSet(1, in: app)
        assertLoggingStatus(app, completed: 2, total: 4, expectsTimer: true)
        try capture("\(screenshotPrefix)-partial")
        let listFrameBeforeEditing = app.descendants(matching: .any)["setLogging.setList"].frame

        tap("setLogging.weightField.1", app)
        XCTAssertTrue(app.otherElements["setLogging.editorSurface"].waitForExistence(timeout: 5))
        assertLoggingStatus(app, completed: 2, total: 4, expectsTimer: true)
        try capture("\(screenshotPrefix)-weight")

        tap("setLogging.repField.1", app)
        assertLoggingStatus(app, completed: 2, total: 4, expectsTimer: true)
        assertFloatingKeypad(app, listFrameBeforeEditing: listFrameBeforeEditing)
        try capture("\(screenshotPrefix)-reps")
        dismissLoggingEditor(app)
        XCTAssertTrue(app.otherElements["setLogging.editorSurface"].waitForNonExistence(timeout: 5))
        assertLoggingStatus(app, completed: 2, total: 4, expectsTimer: true)

        tap("setLogging.saveButton", app)
        tap("home.workoutRow.Bench Press", app)
        tap("workoutDetail.editButton", app)
        assertLoggingStatus(app, completed: 2, total: 2, expectsTimer: false)
        try capture("\(screenshotPrefix)-completed")
        tap("setLogging.repField.1", app)
        assertLoggingStatus(app, completed: 2, total: 2, expectsTimer: false)
        try capture("\(screenshotPrefix)-edit-reps")
    }

    private func assertFloatingKeypad(
        _ app: XCUIApplication,
        listFrameBeforeEditing: CGRect,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let list = app.descendants(matching: .any)["setLogging.setList"]
        let pane = app.descendants(matching: .any)["setLogging.editorPane"]
        let scroll = app.scrollViews["setLogging.editorScrollView"]
        let surface = app.otherElements["setLogging.editorSurface"]
        XCTAssertTrue(pane.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(scroll.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(surface.waitForExistence(timeout: 5), file: file, line: line)

        let floatingLayout = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(list.frame.minY - listFrameBeforeEditing.minY) <= 2
                && abs(list.frame.maxY - listFrameBeforeEditing.maxY) <= 2
                && abs(list.frame.width - listFrameBeforeEditing.width) <= 2
                && list.frame.intersects(pane.frame)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [floatingLayout], timeout: 5), .completed,
                       "The keypad must float over the unchanged portrait list viewport",
                       file: file, line: line)

        let paneFrame = pane.frame
        let viewportFrame = scroll.frame
        let contentFrame = surface.frame
        let activeRow = app.descendants(matching: .any)["setLogging.row.1"]
        XCTAssertTrue(activeRow.waitForExistence(timeout: 5), file: file, line: line)
        let rowFrame = activeRow.frame
        let appBounds = app.frame
        let lastKeyFrame = app.buttons["Complete set"].frame
        let geometryDescription = "App: \(appBounds). Pane: \(paneFrame). Native scroll: \(viewportFrame). Input surface: \(contentFrame). Active row: \(rowFrame). Last key: \(lastKeyFrame)."
        let keyboardGeometry = XCTAttachment(string: geometryDescription)
        keyboardGeometry.name = "Keyboard content and bottom backing geometry"
        keyboardGeometry.lifetime = .keepAlways
        add(keyboardGeometry)
        print(geometryDescription)
        XCTAssertFalse(app.descendants(matching: .any)["setLogging.editorGrabber"].exists,
                       "The keyboard should not reserve space for a separate handle", file: file, line: line)
        XCTAssertFalse(pane.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^Set [0-9]+$")).firstMatch.exists,
                       "The active set label belongs in the list, not above the keyboard", file: file, line: line)
        XCTAssertEqual(viewportFrame.minY, paneFrame.minY, accuracy: 2,
                       "The input viewport should begin at the panel top without a header row", file: file, line: line)
        // On Duo, UICollectionView extends beneath the system sidebar. The
        // visible set card is the reliable reference for the content column.
        XCTAssertEqual(paneFrame.minX, rowFrame.minX, accuracy: 2,
                       "The set card and keyboard should share their leading edge", file: file, line: line)
        XCTAssertEqual(paneFrame.maxX, rowFrame.maxX, accuracy: 2,
                       "The set card and keyboard should share their trailing edge", file: file, line: line)
        XCTAssertEqual(paneFrame.width, rowFrame.width, accuracy: 2,
                       "The set card should match the keyboard width", file: file, line: line)
        XCTAssertTrue(appBounds.insetBy(dx: -2, dy: -2).contains(paneFrame),
                      "The keyboard must remain inside the visible app area. Pane: \(paneFrame); app: \(appBounds).", file: file, line: line)
        for identifier in ["setLogging.saveButton", "setLogging.minimizeButton"] {
            let control = app.buttons[identifier]
            XCTAssertTrue(control.exists, file: file, line: line)
            XCTAssertFalse(paneFrame.intersects(control.frame.insetBy(dx: 1, dy: 1)),
                           "The keyboard must not cover the system toolbar control \(identifier)", file: file, line: line)
        }
        let quickKey = app.buttons["10 reps"]
        XCTAssertTrue(quickKey.waitForExistence(timeout: 5), file: file, line: line)
        let topPadding = quickKey.frame.minY - paneFrame.minY
        XCTAssertGreaterThanOrEqual(topPadding, 8,
                                    "The first key row should have breathing room above it", file: file, line: line)
        XCTAssertLessThanOrEqual(topPadding, 16,
                                 "The first key row should begin without an input-title row or divider", file: file, line: line)
        // Native scroll accessibility bounds can include the backing's safe-area
        // extension. The input surface is the independently sized key content.
        XCTAssertLessThanOrEqual(contentFrame.maxY - lastKeyFrame.maxY, 16,
                                 "The last key row should sit near the bottom of the input surface", file: file, line: line)
        XCTAssertGreaterThanOrEqual(paneFrame.maxY, contentFrame.maxY,
                                    "The backing should cover the input surface and its bottom safe area", file: file, line: line)
        XCTAssertEqual(paneFrame.maxY, appBounds.maxY, accuracy: 2,
                       "The keyboard backing should reach the bottom screen edge. Pane: \(paneFrame); app: \(appBounds).", file: file, line: line)

        let keyNames = (0...9).map(String.init) + ["Delete digit", "Complete set"]
        let appFrame = app.frame.insetBy(dx: -2, dy: -2)
        let scrollFrame = viewportFrame.insetBy(dx: -2, dy: -2)
        let inputFrame = contentFrame.insetBy(dx: -2, dy: -2)
        for name in keyNames {
            let key = app.buttons[name]
            XCTAssertTrue(key.exists, "Missing keypad key: \(name)", file: file, line: line)
            XCTAssertTrue(key.isHittable, "Unreachable keypad key: \(name)", file: file, line: line)
            let keyFrame = key.frame
            XCTAssertTrue(appFrame.contains(keyFrame),
                          "Keypad key \(name) must fit inside the app: \(keyFrame) in \(appFrame)",
                          file: file, line: line)
            XCTAssertTrue(scrollFrame.contains(keyFrame),
                          "Keypad key \(name) must fit inside the editor viewport: \(keyFrame) in \(scrollFrame)",
                          file: file, line: line)
            XCTAssertTrue(inputFrame.contains(keyFrame),
                          "Keypad key \(name) must fit inside the input surface: \(keyFrame) in \(inputFrame)",
                          file: file, line: line)
        }
    }

    private func assertLoggingStatus(
        _ app: XCUIApplication,
        completed: Int,
        total: Int,
        expectsTimer: Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let progress = app.descendants(matching: .any)["setLogging.progressStatus"]
        let stopwatch = app.descendants(matching: .any)["setLogging.stopwatchStatus"]
        let editor = app.otherElements["setLogging.editorSurface"]
        let editorPane = app.otherElements["setLogging.editorPane"]
        let list = app.descendants(matching: .any)["setLogging.setList"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(
            "\(progress.label) \(progress.value as? String ?? "")"
                .contains("\(completed) of \(total) sets completed"),
            "Progress must describe the completed and total set counts",
            file: file, line: line
        )
        if expectsTimer {
            XCTAssertTrue(stopwatch.waitForExistence(timeout: 5), file: file, line: line)
            XCTAssertNotEqual(stopwatch.value as? String, "stopped", file: file, line: line)
        } else {
            XCTAssertFalse(stopwatch.exists, file: file, line: line)
        }
        if !editor.exists {
            XCTAssertFalse(editorPane.exists, "An idle editor must not reserve a bottom panel", file: file, line: line)
            let fullHeightList = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                list.frame.maxY >= app.frame.maxY - 80
            }, object: nil)
            XCTAssertEqual(
                XCTWaiter.wait(for: [fullHeightList], timeout: 5), .completed,
                "The idle list must reclaim the editor's space. List: \(list.frame); app: \(app.frame)",
                file: file, line: line
            )
        }

        let visibleStatus = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let statuses = expectsTimer ? [progress, stopwatch] : [progress]
            return statuses.allSatisfy { status in
                status.frame.width > 0 && status.frame.height > 0
                    && app.frame.contains(status.frame)
                    && status.frame.maxY <= list.frame.minY + 1
                    && (!editorPane.exists || !status.frame.insetBy(dx: 1, dy: 1).intersects(editorPane.frame))
            }
        }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [visibleStatus], timeout: 5), .completed,
            "Progress and rest time must remain visible outside the input editor",
            file: file, line: line
        )
        XCTAssertTrue(app.buttons["setLogging.saveButton"].isHittable, file: file, line: line)
    }

    @MainActor
    func testEditorDockKeepsActiveSetVisible() throws {
        let app = launch(seed: true, animations: true)
        tap("home.addWorkoutButton", app)
        let input = app.textFields["addWorkout.exerciseInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Bench Press")
        tap("addWorkout.suggestion.Bench Press", app)

        let editor = app.otherElements["setLogging.editorSurface"]
        let save = app.buttons["setLogging.saveButton"]
        let list = app.descendants(matching: .any)["setLogging.setList"]
        func assertVisible(_ index: Int) {
            let row = app.otherElements["setLogging.row.\(index)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                row.frame.minY >= list.frame.minY - 1
                    && row.frame.maxY <= list.frame.maxY + 1
                    && !row.frame.insetBy(dx: 1, dy: 1).intersects(editor.frame)
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed,
                           "The selected set must stay visible beside or above the editor")
            XCTAssertTrue(save.isHittable)
            XCTAssertTrue(app.frame.contains(save.frame))
        }

        // The four seeded sets fit above the keyboard on taller phones.
        // Extend the workout so focusing its last row always requires scrolling.
        for _ in 0..<3 {
            tap("setLogging.addSetButton", app)
        }
        let last = 6
        let neighbor = last - 1
        tap("setLogging.weightField.\(last)", app)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        try capture("dock-weight")
        assertVisible(last)

        // Keeping the active row visible must not prevent manual list scrolling.
        let activeWeight = app.buttons["setLogging.weightField.\(last)"]
        let previousY = activeWeight.frame.minY
        let listFrame = list.frame
        let editorPane = app.otherElements["setLogging.editorPane"]
        let visibleListBottom = min(listFrame.maxY, editorPane.frame.minY - 8)
        let navigationBar = app.navigationBars.firstMatch
        let navigationFrame = navigationBar.exists ? navigationBar.frame : .zero
        let navigationBottom = navigationFrame.width > navigationFrame.height
            ? navigationFrame.maxY + 20
            : previousY - 48
        let startY = min(visibleListBottom - 80, max(listFrame.minY + 60, navigationBottom))
        // List bounds extend underneath translucent bars. Begin below the bar
        // and at the list's edge, clear of the row's weight/reps buttons.
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: listFrame.minX + 8, dy: startY))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: listFrame.minX + 8, dy: visibleListBottom - 20))
        let scrollGeometry = XCTAttachment(string: "List: \(listFrame). Editor: \(editorPane.frame). Navigation bar: \(navigationFrame). Drag y: \(startY) to \(visibleListBottom - 20). Active field starts at y: \(previousY).")
        scrollGeometry.name = "Unobscured list scroll gesture geometry"
        scrollGeometry.lifetime = .keepAlways
        add(scrollGeometry)
        start.press(forDuration: 0.1, thenDragTo: end)
        let manuallyScrolled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            // Short viewports can scroll the selected row far enough to recycle
            // it entirely, so do not request its frame until it exists.
            !activeWeight.exists || activeWeight.frame.minY > previousY + 24
        }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [manuallyScrolled], timeout: 5), .completed,
            "The list must allow scrolling away from the selected set"
        )
        end.press(forDuration: 0.1, thenDragTo: start)
        let activeReps = app.buttons["setLogging.repField.\(last)"]
        for _ in 0..<4 where !activeReps.isHittable {
            end.press(forDuration: 0.1, thenDragTo: start)
        }

        tap("setLogging.repField.\(last)", app)
        assertVisible(last)
        tap("12 reps", app)
        try capture("dock-reps")

        // A softened neighboring row must remain directly editable. Changing
        // focus keeps the same editor footprint and must not change another set.
        let repsPaneFrame = editorPane.frame
        tap("setLogging.repField.\(neighbor)", app)
        assertVisible(neighbor)
        XCTAssertTrue(repetitionEditor(in: app).exists)
        XCTAssertEqual(editorPane.frame.minY, repsPaneFrame.minY, accuracy: 2)
        XCTAssertEqual(editorPane.frame.height, repsPaneFrame.height, accuracy: 2)
        tap("15 reps", app)
        XCTAssertEqual(app.buttons["setLogging.repField.\(neighbor)"].value as? String, "15 reps")
        XCTAssertEqual(activeReps.value as? String, "12 reps")
        try capture("dock-focused-neighbor")

        // Tapping the focused field closes the pane; reopening another set
        // restores its own input without losing the edit in the neighboring row.
        tap("setLogging.repField.\(neighbor)", app)
        XCTAssertTrue(editorPane.waitForNonExistence(timeout: 5))
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        try capture("dock-editor-hidden")
        tap("setLogging.repField.\(last)", app)
        XCTAssertTrue(repetitionEditor(in: app).waitForExistence(timeout: 5))
        assertVisible(last)
        XCTAssertEqual(activeReps.value as? String, "12 reps")
        XCTAssertEqual(app.buttons["setLogging.repField.\(neighbor)"].value as? String, "15 reps")
        XCTAssertTrue(app.buttons["Complete set"].isHittable)

        // Completing the last set creates the next one and scrolls it into view.
        tap("Complete set", app)
        assertVisible(last + 1)
        try capture("dock-next-set")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        tap("home.workoutRow.Bench Press", app)
        XCTAssertTrue(app.otherElements["workoutDetail.setRow.1.145x12"].waitForExistence(timeout: 5))
    }
}
