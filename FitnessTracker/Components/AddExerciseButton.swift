//
//  AddButton.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 10/15/25.
//

import SwiftUI

/// Home-specific materials for the Form / Athletic Hardware direction.
///
/// The selected app finish supplies the action color while the rest of the
/// home screen reads as molded polymer, rubber, and aluminum.
enum HomeFormHardware {
    static var accent: Color { AppAccentColor.currentColor }

    static func accentHighlight(for colorScheme: ColorScheme) -> Color {
        AppAccentColor.highlight(for: accent, colorScheme: colorScheme)
    }

    static func accentForeground(for colorScheme: ColorScheme) -> Color {
        AppAccentColor.contrastingForeground(on: accent, colorScheme: colorScheme)
    }

    static func canvas(for colorScheme: ColorScheme) -> Color {
        FormPalette.canvas(for: colorScheme)
    }

    static func raisedTop(for colorScheme: ColorScheme) -> Color {
        FormPalette.raisedTop(for: colorScheme)
    }

    static func raisedBottom(for colorScheme: ColorScheme) -> Color {
        FormPalette.raisedBottom(for: colorScheme)
    }

    static func pressedTop(for colorScheme: ColorScheme) -> Color {
        FormPalette.recessedTop(for: colorScheme)
    }

    static func pressedBottom(for colorScheme: ColorScheme) -> Color {
        FormPalette.recessedBottom(for: colorScheme)
    }

    static func recessed(for colorScheme: ColorScheme) -> Color {
        FormPalette.recessedTop(for: colorScheme)
    }

    static func aluminumEdge(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.white.opacity(0.22)
            : Color.white.opacity(0.88)
    }

    static func lowEdge(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.black.opacity(0.78)
            : Color.black.opacity(0.24)
    }
}

struct HomeHardwarePanelModifier: ViewModifier {
    let cornerRadius: CGFloat
    let shadowElevation: FormShadowElevation?
    let isPressed: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                shape.fill(
                    LinearGradient(
                        colors: isPressed
                            ? [
                                HomeFormHardware.pressedTop(for: colorScheme),
                                HomeFormHardware.pressedBottom(for: colorScheme),
                            ]
                            : [
                                HomeFormHardware.raisedTop(for: colorScheme),
                                HomeFormHardware.raisedBottom(for: colorScheme),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: isPressed
                            ? [
                                HomeFormHardware.lowEdge(for: colorScheme),
                                Color.black.opacity(colorScheme == .dark ? 0.12 : 0.05),
                                HomeFormHardware.aluminumEdge(for: colorScheme).opacity(0.72),
                            ]
                            : [
                                HomeFormHardware.aluminumEdge(for: colorScheme),
                                Color.white.opacity(colorScheme == .dark ? 0.035 : 0.20),
                                HomeFormHardware.lowEdge(for: colorScheme),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
            .formShadow(elevation: shadowElevation)
    }
}

struct HomeHardwareRecessedModifier: ViewModifier {
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                shape.fill(HomeFormHardware.recessed(for: colorScheme))
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            HomeFormHardware.lowEdge(for: colorScheme),
                            Color.clear,
                            HomeFormHardware.aluminumEdge(for: colorScheme).opacity(0.60),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
    }
}

extension View {
    func homeHardwarePanel(
        cornerRadius: CGFloat = FormLayoutMetrics.cardCornerRadius,
        shadowElevation: FormShadowElevation? = .raised,
        isPressed: Bool = false
    ) -> some View {
        modifier(
            HomeHardwarePanelModifier(
                cornerRadius: cornerRadius,
                shadowElevation: shadowElevation,
                isPressed: isPressed
            )
        )
    }

    func homeHardwareRecessed(
        cornerRadius: CGFloat = FormLayoutMetrics.insetCornerRadius
    ) -> some View {
        modifier(HomeHardwareRecessedModifier(cornerRadius: cornerRadius))
    }
}

private struct HomeWorkoutRowPressedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var homeWorkoutRowIsPressed: Bool {
        get { self[HomeWorkoutRowPressedKey.self] }
        set { self[HomeWorkoutRowPressedKey.self] = newValue }
    }
}

struct HomeWorkoutRowPressStyle: ViewModifier {
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        content
            .environment(\.homeWorkoutRowIsPressed, isPressed)
            .overlay {
                RoundedRectangle(cornerRadius: FormLayoutMetrics.cardCornerRadius, style: .continuous)
                    .fill(HomeFormHardware.accent.opacity(isPressed ? (colorScheme == .dark ? 0.12 : 0.045) : 0))
                    .overlay {
                        RoundedRectangle(cornerRadius: FormLayoutMetrics.cardCornerRadius, style: .continuous)
                            .strokeBorder(
                                HomeFormHardware.accent.opacity(isPressed ? (colorSchemeContrast == .increased ? 0.85 : 0.42) : 0),
                                lineWidth: colorSchemeContrast == .increased ? 2 : 1
                            )
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .formInteractiveShadow(
                elevation: .raised,
                isPressed: isPressed
            )
            .scaleEffect(isPressed && !reduceMotion ? 0.985 : 1)
            .offset(y: isPressed && !reduceMotion ? 1 : 0)
            .animation(
                reduceMotion ? nil : (isPressed
                    ? .easeOut(duration: 0.10)
                    : .spring(response: 0.24, dampingFraction: 0.82)),
                value: isPressed
            )
    }

}

struct AddExerciseButton: View {
    @Binding private var isAddingWorkout: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let addWorkoutImpact = UIImpactFeedbackGenerator(style: .medium)

    init(isAddingWorkout: Binding<Bool>) {
        self._isAddingWorkout = isAddingWorkout
    }
    var body: some View {
        Button(action: {
            // Manual add flow should always start from exercise picker.
            SetLoggingSessionStore.clearRestoreRequest()
            isAddingWorkout = true
            addWorkoutImpact.impactOccurred()
        }) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .bold))
                .frame(width: 64, height: 64)
                .contentShape(Circle())
        }
        .buttonStyle(HomeFloatingActionButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel("Add workout")
        .accessibilityHint("Starts a new workout")
        .accessibilityIdentifier("home.addWorkoutButton")
    }
}

private struct HomeFloatingActionButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        HomeFloatingActionButtonBody(
            configuration: configuration,
            reduceMotion: reduceMotion
        )
    }
}

private struct HomeFloatingActionButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let reduceMotion: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(HomeFormHardware.accentForeground(for: colorScheme))
            .background {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                HomeFormHardware.accentHighlight(for: colorScheme),
                                HomeFormHardware.accent,
                                HomeFormHardware.accent.opacity(0.84),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .overlay {
                Circle()
                    .strokeBorder(Color.white.opacity(0.33), lineWidth: 1)
                    .padding(1)
            }
            .overlay {
                Circle()
                    .strokeBorder(
                        Color.black.opacity(0.38),
                        lineWidth: colorSchemeContrast == .increased ? 1.6 : 1
                    )
            }
            .formInteractiveShadow(
                elevation: .floating,
                isPressed: configuration.isPressed
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(
                reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}
