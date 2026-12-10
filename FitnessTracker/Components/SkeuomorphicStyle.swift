import SwiftUI
import UIKit

/// Compatibility-facing names for the shared Form / Athletic Hardware system.
/// The public names intentionally remain stable so the treatment can evolve
/// without disturbing screen behavior or accessibility contracts.
enum SkeuomorphicSurfaceLevel {
    case raised
    case recessed
    case hero
}

/// Shared layout rhythm for the Form / Athletic Hardware interface.
///
/// Keeping these values centralized prevents adjacent screens and nested
/// surfaces from drifting onto different visual rails. The radii follow the
/// current Apple design system's circle / capsule / concentric-rectangle
/// vocabulary while leaving the material treatment distinctly Form.
enum FormLayoutMetrics {
    static let screenMargin: CGFloat = 20
    static let compactScreenMargin: CGFloat = 8
    static let modalMargin: CGFloat = 24

    static let heroCornerRadius: CGFloat = 24
    static let cardCornerRadius: CGFloat = 20
    static let controlCornerRadius: CGFloat = 14
    static let insetCornerRadius: CGFloat = 12
    static let smallCornerRadius: CGFloat = 8

    static let minimumHitTarget: CGFloat = 44

    static func concentricCornerRadius(
        outerRadius: CGFloat,
        inset: CGFloat,
        minimum: CGFloat = smallCornerRadius
    ) -> CGFloat {
        max(minimum, outerRadius - inset)
    }
}

/// One elevation scale for every cast shadow in the Form hardware system.
/// Material highlights, status glows, and plate embossing intentionally live
/// outside this scale because they describe a surface rather than elevation.
enum FormShadowElevation {
    case contact
    case control
    case raised
    case hero
    case floating
}

private struct FormShadowValues {
    let opacity: Double
    let radius: CGFloat
    let distance: CGFloat
}

private extension FormShadowElevation {
    func values(for colorScheme: ColorScheme) -> FormShadowValues {
        let isDark = colorScheme == .dark

        switch self {
        case .contact:
            return FormShadowValues(
                opacity: isDark ? 0.18 : 0.06,
                radius: 1,
                distance: 0.5
            )
        case .control:
            return FormShadowValues(
                opacity: isDark ? 0.32 : 0.12,
                radius: 3,
                distance: 2
            )
        case .raised:
            return FormShadowValues(
                opacity: isDark ? 0.30 : 0.10,
                radius: 6,
                distance: 3
            )
        case .hero:
            return FormShadowValues(
                opacity: isDark ? 0.36 : 0.12,
                radius: 10,
                distance: 5
            )
        case .floating:
            return FormShadowValues(
                opacity: isDark ? 0.44 : 0.18,
                radius: 14,
                distance: 8
            )
        }
    }
}

/// Shared scene lighting state. A passive window observer updates this model
/// after a short hold, allowing every elevated surface to cast in the same
/// direction without adding competing gestures to individual controls.
final class FormShadowInteractionModel: ObservableObject {
    static let shared = FormShadowInteractionModel()

    private struct State {
        var isActive = false
        var castDirection = CGVector.zero
        var lastNormalizedPoint = CGPoint(x: 0.5, y: 0.5)
        var revision = 0
    }

    @Published private var state = State()

    var isActive: Bool { state.isActive }
    var castDirection: CGVector { state.castDirection }

    private init() {}

    func update(location: CGPoint, in bounds: CGRect) {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let normalizedX = min(1, max(0, location.x / bounds.width))
        let normalizedY = min(1, max(0, location.y / bounds.height))
        let quantizedPoint = CGPoint(
            x: (normalizedX * 100).rounded() / 100,
            y: (normalizedY * 100).rounded() / 100
        )

        guard !state.isActive || quantizedPoint != state.lastNormalizedPoint else {
            return
        }

        // A sustained touch moves the light slightly. At rest the cast is centered.
        state = State(
            isActive: true,
            castDirection: CGVector(dx: 0.5 - quantizedPoint.x, dy: 0.5 - quantizedPoint.y),
            lastNormalizedPoint: quantizedPoint,
            revision: state.revision + 1
        )
    }

    #if DEBUG
    func applyTestOverride(x: CGFloat, y: CGFloat) {
        update(
            location: CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y))),
            in: CGRect(x: 0, y: 0, width: 1, height: 1)
        )
    }
    #endif

    func reset(animated: Bool) {
        guard state.isActive else { return }

        let changes = {
            self.state = State(lastNormalizedPoint: self.state.lastNormalizedPoint, revision: self.state.revision)
        }

        if animated {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                changes()
            }
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction, changes)
        }
    }

    var accessibilityValue: String {
        let status = state.isActive ? "active" : "idle"
        return "\(status);revision=\(state.revision);x=\(Int((state.lastNormalizedPoint.x * 100).rounded()));y=\(Int((state.lastNormalizedPoint.y * 100).rounded()))"
    }
}

private struct FormShadowModifier: ViewModifier {
    let elevation: FormShadowElevation

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @ObservedObject private var interaction = FormShadowInteractionModel.shared

    func body(content: Content) -> some View {
        let values = elevation.values(for: colorScheme)
        let direction = effectiveDirection

        content
            // Cast one silhouette so labels, icons and inner strokes don't cast their own shadows.
            .compositingGroup()
            .shadow(
                color: Color.black.opacity(values.opacity),
                radius: values.radius,
                x: direction.dx * values.distance,
                y: direction.dy * values.distance
            )
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86),
                value: interaction.isActive
            )
    }

    private var effectiveDirection: CGVector {
        guard interaction.isActive,
              !reduceMotion,
              !voiceOverEnabled
        else {
            return .zero
        }
        return interaction.castDirection
    }
}

private struct FormInteractiveShadowModifier: ViewModifier {
    let elevation: FormShadowElevation
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .modifier(
                FormShadowModifier(
                    elevation: isPressed ? .contact : elevation
                )
            )
            .animation(
                reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.82),
                value: isPressed
            )
    }
}

extension View {
    @ViewBuilder
    func formShadow(elevation: FormShadowElevation?) -> some View {
        if let elevation {
            modifier(FormShadowModifier(elevation: elevation))
        } else {
            self
        }
    }

    func formInteractiveShadow(
        elevation: FormShadowElevation,
        isPressed: Bool
    ) -> some View {
        modifier(
            FormInteractiveShadowModifier(
                elevation: elevation,
                isPressed: isPressed
            )
        )
    }
}

/// Installs one passive recognizer on the scene window. It observes a
/// touch-and-hold without cancelling, delaying, or taking priority over the
/// app's buttons, scrolling, swipe actions, chart gestures, or plate drags.
struct FormShadowInteractionLayer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    #if DEBUG
    private let exposesDebugProbe = ProcessInfo.processInfo.arguments.contains(
        "UI_TEST_SHADOW_PROBE"
    )
    #endif

    var body: some View {
        observer
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var observer: some View {
        #if DEBUG
        if exposesDebugProbe {
            FormShadowDebugProbe(
                isEnabled: !reduceMotion && !voiceOverEnabled
            )
        } else {
            FormShadowTouchObserver(
                isEnabled: !reduceMotion && !voiceOverEnabled
            )
            .accessibilityHidden(true)
        }
        #else
        FormShadowTouchObserver(
            isEnabled: !reduceMotion && !voiceOverEnabled
        )
        .accessibilityHidden(true)
        #endif
    }
}

#if DEBUG
/// Keeps the production interaction host out of the model's invalidation
/// path. Only UI tests that request the probe need to redraw this tiny view
/// as the held-finger lighting value changes.
private struct FormShadowDebugProbe: View {
    let isEnabled: Bool

    @ObservedObject private var interaction = FormShadowInteractionModel.shared

    var body: some View {
        FormShadowTouchObserver(isEnabled: isEnabled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Interactive shadows")
            .accessibilityValue(interaction.accessibilityValue)
            .accessibilityIdentifier("app.shadowInteractionProbe")
    }
}
#endif

private struct FormShadowTouchObserver: UIViewRepresentable {
    let isEnabled: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WindowAttachmentView {
        let view = WindowAttachmentView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: WindowAttachmentView, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(
        _ uiView: WindowAttachmentView,
        coordinator: Coordinator
    ) {
        uiView.onWindowChange = nil
        coordinator.attach(to: nil)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var attachedWindow: UIWindow?
        private let interaction = FormShadowInteractionModel.shared
        private lazy var recognizer: UILongPressGestureRecognizer = {
            let recognizer = UILongPressGestureRecognizer(
                target: self,
                action: #selector(handleGesture(_:))
            )
            recognizer.minimumPressDuration = 0.16
            // A normal scroll should fail this observer before it activates.
            // A deliberate hold still recognizes after 160 ms, after which
            // UIKit allows unrestricted movement for the lighting effect.
            recognizer.allowableMovement = 12
            recognizer.numberOfTouchesRequired = 1
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }()

        var isEnabled = true {
            didSet {
                guard oldValue != isEnabled else { return }
                recognizer.isEnabled = isEnabled
                if !isEnabled {
                    interaction.reset(animated: false)
                }
            }
        }

        func attach(to window: UIWindow?) {
            guard attachedWindow !== window else { return }

            if let attachedWindow {
                attachedWindow.removeGestureRecognizer(recognizer)
                interaction.reset(animated: false)
            }

            attachedWindow = window
            if let window {
                window.addGestureRecognizer(recognizer)
                recognizer.isEnabled = isEnabled
            } else {
                interaction.reset(animated: false)
            }
        }

        @objc
        private func handleGesture(_ recognizer: UILongPressGestureRecognizer) {
            guard isEnabled,
                  !UIAccessibility.isVoiceOverRunning,
                  let window = attachedWindow
            else {
                interaction.reset(animated: false)
                return
            }

            switch recognizer.state {
            case .began, .changed:
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    interaction.update(
                        location: recognizer.location(in: window),
                        in: window.bounds
                    )
                }
            case .ended, .cancelled, .failed:
                interaction.reset(animated: true)
            default:
                break
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    final class WindowAttachmentView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }
}

/// Shared surface colors for home, logging, detail, onboarding and settings.
enum FormPalette {
    static func canvas(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 17 / 255, green: 18 / 255, blue: 18 / 255)
            : Color(red: 239 / 255, green: 235 / 255, blue: 227 / 255)
    }

    static func raised(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 41 / 255, green: 42 / 255, blue: 41 / 255)
            : Color(red: 250 / 255, green: 248 / 255, blue: 242 / 255)
    }

    static func molded(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 33 / 255, green: 34 / 255, blue: 33 / 255)
            : Color(red: 244 / 255, green: 241 / 255, blue: 234 / 255)
    }

    static func recessed(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 24 / 255, green: 25 / 255, blue: 24 / 255)
            : Color(red: 231 / 255, green: 228 / 255, blue: 220 / 255)
    }

    static func hairline(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
    }
}

struct SkeuomorphicScreenBackground: View {
    var accent: Color = .accentColor

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        FormPalette.canvas(for: colorScheme)
            .overlay {
                if !reduceTransparency {
                    accent.opacity(colorScheme == .dark ? 0.022 : 0.012)
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// Panels share a continuous outline. Fill and elevation distinguish raised and inset surfaces.
struct FormPanelModifier: ViewModifier {
    let cornerRadius: CGFloat
    let recessed: Bool
    let shadowElevation: FormShadowElevation?
    var activeBorder: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                shape
                    .fill(recessed ? FormPalette.recessed(for: colorScheme) : FormPalette.raised(for: colorScheme))
                    .overlay {
                        shape.strokeBorder(
                            activeBorder ?? FormPalette.hairline(for: colorScheme),
                            lineWidth: contrast == .increased || activeBorder != nil ? 1.5 : 1
                        )
                    }
                    .formShadow(elevation: shadowElevation)
            }
    }
}

struct SkeuomorphicButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case compact
        case circular
    }

    var kind: Kind = .secondary
    var accent: Color? = nil
    var cornerRadius: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        SkeuomorphicButtonBody(
            configuration: configuration,
            kind: kind,
            accent: accent,
            requestedCornerRadius: cornerRadius
        )
    }
}

private struct SkeuomorphicButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: SkeuomorphicButtonStyle.Kind
    let accent: Color?
    let requestedCornerRadius: CGFloat?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppAccentColor.storageKey) private var appAccentColorID = AppAccentColor.defaultAccent.rawValue

    private var cornerRadius: CGFloat {
        if let requestedCornerRadius {
            return requestedCornerRadius
        }
        switch kind {
        case .primary, .secondary: return FormLayoutMetrics.controlCornerRadius
        case .compact: return FormLayoutMetrics.insetCornerRadius
        case .circular: return 999
        }
    }

    var body: some View {
        configuration.label
            .foregroundStyle(kind == .primary ? primaryForeground : Color.primary)
            .background {
                buttonShape.fill(buttonFill)
            }
            .overlay {
                buttonShape.stroke(
                    FormPalette.hairline(for: colorScheme),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                )
            }
            .overlay {
                insetButtonShape(by: innerStrokeInset)
                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.11 : 0.40), lineWidth: 0.6)
                    .padding(innerStrokeInset)
            }
            .formInteractiveShadow(
                elevation: .control,
                isPressed: configuration.isPressed
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .offset(y: configuration.isPressed ? 1.2 : 0)
            .opacity(isEnabled ? 1 : 0.42)
            .animation(
                reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.76),
                value: configuration.isPressed
            )
    }

    private var buttonShape: AnyShape {
        if kind == .circular {
            return AnyShape(Circle())
        }
        return AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var innerStrokeInset: CGFloat { 1.4 }

    private func insetButtonShape(by inset: CGFloat) -> AnyShape {
        if kind == .circular {
            return AnyShape(Circle())
        }
        return AnyShape(
            RoundedRectangle(
                cornerRadius: max(0, cornerRadius - inset),
                style: .continuous
            )
        )
    }

    private var buttonFill: Color {
        switch kind {
        case .primary: effectiveAccent
        case .secondary: FormPalette.raised(for: colorScheme)
        case .compact, .circular: FormPalette.molded(for: colorScheme)
        }
    }

    private var primaryForeground: Color {
        let traits = UITraitCollection(
            userInterfaceStyle: colorScheme == .dark ? .dark : .light
        )
        let resolved = UIColor(effectiveAccent).resolvedColor(with: traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return .white
        }

        func linearized(_ component: CGFloat) -> CGFloat {
            component <= 0.04045
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }

        let luminance = 0.2126 * linearized(red)
            + 0.7152 * linearized(green)
            + 0.0722 * linearized(blue)
        let contrastAgainstBlack = (luminance + 0.05) / 0.05
        let contrastAgainstWhite = 1.05 / (luminance + 0.05)
        return contrastAgainstBlack >= contrastAgainstWhite ? .black : .white
    }

    private var effectiveAccent: Color {
        accent ?? AppAccentColor.fromStoredValue(appAccentColorID).color
    }

}

struct SkeuomorphicMetalIcon: View {
    let systemName: String
    var size: CGFloat = 48
    var accent: Color = .accentColor

    @Environment(\.colorScheme) private var colorScheme

    private var outerCornerRadius: CGFloat { size * 0.28 }
    private var iconInset: CGFloat { size * 0.14 }
    private var innerCornerRadius: CGFloat { max(0, outerCornerRadius - iconInset) }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: outerCornerRadius, style: .continuous)
                .fill(FormPalette.raised(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: outerCornerRadius, style: .continuous)
                        .strokeBorder(FormPalette.hairline(for: colorScheme), lineWidth: 1)
                }
                .formShadow(elevation: .control)

            RoundedRectangle(cornerRadius: innerCornerRadius, style: .continuous)
                .fill(FormPalette.recessed(for: colorScheme))
                .padding(iconInset)
                .overlay {
                    RoundedRectangle(cornerRadius: innerCornerRadius, style: .continuous)
                        .strokeBorder(accent.opacity(0.22), lineWidth: 1)
                        .padding(iconInset)
                }

            Image(systemName: systemName)
                .font(.system(size: size * 0.35, weight: .bold))
                .foregroundStyle(accent)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SkeuomorphicSectionHeader: View {
    let title: String
    var systemName: String? = nil
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 9) {
            if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26, height: 26)
                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.8)
                    }
            }
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
            Spacer(minLength: 10)
            if let detail {
                Text(detail)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
    }
}

struct SkeuomorphicDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(FormPalette.hairline(for: colorScheme))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

extension View {
    func skeuomorphicPanel(
        cornerRadius: CGFloat = FormLayoutMetrics.cardCornerRadius,
        level: SkeuomorphicSurfaceLevel = .raised,
        accent: Color = .accentColor
    ) -> some View {
        modifier(
            FormPanelModifier(
                cornerRadius: cornerRadius,
                recessed: level == .recessed,
                shadowElevation: level == .recessed ? nil : (level == .hero ? .hero : .raised)
            )
        )
    }

    func skeuomorphicInset(
        cornerRadius: CGFloat = FormLayoutMetrics.insetCornerRadius,
        accent: Color = .accentColor
    ) -> some View {
        skeuomorphicPanel(cornerRadius: cornerRadius, level: .recessed, accent: accent)
    }
}
