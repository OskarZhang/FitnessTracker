//
//  FitnessTrackerApp.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 9/2/24.
//

import SwiftUI
import OSLog
import UIKit

@main
struct FitnessTrackerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage(AppAccentColor.storageKey) private var appAccentColorID = AppAccentColor.defaultAccent.rawValue
    @State private var isStoreReady = false
    @State private var showRetryError = false
    private let isUITestSession: Bool
    private let forceOnboardingForUITests: Bool
    private let completeOnboardingForUITests: Bool

    init() {
        AppAccentColor.migrateStoredValueIfNeeded()
        let launchArguments = ProcessInfo.processInfo.arguments
        let environment = ProcessInfo.processInfo.environment
        #if DEBUG
        let shouldResetForUITests = launchArguments.contains("UI_TEST_RESET")
        if shouldResetForUITests {
            WorkoutStopwatchLiveActivityController.shared.resetForUITests()
            ExerciseIcon.resetChoicesForUITests()
            UserDefaults.standard.set(
                AppAccentColor.defaultAccent.rawValue,
                forKey: AppAccentColor.storageKey
            )
        }
        if launchArguments.contains("UI_TEST_DISABLE_ANIMATIONS") {
            UIView.setAnimationsEnabled(false)
        }
        if let override = environment["UI_TEST_SHADOW_OVERRIDE"] {
            let components = override.split(separator: ",")
            if components.count == 2,
               let x = Double(components[0]),
               let y = Double(components[1])
            {
                FormShadowInteractionModel.shared.applyTestOverride(
                    x: CGFloat(x),
                    y: CGFloat(y)
                )
            }
        }
        #else
        let shouldResetForUITests = false
        #endif
        self.forceOnboardingForUITests = launchArguments.contains("UI_TEST_FORCE_ONBOARDING")
        self.completeOnboardingForUITests = launchArguments.contains("UI_TEST_COMPLETE_ONBOARDING")
        self.isUITestSession = shouldResetForUITests
            || launchArguments.contains("UITEST")
            || environment["XCTestConfigurationFilePath"] != nil

        if forceOnboardingForUITests {
            UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
        } else if completeOnboardingForUITests {
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        }
        Container.shared.registerSingleton(HealthKitManager.self) { HealthKitManager() }
        BackgroundSyncManager.shared.register()
        _isStoreReady = State(initialValue: Self.openWorkoutStore(resetData: shouldResetForUITests))
    }

    private static func openWorkoutStore(resetData: Bool = false) -> Bool {
        do {
            let service = try ExerciseService(resetData: resetData)
            Container.shared.registerSingleton(ExerciseService.self) { service }
            BackgroundSyncManager.shared.exerciseService = service
            return true
        } catch {
            Logger().error("Could not open workout history: \(String(describing: error), privacy: .private)")
            return false
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !isStoreReady {
                    ContentUnavailableView {
                        Label("Workout history unavailable", systemImage: "externaldrive.badge.exclamationmark")
                    } description: {
                        Text("The app couldn’t open your workout history. Try again in a moment.")
                    } actions: {
                        Button("Try Again") {
                            isStoreReady = Self.openWorkoutStore()
                            showRetryError = !isStoreReady
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .alert("Workout history is still unavailable", isPresented: $showRetryError) {
                        Button("OK", role: .cancel) {}
                    }
                } else if shouldShowOnboarding && (!isUITestSession || forceOnboardingForUITests) {
                    OnboardingView(accentColor: AppAccentColor.fromStoredValue(appAccentColorID).color) {
                        hasCompletedOnboarding = true
                    }
                } else {
                    ExercisesListView()
                }
            }
            // Custom shapes and charts read Color.accentColor, while native
            // controls read tint. Keep both on the user's selected finish.
            .accentColor(AppAccentColor.fromStoredValue(appAccentColorID).color)
            .tint(AppAccentColor.fromStoredValue(appAccentColorID).color)
            .preferredColorScheme(uiTestColorScheme)
            .dynamicTypeSize(uiTestDynamicTypeRange)
            .overlay(alignment: .topLeading) {
                FormShadowInteractionLayer()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                FormShadowInteractionModel.shared.reset(animated: false)
            }

            guard isStoreReady else { return }
            if newPhase == .background {
                BackgroundSyncManager.shared.schedule()
            } else if newPhase == .active {
                // Only the process that requested restore may clear it on resume.
                SetLoggingSessionStore.clearRestoreRequestIfOwned(by: AppProcessSession.currentID)
            }
        }
    }

    private var uiTestColorScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("UI_TEST_DARK_MODE") { return .dark }
        #endif
        return nil
    }

    private var uiTestDynamicTypeRange: ClosedRange<DynamicTypeSize> {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("UI_TEST_ACCESSIBILITY_TEXT") {
            return .accessibility2 ... .accessibility2
        }
        #endif
        return .xSmall ... .accessibility5
    }

    private var shouldShowOnboarding: Bool {
        if completeOnboardingForUITests {
            return false
        }
        return !hasCompletedOnboarding
    }
}

private struct OnboardingView: View {
    let accentColor: Color
    let onFinish: () -> Void
    @StateObject private var healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)
    @State private var isRequestingHealthKit = false
    @State private var healthKitMessage: String?

    var body: some View {
        ZStack {
            SkeuomorphicScreenBackground(accent: accentColor)

            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        Spacer(minLength: 24)

                        SkeuomorphicMetalIcon(
                            systemName: "heart.text.square.fill",
                            size: 88,
                            accent: accentColor
                        )

                        VStack(spacing: 11) {
                            Text("WORKOUTS & HEALTH")
                                .font(.caption2.weight(.heavy))
                                .tracking(1.15)
                                .foregroundStyle(accentColor)

                            Text("Connect Apple Health")
                                .font(.system(.largeTitle, design: .default, weight: .bold))
                                .multilineTextAlignment(.center)
                                .accessibilityIdentifier("onboarding.title")

                            Text("Bring your training together. Connect Apple Health, or start logging now and connect later.")
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .accessibilityIdentifier("onboarding.message")
                        }
                        .padding(.horizontal, FormLayoutMetrics.modalMargin)

                        VStack(alignment: .leading, spacing: 12) {
                            SkeuomorphicSectionHeader(
                                title: "How your data is used",
                                systemName: "lock.shield.fill"
                            )
                            SkeuomorphicDivider()

                            onboardingDetail(
                                systemName: "calendar.badge.plus",
                                text: "Workout type and date are used to auto-add matching exercise entries."
                            )
                            onboardingDetail(
                                systemName: "gauge.with.dots.needle.33percent",
                                text: "Estimated duration and calories help prefill suggested set context."
                            )
                            onboardingDetail(
                                systemName: "iphone.gen3.radiowaves.left.and.right",
                                text: "Data stays on-device unless you explicitly export to Health."
                            )
                        }
                        .font(.subheadline)
                        .padding(FormLayoutMetrics.screenMargin)
                        .skeuomorphicPanel(
                            cornerRadius: FormLayoutMetrics.heroCornerRadius,
                            level: .hero,
                            accent: accentColor
                        )
                        .padding(.horizontal, FormLayoutMetrics.modalMargin)

                        if let healthKitMessage {
                            Text(healthKitMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(12)
                                .skeuomorphicInset(
                                    cornerRadius: FormLayoutMetrics.controlCornerRadius,
                                    accent: accentColor
                                )
                                .padding(.horizontal, FormLayoutMetrics.modalMargin)
                                .accessibilityIdentifier("onboarding.healthkitMessage")
                        }

                        Button {
                            enableHealthKitAndFinish()
                        } label: {
                            if isRequestingHealthKit {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                            } else {
                                Text("Connect Apple Health")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                            }
                        }
                        .disabled(isRequestingHealthKit)
                        .buttonStyle(SkeuomorphicButtonStyle(kind: .primary, accent: accentColor))
                        .padding(.horizontal, FormLayoutMetrics.modalMargin)
                        .accessibilityIdentifier("onboarding.enableHealthKitButton")

                        Button {
                            onFinish()
                        } label: {
                            Text("Start logging")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .frame(width: 144)
                                .frame(minHeight: 46)
                        }
                        .buttonStyle(SkeuomorphicButtonStyle(kind: .secondary, accent: accentColor))
                        .padding(.bottom, 18)
                        .accessibilityIdentifier("onboarding.notNowButton")

                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func onboardingDetail(systemName: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(accentColor)
                .frame(width: 28, height: 28)
                .skeuomorphicInset(
                    cornerRadius: FormLayoutMetrics.smallCornerRadius,
                    accent: accentColor
                )
                .accessibilityHidden(true)

            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    private func enableHealthKitAndFinish() {
        guard !isRequestingHealthKit else { return }
        isRequestingHealthKit = true
        healthKitMessage = nil
        Task {
            defer { isRequestingHealthKit = false }
            do {
                try await healthKitManager.requestAuthorization()
                onFinish()
            } catch {
                healthKitMessage = error.localizedDescription
            }
        }
    }
}
