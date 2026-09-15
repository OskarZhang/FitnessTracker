//
//  NumberPad.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 10/16/25.
//

import SwiftUI

enum SetLoggingEditorMetrics {
    static let compactHeight: CGFloat = 244
    static let standardHeight: CGFloat = 304
    static let accessibilityHeight: CGFloat = 360

    static func height(compact: Bool, accessibility: Bool) -> CGFloat {
        if accessibility && !compact {
            return accessibilityHeight
        }
        return compact ? compactHeight : standardHeight
    }
}

/// Material tokens shared by the workout-entry controls. The Form direction
/// keeps the surrounding UI adaptive while making touch targets feel like
/// molded athletic hardware.
enum WorkoutFormHardware {
    static var accent: Color { AppAccentColor.currentColor }
    static let bone = Color(red: 247 / 255, green: 243 / 255, blue: 234 / 255)
    static let graphite = Color(red: 23 / 255, green: 25 / 255, blue: 26 / 255)
    static let rubber = Color(red: 37 / 255, green: 39 / 255, blue: 40 / 255)
    static let aluminum = Color(red: 170 / 255, green: 169 / 255, blue: 163 / 255)

    static func accentHighlight(for colorScheme: ColorScheme) -> Color {
        AppAccentColor.highlight(for: accent, colorScheme: colorScheme)
    }

    static func accentForeground(for colorScheme: ColorScheme) -> Color {
        AppAccentColor.contrastingForeground(on: accent, colorScheme: colorScheme)
    }

    static func moldedSurface(for colorScheme: ColorScheme) -> Color {
        FormPalette.raisedBottom(for: colorScheme)
    }

    static func raisedSurface(for colorScheme: ColorScheme) -> Color {
        FormPalette.raisedTop(for: colorScheme)
    }

    static func recessedSurface(for colorScheme: ColorScheme) -> Color {
        FormPalette.recessedTop(for: colorScheme)
    }

    static func hairline(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.white.opacity(0.13)
            : Color.black.opacity(0.16)
    }
}

enum WorkoutFormPanelDepth {
    case raised
    case recessed
}

/// A border-only shell for the shared weight/repetition editor. The shell is
/// intentionally transparent so the screen canvas remains continuous when the
/// focused editor changes modes.
struct WorkoutFormEditorBorder: View {
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [
                        WorkoutFormHardware.aluminum.opacity(colorScheme == .dark ? 0.3 : 0.46),
                        WorkoutFormHardware.hairline(for: colorScheme),
                        Color.black.opacity(colorScheme == .dark ? 0.56 : 0.14),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: colorSchemeContrast == .increased ? 1.6 : 1
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct WorkoutFormPanelModifier: ViewModifier {
    let cornerRadius: CGFloat
    let depth: WorkoutFormPanelDepth
    let active: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        content
            .background {
                shape
                    .fill(
                        depth == .raised
                            ? WorkoutFormHardware.moldedSurface(for: colorScheme)
                            : WorkoutFormHardware.recessedSurface(for: colorScheme)
                    )
                    .overlay {
                        shape.strokeBorder(
                            edgeGradient,
                            lineWidth: colorSchemeContrast == .increased
                                ? 1.6
                                : (active ? 1.5 : 1)
                        )
                    }
                    .overlay {
                        if depth == .raised {
                            insetShape(by: innerStrokeInset)
                                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.045 : 0.46), lineWidth: 0.7)
                                .padding(innerStrokeInset)
                        }
                    }
                    .formShadow(elevation: depth == .raised ? .raised : nil)
            }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var innerStrokeInset: CGFloat { 1 }

    private func insetShape(by inset: CGFloat) -> RoundedRectangle {
        RoundedRectangle(
            cornerRadius: max(0, cornerRadius - inset),
            style: .continuous
        )
    }

    private var edgeGradient: LinearGradient {
        LinearGradient(
            colors: active
                ? [
                    AppAccentColor.highlight(
                        for: WorkoutFormHardware.accent,
                        colorScheme: colorScheme,
                        amount: 0.24
                    ),
                    WorkoutFormHardware.accent.opacity(0.62),
                ]
                : [
                    WorkoutFormHardware.aluminum.opacity(colorScheme == .dark ? 0.3 : 0.46),
                    WorkoutFormHardware.hairline(for: colorScheme),
                    Color.black.opacity(colorScheme == .dark ? 0.56 : 0.14),
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

}

struct WorkoutFormButtonStyle: ButtonStyle {
    enum Kind {
        case molded
        case key
        case accent
        case puck
    }

    var kind: Kind = .molded
    var isSelected = false
    var cornerRadius: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        WorkoutFormButtonBody(
            configuration: configuration,
            kind: kind,
            isSelected: isSelected,
            requestedCornerRadius: cornerRadius
        )
    }
}

private struct WorkoutFormButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: WorkoutFormButtonStyle.Kind
    let isSelected: Bool
    let requestedCornerRadius: CGFloat?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .foregroundStyle(foregroundColor)
            .background {
                buttonShape
                    .fill(buttonFill)
                    .overlay {
                        buttonShape.strokeBorder(
                            edgeGradient,
                            lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
                        )
                    }
                    .overlay {
                        insetButtonShape(by: innerStrokeInset)
                            .strokeBorder(Color.white.opacity(innerHighlightOpacity), lineWidth: 0.7)
                            .padding(innerStrokeInset)
                    }
                    .formInteractiveShadow(
                        elevation: .control,
                        isPressed: configuration.isPressed
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(isEnabled ? 1 : 0.42)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }

    private var buttonCornerRadius: CGFloat {
        kind == .puck
            ? 999
            : (requestedCornerRadius
                ?? (kind == .key
                    ? FormLayoutMetrics.insetCornerRadius
                    : FormLayoutMetrics.controlCornerRadius))
    }

    private var buttonShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: buttonCornerRadius, style: .continuous)
    }

    private var innerStrokeInset: CGFloat { 1.2 }

    private func insetButtonShape(by inset: CGFloat) -> RoundedRectangle {
        RoundedRectangle(
            cornerRadius: max(0, buttonCornerRadius - inset),
            style: .continuous
        )
    }

    private var buttonFill: Color {
        if kind == .accent || isSelected {
            return WorkoutFormHardware.accent
        }
        return kind == .key
            ? WorkoutFormHardware.raisedSurface(for: colorScheme)
            : WorkoutFormHardware.moldedSurface(for: colorScheme)
    }

    private var foregroundColor: Color {
        guard kind == .accent || isSelected else { return .primary }
        return AppAccentColor.contrastingForeground(
            on: WorkoutFormHardware.accent,
            colorScheme: colorScheme
        )
    }

    private var edgeGradient: LinearGradient {
        LinearGradient(
            colors: kind == .accent || isSelected
                ? [
                    AppAccentColor.highlight(
                        for: WorkoutFormHardware.accent,
                        colorScheme: colorScheme,
                        amount: 0.34
                    ),
                    WorkoutFormHardware.accent,
                    Color.black.opacity(0.48),
                ]
                : [
                    WorkoutFormHardware.aluminum.opacity(colorScheme == .dark ? 0.34 : 0.52),
                    WorkoutFormHardware.hairline(for: colorScheme),
                    Color.black.opacity(colorScheme == .dark ? 0.64 : 0.2),
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var innerHighlightOpacity: Double {
        if kind == .accent || isSelected { return 0.16 }
        return colorScheme == .dark ? 0.055 : 0.5
    }

}

extension View {
    func workoutFormPanel(
        cornerRadius: CGFloat = FormLayoutMetrics.cardCornerRadius,
        depth: WorkoutFormPanelDepth = .raised,
        active: Bool = false
    ) -> some View {
        modifier(
            WorkoutFormPanelModifier(
                cornerRadius: cornerRadius,
                depth: depth,
                active: active
            )
        )
    }
}

enum RecordType {
    case weight, rep
    func labelForValue(_ value: Int) -> String {
        switch self {
        case .weight:
            return "lb"
        case .rep:
            return value > 1 ? "reps" : "rep"
        }
    }
}


enum NumberEditMode {
    case overwrite
    case append
}


struct OnReturnModifier: ViewModifier {
    let action: () -> Void
    
    func body(content: Content) -> some View {
        content.onSubmit {
            action()
        }
    }
}

struct NumberPad: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ScaledMetric(relativeTo: .body) private var scaledQuickKeyHeight: CGFloat = 44
    @ScaledMetric(relativeTo: .title) private var scaledNumberKeyHeight: CGFloat = 60

    let type: RecordType
    let editorHeight: CGFloat
    var nextAction: (() -> Void)?

    @Binding var value: Int
    
    @Binding private var editMode: NumberEditMode

    init(
        type: RecordType,
        value: Binding<Int>,
        editMode: Binding<NumberEditMode>,
        editorHeight: CGFloat = SetLoggingEditorMetrics.standardHeight
    ) {
        self.type = type
        self.editorHeight = editorHeight
        self._value = value
        self._editMode = editMode
    }
    
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)

    var body: some View {
        VStack(spacing: gridSpacing) {
            if !compactLayout {
                HStack(spacing: gridSpacing) {
                    Text(type == .weight ? "WEIGHT INPUT" : "REP INPUT")
                        .font(.caption2.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(.secondary)
                    Rectangle()
                        .fill(WorkoutFormHardware.aluminum.opacity(colorScheme == .dark ? 0.22 : 0.42))
                        .frame(height: 1)
                }
                .accessibilityHidden(true)
                .padding(.horizontal, 2)
                .padding(.bottom, 2)
            }
            HStack(spacing: gridSpacing) {
                if type == .weight {
                    quickAddWeightButton(5)
                    quickAddWeightButton(10)
                    quickAddWeightButton(15)
                    quickAddWeightButton(20)
                } else {
                    quickSetReps(10)
                    quickSetReps(12)
                    quickSetReps(15)
                }
            }
            HStack(spacing: gridSpacing) {
                numberButton(1)
                numberButton(2)
                numberButton(3)
            }

            HStack(spacing: gridSpacing) {
                numberButton(4)
                numberButton(5)
                numberButton(6)
            }

            HStack(spacing: gridSpacing) {
                numberButton(7)
                numberButton(8)
                numberButton(9)
            }
            HStack(spacing: gridSpacing) {
                backspaceButton
                numberButton(0)
                if type == .weight {
                    nextButton
                } else {
                    completeSetButton
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, compactLayout ? 8 : 10)
        .padding(.top, compactLayout ? 4 : 8)
        .padding(.bottom, compactLayout ? 4 : 8)
        .frame(height: editorHeight, alignment: .top)
    }
    
    @ViewBuilder
    private func quickAddWeightButton(_ weight: Int) -> some View {
        Button {
            lightImpact.impactOccurred()
            
            value += weight
            
        } label: {
            Text("+\(weight) lb")
                .font(
                    .system(
                        quickTextStyle,
                        design: .rounded,
                        weight: .semibold
                    )
                    .monospacedDigit()
                )
                .styledNumberPadText(height: quickKeyHeight, colorScheme: colorScheme)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .key, cornerRadius: keyCornerRadius))
    }
    
    
    @ViewBuilder
    private func quickSetReps(_ reps: Int) -> some View {
        Button {
            lightImpact.impactOccurred()
            value = reps
        } label: {
            Text("\(reps) reps")
                .font(
                    .system(
                        quickTextStyle,
                        design: .rounded,
                        weight: .semibold
                    )
                    .monospacedDigit()
                )
                .styledNumberPadText(height: quickKeyHeight, colorScheme: colorScheme)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .key, cornerRadius: keyCornerRadius))
    }
    
    @ViewBuilder
    private func numberButton(_ number: Int) -> some View {
        Button {
            lightImpact.impactOccurred()
            didTap(number)
        } label: {
            Text("\(number)")
                .font(
                    .system(
                        numberTextStyle,
                        design: .rounded,
                        weight: .semibold
                    )
                    .monospacedDigit()
                )
                .styledNumberPadText(height: numberKeyHeight, colorScheme: colorScheme)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .key, cornerRadius: keyCornerRadius))
    }

    private func didTap(_ number: Int) {
        if editMode == .overwrite {
            value = number
            editMode = .append
        } else {
            if value <= 99 { value = value * 10 + number }
        }
    }

    
    @ViewBuilder
    private var backspaceButton: some View {
        Button {
            lightImpact.impactOccurred()
            backspaceTapped()
        } label: {
            Image(systemName: "delete.backward")
                .font(actionSymbolFont)
                .styledNumberPadText(height: numberKeyHeight, colorScheme: colorScheme)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .key, cornerRadius: keyCornerRadius))
        .accessibilityLabel("Delete digit")
    }


    private func backspaceTapped() {
        value = value / 10
    }

    @ViewBuilder
    private var nextButton: some View {
        Button {
            lightImpact.impactOccurred()
            self.nextAction?()
        } label: {
            Text("Next")
                .font(.system(actionTextStyle, design: .rounded, weight: .bold))
                .styledNumberPadText(height: numberKeyHeight, colorScheme: colorScheme)

        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .key, cornerRadius: keyCornerRadius))
    }
    
    
    @ViewBuilder
    private var completeSetButton: some View {
        Button {
            lightImpact.impactOccurred()
            self.nextAction?()
        } label: {
            Image(systemName: "checkmark")
                .font(actionSymbolFont.weight(.heavy))
                .frame(maxWidth: .infinity)
                .frame(height: numberKeyHeight)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .accent, cornerRadius: keyCornerRadius))
        .disabled(value == 0)
        .accessibilityLabel("Complete set")
    }

    func onNext(perform action: @escaping () -> Void) -> some View {
        var view = self
        view.nextAction = action
        return view
    }

    private var compactLayout: Bool {
        verticalSizeClass == .compact
    }

    private var gridSpacing: CGFloat {
        compactLayout ? 4 : 6
    }

    private var quickTextStyle: Font.TextStyle {
        if dynamicTypeSize.isAccessibilitySize {
            return compactLayout ? .caption2 : .caption
        }
        return compactLayout ? .subheadline : .body
    }

    private var numberTextStyle: Font.TextStyle {
        if dynamicTypeSize.isAccessibilitySize {
            return compactLayout ? .caption : .headline
        }
        return compactLayout ? .title2 : .title
    }

    private var actionTextStyle: Font.TextStyle {
        if dynamicTypeSize.isAccessibilitySize {
            return compactLayout ? .caption2 : .caption
        }
        return .headline
    }

    private var actionSymbolFont: Font {
        if dynamicTypeSize.isAccessibilitySize {
            return (compactLayout ? Font.caption : Font.headline).weight(.semibold)
        }
        return compactLayout ? .title3.weight(.semibold) : .title2.weight(.semibold)
    }

    private var keyCornerRadius: CGFloat {
        FormLayoutMetrics.concentricCornerRadius(
            outerRadius: compactLayout
                ? FormLayoutMetrics.cardCornerRadius
                : FormLayoutMetrics.heroCornerRadius,
            inset: compactLayout ? 8 : 10
        )
    }

    private var quickKeyHeight: CGFloat {
        guard !compactLayout else { return FormLayoutMetrics.minimumHitTarget }
        return min(48, max(FormLayoutMetrics.minimumHitTarget, scaledQuickKeyHeight))
    }

    private var numberKeyHeight: CGFloat {
        guard !compactLayout else { return FormLayoutMetrics.minimumHitTarget }
        return dynamicTypeSize.isAccessibilitySize ? min(56, scaledNumberKeyHeight) : 48
    }

}

private extension View {
    func styledNumberPadText(height: CGFloat, colorScheme: ColorScheme) -> some View {
        return self
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundColor(.primary)
    }
}
