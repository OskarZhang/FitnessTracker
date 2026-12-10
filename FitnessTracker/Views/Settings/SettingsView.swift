import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    @StateObject private var healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)
    @Injected private var exerciseService: ExerciseService
    @AppStorage(AppAccentColor.storageKey) private var appAccentColorID = AppAccentColor.defaultAccent.rawValue

    @State private var isAuthorizing = false
    @State private var isExporting = false
    @State private var statusMessage: String?

    var body: some View {
        let selectedAccent = AppAccentColor.fromStoredValue(appAccentColorID).color

        NavigationStack {
            ZStack {
                SkeuomorphicScreenBackground(accent: selectedAccent)

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Appearance").font(.title3.bold())
                        appearancePanel(selectedAccent: selectedAccent)

                        Text("Health").font(.title3.bold())
                        .padding(.top, 10)
                        healthPanel(selectedAccent: selectedAccent)
                    }
                    .padding(.horizontal, FormLayoutMetrics.screenMargin)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .accentColor(selectedAccent)
            .tint(selectedAccent)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Done", systemImage: "checkmark")
                    }
                    .accessibilityIdentifier("settings.doneButton")
                }
            }
            .onAppear {
                healthKitManager.refreshAuthorizationStatus()
            }
        }
        .presentationSizing(.form)
    }

    private func appearancePanel(selectedAccent: Color) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            let labelLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            labelLayout {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Accent color").font(.headline)
                    Text("Buttons, focus and highlights")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                accentMenu(selectedAccent: selectedAccent)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 12)], spacing: 12) {
                ForEach(AppAccentColor.allCases) { accent in
                    Button {
                        appAccentColorID = accent.rawValue
                    } label: {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 34, height: 34)
                            .overlay {
                                if accent.rawValue == appAccentColorID {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(AppAccentColor.contrastingForeground(on: accent.color, colorScheme: colorScheme))
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accent.displayName)
                    .accessibilityAddTraits(accent.rawValue == appAccentColorID ? [.isSelected] : [])
                    .accessibilityIdentifier("settings.accent.\(accent.rawValue)")
                }
            }
            .frame(maxWidth: 268, alignment: .leading)
        }
        .padding(18)
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius)
    }

    private func accentMenu(selectedAccent: Color) -> some View {
        Menu {
            ForEach(AppAccentColor.allCases) { accent in
                Button {
                    appAccentColorID = accent.rawValue
                } label: {
                    HStack {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 10, height: 10)
                        Text(accent.displayName)
                        Spacer()
                        if accent == AppAccentColor.fromStoredValue(appAccentColorID) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .tint(selectedAccent)
        .accessibilityLabel("Accent Color")
        .accessibilityValue(AppAccentColor.fromStoredValue(appAccentColorID).displayName)
        .accessibilityIdentifier("settings.accentColorMenu")
    }

    private func healthPanel(selectedAccent: Color) -> some View {
        VStack(spacing: 14) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        healthLabel(selectedAccent: selectedAccent)
                        HealthStatusBadge(status: healthKitStatusLabel, isConnected: isHealthKitAuthorized)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            healthLabel(selectedAccent: selectedAccent)
                            Spacer(minLength: 6)
                            HealthStatusBadge(status: healthKitStatusLabel, isConnected: isHealthKitAuthorized)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 12) {
                            healthLabel(selectedAccent: selectedAccent)
                            HealthStatusBadge(status: healthKitStatusLabel, isConnected: isHealthKitAuthorized)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            Text(isHealthKitAuthorized
                 ? "Your workouts can sync with Apple Health."
                 : "Connect to sync your workouts. You can keep logging without connecting.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            if !isHealthKitAuthorized {
                Button {
                    authorizeHealthKit()
                } label: {
                    Group {
                        if isAuthorizing {
                            ProgressView()
                        } else {
                            Label("Connect Apple Health", systemImage: "heart")
                                .font(.subheadline.weight(.bold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                }
                .buttonStyle(
                    SkeuomorphicButtonStyle(
                        kind: .primary,
                        accent: selectedAccent,
                        cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                            outerRadius: FormLayoutMetrics.heroCornerRadius,
                            inset: FormLayoutMetrics.screenMargin
                        )
                    )
                )
                .disabled(isAuthorizing || !healthKitManager.isAvailable)
                .accessibilityIdentifier("settings.enableHealthKitButton")
            }

            Button {
                exportLatestWorkout()
            } label: {
                Group {
                    if isExporting {
                        ProgressView()
                    } else {
                        Label("Sync latest workout to Health", systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.bold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
            }
            .buttonStyle(
                SkeuomorphicButtonStyle(
                    kind: .secondary,
                    accent: selectedAccent,
                    cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                        outerRadius: FormLayoutMetrics.heroCornerRadius,
                        inset: FormLayoutMetrics.screenMargin
                    )
                )
            )
            .disabled(!isHealthKitAuthorized || isExporting || exerciseService.exercises.isEmpty)
            .accessibilityIdentifier("settings.exportWorkoutButton")

            if let statusMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(selectedAccent)
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .skeuomorphicInset(
                    cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                        outerRadius: FormLayoutMetrics.heroCornerRadius,
                        inset: FormLayoutMetrics.screenMargin
                    ),
                    accent: selectedAccent
                )
            }
        }
        .padding(16)
        .skeuomorphicPanel(
            cornerRadius: FormLayoutMetrics.heroCornerRadius,
            level: .hero,
            accent: selectedAccent
        )
    }

    private func healthLabel(selectedAccent: Color) -> some View {
        HStack(spacing: 14) {
            SkeuomorphicMetalIcon(
                systemName: "heart.fill",
                size: 52,
                accent: selectedAccent
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("Apple Health")
                    .font(.headline.weight(.bold))
                Text("Workout sync")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var healthKitStatusLabel: String {
        guard healthKitManager.isAvailable else { return "Unavailable" }
        switch healthKitManager.workoutAuthorizationStatus {
        case .sharingDenied:
            return "Denied"
        case .notDetermined:
            return "Not enabled"
        case .sharingAuthorized:
            return "Authorized"
        @unknown default:
            return "Unknown"
        }
    }

    private var isHealthKitAuthorized: Bool {
        healthKitManager.workoutAuthorizationStatus == .sharingAuthorized
    }

    private func authorizeHealthKit() {
        statusMessage = nil
        isAuthorizing = true
        Task {
            do {
                try await healthKitManager.requestAuthorization()
                statusMessage = "Apple Health connected."
            } catch {
                statusMessage = error.localizedDescription
            }
            isAuthorizing = false
        }
    }

    private func exportLatestWorkout() {
        statusMessage = nil
        isExporting = true
        Task {
            defer { isExporting = false }
            do {
                switch try await healthKitManager.exportLatestWorkout(from: exerciseService) {
                case .exported:
                    statusMessage = "Workout exported to Health."
                case .alreadyExported:
                    statusMessage = "Your latest strength workout is already synced."
                case .noWorkout:
                    statusMessage = "No strength workouts to export yet."
                case .tooRecent:
                    statusMessage = "This workout hasn’t ended yet."
                case .inProgress:
                    statusMessage = "A workout is already syncing."
                }
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}

private struct HealthStatusBadge: View {
    let status: String
    let isConnected: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(status)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings.healthkitStatusLabel")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .skeuomorphicInset(cornerRadius: 999)
    }
}

#Preview {
    SettingsView()
}
