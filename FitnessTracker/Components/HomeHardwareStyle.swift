import SwiftUI

/// Home-specific materials for the Form / Athletic Hardware direction.
///
/// The selected app finish supplies the action color while the rest of the
/// home screen reads as molded polymer, rubber, and aluminum.
enum HomeFormHardware {
    static var accent: Color { AppAccentColor.currentColor }

    static func accentForeground(for colorScheme: ColorScheme) -> Color {
        AppAccentColor.contrastingForeground(on: accent, colorScheme: colorScheme)
    }
}

extension View {
    func homeHardwarePanel(
        cornerRadius: CGFloat = FormLayoutMetrics.cardCornerRadius,
        shadowElevation: FormShadowElevation? = .raised,
        isPressed: Bool = false
    ) -> some View {
        modifier(
            FormPanelModifier(
                cornerRadius: cornerRadius,
                recessed: isPressed,
                shadowElevation: shadowElevation
            )
        )
    }

    func homeHardwareRecessed(
        cornerRadius: CGFloat = FormLayoutMetrics.insetCornerRadius
    ) -> some View {
        modifier(FormPanelModifier(cornerRadius: cornerRadius, recessed: true, shadowElevation: nil))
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
