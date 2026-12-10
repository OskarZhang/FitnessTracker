//
//  WorkoutRowView.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 10/16/25.
//

import SwiftUI
import UIKit

struct WorkoutRowView: View {
    enum ExerciseType {
        case strength(maxWeight: Double, maxRep: Int, setCount: Int)
        case cardio(durationMinutes: Int)
    }

    let name: String
    let type: ExerciseType

    @ScaledMetric(relativeTo: .body) private var iconContainerSize: CGFloat = 44
    @Environment(\.homeWorkoutRowIsPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                Group {
                    switch type {
                    case .strength:
                        ExerciseIcon(name: name)
                            .padding(5)
                            .task(id: name) {
                                // Skip historical rows that only flash past while scrolling.
                                try? await Task.sleep(for: .milliseconds(350))
                                await ExerciseIconResolver.shared.resolve(name)
                            }
                    case .cardio:
                        Image(systemName: "figure.run")
                            .font(.title2.weight(.medium))
                    }
                }
                .foregroundStyle(isPressed ? HomeFormHardware.accent : Color.primary.opacity(0.88))
                .frame(width: min(iconContainerSize, 56), height: min(iconContainerSize, 56))
                .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(metricSummary)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(
                    isPressed
                        ? HomeFormHardware.accent
                        : Color.secondary.opacity(0.72)
                )
                .offset(x: isPressed && !reduceMotion ? 3 : 0)
                .accessibilityHidden(true)
        }
        .padding(12)
        .contentShape(Rectangle())
        .homeHardwarePanel(
            cornerRadius: FormLayoutMetrics.cardCornerRadius,
            shadowElevation: nil,
            isPressed: isPressed
        )
    }

    private var metricSummary: String {
        switch type {
        case .strength(let maxWeight, let maxRep, let setCount):
            guard setCount > 0 else { return "No sets recorded" }
            let load = maxWeight == 0 ? "Bodyweight" : "\(maxWeight.workoutWeightText) lb"
            return "\(setCount) \(setCount == 1 ? "set" : "sets") · \(maxWeight == 0 ? "" : "Top ")\(load) × \(maxRep)"
        case .cardio(let durationMinutes):
            return "\(durationMinutes) min · Cardio"
        }
    }
}

/// Observes touch-down without participating in the list's navigation,
/// scrolling, or swipe-action gesture decisions.
struct HomeWorkoutRowPressObserver: UIViewRepresentable {
    let onChange: (Bool) -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeUIView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        view.isUserInteractionEnabled = false
        view.onWindowChange = { [weak coordinator = context.coordinator] view in
            coordinator?.attach(to: view)
        }
        return view
    }

    func updateUIView(_ view: AttachmentView, context: Context) {
        context.coordinator.onChange = onChange
        context.coordinator.recognizer.isEnabled = isEnabled && !voiceOverEnabled
        context.coordinator.attach(to: view)
    }

    static func dismantleUIView(_ view: AttachmentView, coordinator: Coordinator) {
        view.onWindowChange = nil
        coordinator.onChange = { _ in }
        coordinator.detach()
    }

    final class AttachmentView: UIView {
        var onWindowChange: ((AttachmentView) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onChange: (Bool) -> Void
        private weak var host: UIView?
        private weak var window: UIWindow?
        private var origin = CGPoint.zero
        private var isPressed = false
        private var cancelled = false

        lazy var recognizer: UILongPressGestureRecognizer = {
            let gesture = PassivePressRecognizer(target: self, action: #selector(changed(_:)))
            gesture.minimumPressDuration = 0
            gesture.cancelsTouchesInView = false
            gesture.delaysTouchesBegan = false
            gesture.delaysTouchesEnded = false
            gesture.delegate = self
            return gesture
        }()

        init(onChange: @escaping (Bool) -> Void) { self.onChange = onChange }

        func attach(to view: UIView) {
            host = view
            guard window !== view.window else { return }
            detach()
            window = view.window
            window?.addGestureRecognizer(recognizer)
        }

        func detach() {
            window?.removeGestureRecognizer(recognizer)
            window = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let host, host.window != nil else { return false }
            return host.bounds.contains(touch.location(in: host))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        @objc private func changed(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began:
                origin = gesture.location(in: window)
                cancelled = false
                setPressed(true)
            case .changed:
                let point = gesture.location(in: window)
                if hypot(point.x - origin.x, point.y - origin.y) > 10 { cancelled = true }
                if cancelled { setPressed(false) }
            case .ended, .cancelled, .failed:
                setPressed(false)
            default:
                break
            }
        }

        private func setPressed(_ value: Bool) {
            guard isPressed != value else { return }
            isPressed = value
            onChange(value)
        }
    }

    private final class PassivePressRecognizer: UILongPressGestureRecognizer {
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }
}

// Convenience initializer that accepts Exercise
extension WorkoutRowView {
    init(exercise: Exercise) {
        self.name = exercise.name
        
        switch exercise.type {
        case .strength:
            let topSet = exercise.orderedStrengthSets.max {
                if $0.weightInLbs == $1.weightInLbs { return $0.reps < $1.reps }
                return $0.weightInLbs < $1.weightInLbs
            }
            self.type = .strength(
                maxWeight: topSet?.weightInLbs ?? 0,
                maxRep: topSet?.reps ?? 0,
                setCount: exercise.orderedStrengthSets.count
            )
        case .cardio:
            self.type = .cardio(
                durationMinutes: (exercise.durationInSeconds ?? 0) / 60
            )
        }
    }
}

#Preview {
    WorkoutRowView(
        name: "Bench Press",
        type: .strength(maxWeight: 185, maxRep: 8, setCount: 3)
    )
}
