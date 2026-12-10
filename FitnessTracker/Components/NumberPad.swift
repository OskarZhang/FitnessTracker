//
//  NumberPad.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 10/16/25.
//

import SwiftUI

enum SetLoggingEditorMetrics {
    static let compactHeight: CGFloat = 248
    static let standardHeight: CGFloat = 280
    static let accessibilityHeight: CGFloat = 320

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
}

enum WorkoutFormPanelDepth {
    case raised
    case recessed
}

/// Native glass over an opaque underlay keeps scrolling rows out of the input
/// surface while retaining the system's edge lighting and material treatment.
struct WorkoutFormEditorBackground: View {
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                shape.fill(surface)
            } else {
                Color.clear
                    .glassEffect(.regular.tint(surface), in: shape)
                    .background { shape.fill(surface) }
            }
        }
        .clipShape(shape.visibleShape)
        .contentShape(.accessibility, Rectangle())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var shape: OpenBottomEditorShape {
        OpenBottomEditorShape(cornerRadius: cornerRadius)
    }

    private var surface: Color {
        FormPalette.molded(for: colorScheme)
    }
}

private struct OpenBottomEditorShape: Shape {
    let cornerRadius: CGFloat

    var visibleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius,
            topTrailingRadius: cornerRadius,
            style: .continuous
        )
    }

    func path(in rect: CGRect) -> Path {
        // Extend only the drawing path; the backing exposes its clipped
        // rectangle separately as its accessibility shape.
        let extendedRect = CGRect(
            x: rect.minX, y: rect.minY,
            width: rect.width, height: rect.height + 8
        )
        return visibleShape.path(in: extendedRect)
    }
}

struct WorkoutFormButtonStyle: ButtonStyle {
    enum Kind {
        case molded
        case key
        case tintedKey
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
                            FormPalette.hairline(for: colorScheme),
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
                ?? (kind == .key || kind == .tintedKey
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
        let keySurface = FormPalette.raised(for: colorScheme)
        if kind == .tintedKey {
            return keySurface.mix(with: WorkoutFormHardware.accent, by: 0.18)
        }
        return kind == .key ? keySurface : FormPalette.molded(for: colorScheme)
    }

    private var foregroundColor: Color {
        if kind == .tintedKey && !isSelected {
            return WorkoutFormHardware.accent.mix(with: .primary, by: colorScheme == .dark ? 0.24 : 0.12)
        }
        guard kind == .accent || isSelected else { return .primary }
        return AppAccentColor.contrastingForeground(
            on: WorkoutFormHardware.accent,
            colorScheme: colorScheme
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
            FormPanelModifier(
                cornerRadius: cornerRadius,
                recessed: depth == .recessed,
                shadowElevation: depth == .raised ? .raised : nil,
                activeBorder: active ? WorkoutFormHardware.accent : nil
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
        .padding(.top, compactLayout ? 8 : 12)
        .padding(.bottom, compactLayout ? 4 : 6)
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
        .buttonStyle(WorkoutFormButtonStyle(kind: .tintedKey, cornerRadius: keyCornerRadius))
        .disabled(value == 0)
        .accessibilityLabel("Complete set")
    }

    func onNext(perform action: @escaping () -> Void) -> some View {
        var view = self
        view.nextAction = action
        return view
    }

    private var compactLayout: Bool {
        editorHeight < SetLoggingEditorMetrics.standardHeight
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
