//
//  Extensions.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 10/16/25.
//
import SwiftUI
import UIKit

extension Double {
    /// Keep fractional plates intact everywhere a logged weight is displayed.
    var workoutWeightText: String {
        formatted(.number.precision(.fractionLength(0...2)))
    }
}

enum AppAccentColor: String, CaseIterable, Identifiable {
    static let storageKey = "appAccentColorID"
    static let defaultAccent: AppAccentColor = .vermilion
    private static let legacyGreenRawValue = "brat_green"
    private static let legacyStudioDefaultRawValue = "steel_blue"

    case vermilion = "form_vermilion"
    case steel = "steel_blue"
    case ocean = "ocean_blue"
    case sunset = "sunset_orange"
    case cherry = "cherry_red"
    case orchid = "orchid_pink"

    var id: String { rawValue }

    /// Steel Blue was the default in the previous visual system. It remains a
    /// decodable case for migration, but is intentionally omitted from the
    /// finish selector so choosing a finish always round-trips correctly.
    static var allCases: [AppAccentColor] {
        [.vermilion, .ocean, .sunset, .cherry, .orchid]
    }

    var displayName: String {
        switch self {
        case .vermilion: return "Form Vermilion"
        case .steel: return "Steel Blue"
        case .ocean: return "Ocean Blue"
        case .sunset: return "Sunset Orange"
        case .cherry: return "Cherry Red"
        case .orchid: return "Orchid Pink"
        }
    }

    var color: Color {
        Color(uiColor: uiColor)
    }

    var uiColor: UIColor {
        switch self {
        case .vermilion:
            return Self.adaptiveUIColor(
                light: UIColor(red: 179/255, green: 63/255, blue: 45/255, alpha: 1),
                dark: UIColor(red: 228/255, green: 106/255, blue: 80/255, alpha: 1),
                increasedLight: UIColor(red: 142/255, green: 42/255, blue: 30/255, alpha: 1),
                increasedDark: UIColor(red: 255/255, green: 130/255, blue: 104/255, alpha: 1)
            )
        case .steel:
            return Self.adaptiveUIColor(
                light: UIColor(red: 40/255, green: 106/255, blue: 128/255, alpha: 1),
                dark: UIColor(red: 93/255, green: 170/255, blue: 198/255, alpha: 1),
                increasedLight: UIColor(red: 26/255, green: 79/255, blue: 98/255, alpha: 1),
                increasedDark: UIColor(red: 126/255, green: 205/255, blue: 231/255, alpha: 1)
            )
        case .ocean:
            return Self.adaptiveUIColor(
                light: UIColor(red: 0/255, green: 94/255, blue: 168/255, alpha: 1),
                dark: UIColor(red: 74/255, green: 160/255, blue: 255/255, alpha: 1),
                increasedLight: UIColor(red: 0/255, green: 75/255, blue: 142/255, alpha: 1),
                increasedDark: UIColor(red: 105/255, green: 183/255, blue: 255/255, alpha: 1)
            )
        case .sunset:
            return Self.adaptiveUIColor(
                light: UIColor(red: 156/255, green: 73/255, blue: 10/255, alpha: 1),
                dark: UIColor(red: 240/255, green: 148/255, blue: 70/255, alpha: 1),
                increasedLight: UIColor(red: 128/255, green: 54/255, blue: 0/255, alpha: 1),
                increasedDark: UIColor(red: 255/255, green: 174/255, blue: 95/255, alpha: 1)
            )
        case .cherry:
            return Self.adaptiveUIColor(
                light: UIColor(red: 175/255, green: 40/255, blue: 64/255, alpha: 1),
                dark: UIColor(red: 235/255, green: 94/255, blue: 120/255, alpha: 1),
                increasedLight: UIColor(red: 143/255, green: 27/255, blue: 47/255, alpha: 1),
                increasedDark: UIColor(red: 255/255, green: 126/255, blue: 147/255, alpha: 1)
            )
        case .orchid:
            return Self.adaptiveUIColor(
                light: UIColor(red: 126/255, green: 48/255, blue: 160/255, alpha: 1),
                dark: UIColor(red: 207/255, green: 122/255, blue: 239/255, alpha: 1),
                increasedLight: UIColor(red: 98/255, green: 31/255, blue: 130/255, alpha: 1),
                increasedDark: UIColor(red: 225/255, green: 151/255, blue: 255/255, alpha: 1)
            )
        }
    }

    private static func adaptiveUIColor(
        light: UIColor,
        dark: UIColor,
        increasedLight: UIColor,
        increasedDark: UIColor
    ) -> UIColor {
        UIColor { traits in
            let usesIncreasedContrast = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return usesIncreasedContrast ? increasedDark : dark
            }
            return usesIncreasedContrast ? increasedLight : light
        }
    }

    static func fromStoredValue(_ value: String) -> AppAccentColor {
        if value == legacyGreenRawValue || value == legacyStudioDefaultRawValue {
            return defaultAccent
        }
        return AppAccentColor(rawValue: value) ?? defaultAccent
    }

    static func migrateStoredValueIfNeeded(in defaults: UserDefaults = .standard) {
        guard let storedValue = defaults.string(forKey: storageKey) else { return }
        let resolvedValue = fromStoredValue(storedValue).rawValue
        if storedValue != resolvedValue {
            defaults.set(resolvedValue, forKey: storageKey)
        }
    }

    /// The currently selected finish. Keeping this lookup centralized lets
    /// custom hardware controls honor the same AppStorage contract as SwiftUI
    /// tint without coupling those reusable controls to a specific screen.
    static var current: AppAccentColor {
        let storedValue = UserDefaults.standard.string(forKey: storageKey)
            ?? defaultAccent.rawValue
        return fromStoredValue(storedValue)
    }

    static var currentColor: Color {
        current.color
    }

    /// Chooses whichever neutral foreground has the stronger contrast against
    /// a resolved accent in the active appearance.
    static func contrastingForeground(
        on accent: Color,
        colorScheme: ColorScheme
    ) -> Color {
        guard let components = resolvedComponents(of: accent, colorScheme: colorScheme) else {
            return colorScheme == .dark ? .black : .white
        }

        func linearized(_ component: CGFloat) -> CGFloat {
            component <= 0.04045
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }

        let luminance = 0.2126 * linearized(components.red)
            + 0.7152 * linearized(components.green)
            + 0.0722 * linearized(components.blue)
        let contrastAgainstBlack = (luminance + 0.05) / 0.05
        let contrastAgainstWhite = 1.05 / (luminance + 0.05)
        return contrastAgainstBlack >= contrastAgainstWhite ? .black : .white
    }

    static func highlight(
        for accent: Color,
        colorScheme: ColorScheme,
        amount: CGFloat = 0.18
    ) -> Color {
        guard let components = resolvedComponents(of: accent, colorScheme: colorScheme) else {
            return accent
        }
        let clampedAmount = min(max(amount, 0), 1)
        return Color(
            red: components.red + (1 - components.red) * clampedAmount,
            green: components.green + (1 - components.green) * clampedAmount,
            blue: components.blue + (1 - components.blue) * clampedAmount
        )
    }

    private static func resolvedComponents(
        of color: Color,
        colorScheme: ColorScheme
    ) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
        let traits = UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        )
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return nil
        }
        return (red, green, blue)
    }
}

enum AppDesignColor {
    static let success = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 85/255, green: 173/255, blue: 112/255, alpha: 1.0)
            : UIColor(red: 33/255, green: 107/255, blue: 57/255, alpha: 1.0)
    })

    static let successForeground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : .white
    })

    static let warning = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 232/255, green: 171/255, blue: 69/255, alpha: 1.0)
            : UIColor(red: 150/255, green: 96/255, blue: 13/255, alpha: 1.0)
    })

    static let danger = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 237/255, green: 101/255, blue: 91/255, alpha: 1.0)
            : UIColor(red: 175/255, green: 48/255, blue: 43/255, alpha: 1.0)
    })
}

struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0
    let enabled: Bool

    @State private var startPoint = UnitPoint(x: -0.2, y: -0.2)
    @State private var endPoint = UnitPoint(x: 0, y: 0)
    func body(content: Content) -> some View {
        if enabled && !reduceMotion {
            content
                .mask(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color.black.opacity(0.3),
                            Color.black,
                            Color.black.opacity(0.3)
                        ]),
                        startPoint: startPoint,
                        endPoint: endPoint
                    )
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now()) {
                            withAnimation(
                                Animation.linear(duration: 2.0)
                                    .repeatForever(autoreverses: false)
                            ) {
                                startPoint = UnitPoint(x: 1.2, y: 1.2)
                                endPoint = UnitPoint(x: 1, y: 1)
                            }
                        }
                    }
                )
        } else {
            content
        }
    }
}

extension View {
    func shimmer(enabled: Bool) -> some View {
        modifier(ShimmerModifier(enabled: enabled))
    }
}
