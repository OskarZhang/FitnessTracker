import SwiftUI
import UIKit

struct EditorDismissDragValue {
    let translation: CGFloat
    let velocity: CGFloat

    func shouldDismiss(travel: CGFloat) -> Bool {
        // A deliberate reversal wins even if most of the pane is offscreen.
        guard translation > 0, velocity > -100 else { return false }
        return translation + velocity * 0.14 >= travel * 0.3
    }
}

/// Use the same release curve for the SwiftUI pane and the UIKit list beneath it.
struct EditorDismissTiming {
    let duration: TimeInterval
    let first: CGPoint
    let second = CGPoint(x: 0.25, y: 1)

    init(distance: CGFloat, travel: CGFloat, velocity: CGFloat) {
        let speed = max(0, velocity)
        let remaining = max(1, distance)
        duration = max(0.12, 0.16 + 0.12 * remaining / max(1, travel) - min(0.1, speed / 12_000))
        // Match the initial slope to finger speed, then settle without overshoot.
        let slope = speed * duration / remaining
        let x = min(0.2, 0.9 / max(1, slope))
        first = CGPoint(x: x, y: x * slope)
    }

    var animation: Animation {
        .timingCurve(first.x, first.y, second.x, second.y, duration: duration)
    }
}

struct EditorDismissPanObserver: UIViewRepresentable {
    let isBlocked: () -> Bool
    let scrollView: () -> UIScrollView?
    let listView: () -> UIScrollView?
    let onChanged: (EditorDismissDragValue) -> Void
    let onEnded: (EditorDismissDragValue, Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> ObservationView {
        let view = ObservationView()
        view.isUserInteractionEnabled = false
        context.coordinator.observedView = view
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: ObservationView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: ObservationView, coordinator: Coordinator) {
        uiView.onWindowChange = nil
        coordinator.attach(to: nil)
    }

    final class ObservationView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: EditorDismissPanObserver
        weak var observedView: UIView?
        private weak var attachedWindow: UIWindow?
        private weak var gestureScrollView: UIScrollView?
        private var scrollWasEnabled: Bool?
        private var start = CGPoint.zero
        private var originY: CGFloat = 0
        private var beganInList = false
        private var beganAtTop = false
        private var tracking = false
        private var blocked = false

        private lazy var panRecognizer: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            recognizer.maximumNumberOfTouches = 1
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }()

        init(_ parent: EditorDismissPanObserver) {
            self.parent = parent
        }

        func attach(to window: UIWindow?) {
            guard attachedWindow !== window else { return }
            reset()
            attachedWindow?.removeGestureRecognizer(panRecognizer)
            attachedWindow = window
            window?.addGestureRecognizer(panRecognizer)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !tracking, let window = attachedWindow, let observedView, !parent.isBlocked() else { return false }
            let point = touch.location(in: window)
            let frame = observedView.convert(observedView.bounds, to: window)
            let offset = presentationOffset(in: observedView)
            let visibleFrame = frame.offsetBy(dx: 0, dy: offset)
            let inPane = visibleFrame.contains(point)
            if !inPane {
                guard point.y < visibleFrame.minY, point.x >= frame.minX, point.x <= frame.maxX,
                      let list = parent.listView(), touch.view?.isDescendant(of: list) == true
                else { return false }
            }

            // UIKit's pan translation omits the initial recognition distance.
            // Use the original touch in window coordinates for one-to-one motion.
            start = point
            beganInList = !inPane
            gestureScrollView = inPane ? parent.scrollView() : parent.listView()
            let distanceToTop = gestureScrollView.map { $0.contentOffset.y + $0.adjustedContentInset.top } ?? 0
            beganAtTop = distanceToTop <= 1
            originY = inPane ? point.y - offset : frame.minY
            if inPane { originY += max(0, distanceToTop) }
            return true
        }

        // A second drag can catch the moving pane before a cancelled pull
        // has finished returning. Its model offset is already zero by then.
        private func presentationOffset(in observedView: UIView) -> CGFloat {
            guard let pane = parent.scrollView()?.layer.presentation(),
                  let reference = observedView.layer.presentation() else { return 0 }
            return max(0, pane.convert(pane.bounds.origin, to: reference).y - reference.bounds.minY)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let window = attachedWindow, !parent.isBlocked() else { return false }
            let point = gestureRecognizer.location(in: window)
            let dy = point.y - start.y
            return abs(dy) > abs(point.x - start.x) && (!beganAtTop || dy > 0)
        }

        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let window = attachedWindow, let observedView else { return }
            let point = recognizer.location(in: window)
            let ended = recognizer.state == .ended
            let cancelled = recognizer.state == .cancelled || recognizer.state == .failed
            defer { if ended || cancelled { reset() } }

            guard !blocked else { return }
            if parent.isBlocked() || cancelled {
                blocked = true
                if tracking {
                    parent.onEnded(EditorDismissDragValue(translation: 0, velocity: 0), true)
                    restoreScrolling()
                }
                return
            }

            // A scroll that began partway down can reach the top before or
            // after contacting the editor. Stop it from pulling the sheet.
            if beganInList, !beganAtTop, let scroll = gestureScrollView,
               scroll.isDragging, scroll.contentOffset.y + scroll.adjustedContentInset.top <= 1,
               recognizer.velocity(in: window).y > 0 {
                pinToTop(scroll)
            }

            if !tracking {
                if beganInList {
                    // Let the list scroll freely. Only pick up the pane when
                    // the finger actually reaches its visible top edge.
                    let frame = observedView.convert(observedView.bounds, to: window)
                    guard point.x >= frame.minX, point.x <= frame.maxX,
                          point.y >= frame.minY + presentationOffset(in: observedView) else { return }
                    originY = frame.minY
                } else if let scroll = gestureScrollView {
                    let remaining = scroll.contentOffset.y + scroll.adjustedContentInset.top
                    if remaining > 1 {
                        originY = point.y + remaining
                        return
                    }
                }
                guard point.y > originY else { return }
                tracking = true
                if !beganInList, let scroll = gestureScrollView {
                    pinToTop(scroll)
                }
            }

            let value = EditorDismissDragValue(
                translation: max(0, point.y - originY),
                velocity: recognizer.velocity(in: window).y
            )
            parent.onChanged(value)
            if ended { parent.onEnded(value, false) }
        }

        private func pinToTop(_ scroll: UIScrollView) {
            guard scrollWasEnabled == nil else { return }
            scrollWasEnabled = scroll.isScrollEnabled
            scroll.isScrollEnabled = false
            let top = CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top)
            scroll.setContentOffset(top, animated: false)
        }

        private func reset() {
            restoreScrolling()
            tracking = false
            blocked = false
        }

        private func restoreScrolling() {
            if let scrollWasEnabled {
                gestureScrollView?.isScrollEnabled = scrollWasEnabled
            }
            scrollWasEnabled = nil
            gestureScrollView = nil
        }

        private func takesPriority(over other: UIGestureRecognizer) -> Bool {
            // At the top, a downward scroll would move the enclosing sheet.
            // Let the scroll view win upward drags and all ordinary scrolling.
            if beganAtTop, other === gestureScrollView?.panGestureRecognizer { return true }
            // Also keep ancestor presentation pans from pulling the sheet.
            guard other is UIPanGestureRecognizer, let host = other.view,
                  let observedView, let list = parent.listView() else { return false }
            return observedView.isDescendant(of: host) && list.isDescendant(of: host)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            takesPriority(over: other)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            !takesPriority(over: otherGestureRecognizer)
        }
    }
}
