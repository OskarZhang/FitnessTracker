# AGENTS.md

## Project Notes
- Add workout flow: `AddWorkoutView` drives navigation; `AddWorkoutViewModel` selects exercise and creates `SetLoggingViewModel` when logging starts.
- Set logging UI: `SetLoggingView` is the shared add/edit UI; logic lives in `SetLoggingViewModel` with `SetLoggingMode` (`.add`/`.edit`).
- The input editor overlays the full-height list with native Liquid Glass over an opaque backing; no custom gradient border, list fade, handle, Set N header, or input title/divider. Set cards and the editor share a small horizontal inset (retain a bounded side panel on wide layouts). Extend only the backing to the bottom screen edge; keep keys inside the safe area with 12-point top padding (8 in compact layout). Reserve scroll-content space, keep the focused row above it, and clip editor content before applying its drag offset. Downward gestures on the pane dismiss it after its content reaches the top.
- Draw the native glass's bottom edge below its clipped backing so no bottom border is visible; extend the shape path and explicitly use a rectangular accessibility content shape to preserve the backing's visible bounds. Transition the complete fixed-size editor, not its inner content height. Nonfocused set cards remain tappable while softly blurred; their focus effect follows dismissal progress and clears when the editor closes. Preserve animated focus scrolling through deferred layout corrections, and return excess list offset during dismissal before removing the editor's bottom inset.
- Persistence: pending set-logging sessions for brand-new exercises are stored via `SetLoggingSessionStore` in `UserDefaults` and auto-restored from `ExercisesListView`.
- Editing: `WorkoutDetailView` has an Edit button that navigates to `SetLoggingView` in `.edit` mode.
- Data layer: `ExerciseService` owns SwiftData storage; use `addExercise` and `updateExercise` for saves.

## Core Architecture
- App entry: `FitnessTrackerApp` registers `ExerciseService` and `HealthKitManager` in `Container`.
- Root UI: onboarding is shown when `hasCompletedOnboarding == false`; UI tests can force/bypass onboarding via launch args, otherwise `ExercisesListView` is shown.
- Accent color: app-wide tint comes from `@AppStorage(AppAccentColor.storageKey)` and is applied to SwiftUI `.tint(...)` + UINavigationBar appearance.
- Home screen: `ExercisesListView` owns sheet presentation for Add Workout and Settings, grouped workout list rendering, deeplink routing, and empty state.

## Add + Save Flow
- `ExercisesListView` presents `AddWorkoutView(isPresented:)` in a sheet.
- `ExercisePickerView` writes to `AddWorkoutViewModel.selectedExercise`.
- `AddWorkoutViewModel` reacts to non-empty `selectedExercise` and starts set logging by creating `SetLoggingViewModel(mode: .add(...))`.
- `SetLoggingViewModel.saveWorkout()` persists only completed sets (`isCompleted == true`) through `ExerciseService.addExercise`.
- Save failures leave logging open for retry. After a successful save in add mode, only that logger's active/minimized snapshot and restore intent are removed. `SetLoggingSessionStore.clear()` is reserved for resetting all drafts.

## Minimized Workouts / Supersets
- `ExercisesListView` retains `AddWorkoutViewModel` for the entire presentation and owns the minimized `SetLoggingViewModel` instances.
- Swiping down the add-workout sheet or tapping `setLogging.minimizeButton` parks the unfinished logger. Closing an untouched exercise picker does not create a draft.
- The active logger’s `setLogging.moreButton` menu offers Discard workout, including while the keypad is open. Confirming calls `discard()` before closing the entire add sheet through `onDiscard`; Keep logging preserves input focus and edits. Historical edit cancellation stays separate.
- `MinimizedWorkoutStack` resumes the same logger instance; it preserves each exercise's sets, completion, start time, and rest stopwatch.
- Minimized workouts default to one circular launcher. A single workout resumes directly; multiple workouts open a bounded inline picker on the current screen. Collapse the picker before presenting another flow or when its session IDs change.
- Only reserve the launcher's height in history/detail scroll margins; opening the picker must not move the underlying content.
- `SetLoggingSessionStore.loadMinimized()` loads the independent `minimizedSetLoggingSessions` collection. Minimized drafts return behind the collapsed launcher, without a modal-restore token.
- Active and minimized snapshots have a stable `sessionID`; save/discard and live-activity cleanup must affect only that ID.
- Only explicit initialization/resume may claim the active persistence slot. Later writes from stale loggers must not overwrite a newer active session.
- Keep `addWorkoutFlow` until sheet `onDismiss` finishes. Manual add/resume/deeplink entry must not replace it during the dismissal animation.
- Keypad downward gestures dismiss only the input pane; the subsequent sheet gesture minimizes the workout. Edit-history cancellation remains separate.

## State Restoration Contract
- `SetLoggingSessionStore` keys:
- `pendingSetLoggingSession`
- `pendingSetLoggingSession.restoreOnNextLaunch`
- Restore must be explicit, not inferred by pending-session existence alone.
- Restore is triggered by `SetLoggingSessionStore.requestRestoreOnNextLaunch()` and consumed one-shot by `consumeRestoreRequest()`.
- `AddWorkoutViewModel.restorePendingSessionIfNeeded()` only restores when `consumeRestoreRequest()` returns true.
- Home auto-open restore behavior is gated by `SetLoggingSessionStore.shouldRestoreOnNextLaunch`.
- `SetLoggingView` persists pending state and requests restore intent on app phase changes to `.inactive`/`.background`.
- Restore intent ownership is single-source: only `SetLoggingView` requests restore token after a successful add-session persist.
- Request that token only on inactive/background transitions; ordinary view disappearance or minimization must not request modal restoration.
- `FitnessTrackerApp` tracks phase transitions and clears restore request when app returns `.active` in the same process.
- Manual add entry points must clear restore intent first so user always sees picker:
- toolbar add button (`home.addWorkoutButton`)
- empty-state CTA
- deeplink `fitnesstracker://add`

## Known Bug Pattern (Critical)
- If restore intent is not cleared on manual add entry, users can get stuck reopening last logged exercise screen.
- If restore intent is cleared too aggressively during launch transitions, kill-restore may fail.
- Safe rule: restore only via one-shot token, and clear token on explicit user-driven add entry.

## UI Test Knowledge
- Preferred verification path: XCUITest on simulator.
- Editor pane/native scroll accessibility bounds can include the bottom safe area; measure key padding against `setLogging.editorSurface`. On Duo, native list bounds also extend beneath the sidebar, so compare card/editor edges directly.
- Main XCUITest cases:
- `FitnessTrackerUITests/FitnessTrackerUITests.swift::testAddWorkoutFlow`
- `FitnessTrackerUITests/SessionRestorationUITests.swift::testRestoresPendingSessionAfterBackgroundKill`
- `FitnessTrackerUITests/ScreenshotUITests.swift::testCaptureSetLoggingEmptyStateScreenshot`
- `FitnessTrackerUITests/NavigationCoverageUITests.swift::testNavigateHomeSettingsAddAndSetLoggingScreens`
- `FitnessTrackerUITests/NavigationCoverageUITests.swift::testNavigateWorkoutDetailAndEditSetLoggingScreens`
- `FitnessTrackerUITests/CriticalPathUITests.swift::testOnboardingFlowSkipToHome`
- `FitnessTrackerUITests/CriticalPathUITests.swift::testTimerFlowStartsWhileLogging`
- `FitnessTrackerUITests/CriticalPathUITests.swift::testHealthKitSettingsFlowReachable`
- `FitnessTrackerUITests/MinimizedWorkoutUITests.swift::testSwipeDownMinimizesAndResumingPreservesSetsAndRestTime`
- `FitnessTrackerUITests/MinimizedWorkoutUITests.swift::testSupersetDraftsSurviveRelaunchAndSaveOrDiscardIndependently`
- `FitnessTrackerUITests/MinimizedWorkoutUITests.swift::testActiveWorkoutRestoresWithoutLosingMinimizedSupersetDraft`
- `FitnessTrackerUITests/MinimizedWorkoutUITests.swift::testDiscardActiveWorkoutKeepsOtherDraftAndDoesNotRestore`
- The screenshot flow test writes to `/tmp/fitnesstracker-ui-test-screenshot.png` by default. Set `UI_TEST_SCREENSHOT_DIRECTORY` to choose a different output directory.
- Important launch args:
- `UI_TEST_RESET` resets app data through `ExerciseService(resetData: true)` and clears pending restore session.
- `UI_TEST_FORCE_ONBOARDING` forces onboarding for explicit onboarding coverage tests.
- `UI_TEST_COMPLETE_ONBOARDING` bypasses onboarding for home/add/timer/settings paths.
- `UI_TEST_SEED_ORDERING` seeds deterministic workout data for ordering/deletion assertions.
- Key accessibility IDs:
- `home.addWorkoutButton`
- `home.settingsButton`
- `addWorkout.exerciseInput`
- `addWorkout.suggestion.<ExerciseName>`
- `setLogging.addSetButton`
- `setLogging.stopwatchStatus`
- `setLogging.saveButton`
- `setLogging.minimizeButton`
- `setLogging.moreButton`
- `setLogging.discardButton`
- `setLogging.confirmDiscardButton`
- `setLogging.keepLoggingButton`
- `home.minimizedWorkouts`
- `home.workoutSwitcherButton`
- `home.workoutSwitcherPicker`
- `home.resumeWorkout.<ExerciseName>`
- `home.addSupersetExerciseButton`
- `onboarding.enableHealthKitButton`
- `onboarding.notNowButton`
- `settings.healthkitStatusLabel`
- `settings.enableHealthKitButton`
- `settings.doneButton`
- `home.emptyStateText`

## Deeplink Map
- Defined in `ExercisesListView` via `DeepLinkTarget`.
- Supported:
- `fitnesstracker://home`
- `fitnesstracker://add`
- `fitnesstracker://settings`
- `fitnesstracker://workout/<id>`
- `fitnesstracker://workout/latest`
- `fitnesstracker://workout/<id>/edit`

## Simulator/Verification Workflow
- always get the current available device list first via `xcrun simctl list devices available`
- Choose a compatible iPhone simulator for the app's current deployment target.
- Use XCUITest when deterministic UI interaction or screenshot capture is needed.
- Select build, test, and visual-verification steps based on the change being evaluated.
