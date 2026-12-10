import UIKit

final class SetListScrollTarget {
    private(set) weak var list: UICollectionView?
    private var layoutObserver: LayoutObserver?
    private var contentObservation: NSKeyValueObservation?
    private var insetObservation: NSKeyValueObservation?
    private var focusedItem: IndexPath?
    private var shouldAnimateReveal = false
    private var viewportSize: CGSize = .zero
    private var viewportInsets: UIEdgeInsets = .zero
    private var bottomOcclusion: CGFloat = 0

    func attach(_ list: UICollectionView) {
        guard self.list !== list else { return }
        layoutObserver?.removeFromSuperview()
        self.list = list
        let observer = LayoutObserver(frame: CGRect(origin: .zero, size: list.bounds.size))
        observer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        observer.isUserInteractionEnabled = false
        observer.onResize = { [weak self] in self?.viewportDidChange() }
        list.addSubview(observer)
        layoutObserver = observer
        contentObservation = list.observe(\.contentSize, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue != change.newValue else { return }
            self?.revealAfterLayout()
        }
        insetObservation = list.observe(\.adjustedContentInset, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue != change.newValue else { return }
            self?.revealAfterLayout()
        }
        revealAfterLayout()
    }

    func focus(_ item: IndexPath?, animated: Bool) {
        focusedItem = item
        shouldAnimateReveal = item != nil && animated
        reveal(animated: shouldAnimateReveal)
    }

    func updateBottomOcclusion(_ height: CGFloat) {
        guard bottomOcclusion != height else { return }
        bottomOcclusion = height
        revealAfterLayout()
    }

    func prepareForEditorDismissal(bottomInset: CGFloat, timing: EditorDismissTiming) {
        focusedItem = nil
        shouldAnimateReveal = false
        guard let list else { return }
        list.layoutIfNeeded()

        let currentOffset = list.contentOffset
        // Stop an earlier focus scroll before coordinating the return with the
        // keyboard. Valid positions on longer lists remain where they are.
        list.setContentOffset(currentOffset, animated: false)
        let insets = list.adjustedContentInset
        let removedBottomSpace = max(0, bottomOcclusion - bottomInset)
        let maximumOffset = max(
            -insets.top,
            list.contentSize.height - list.bounds.height + insets.bottom - removedBottomSpace
        )
        guard currentOffset.y > maximumOffset else { return }
        let targetOffset = CGPoint(x: currentOffset.x, y: maximumOffset)
        let curve = UICubicTimingParameters(controlPoint1: timing.first, controlPoint2: timing.second)
        let animator = UIViewPropertyAnimator(duration: timing.duration, timingParameters: curve)
        animator.addAnimations { list.contentOffset = targetOffset }
        animator.startAnimation()
    }

    private func revealAfterLayout() {
        // SwiftUI reports its target size before the underlying collection view
        // finishes resizing. Preserve the focus request's animation when its
        // final insets arrive so this correction cannot jump ahead of the pane.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reveal(animated: self.shouldAnimateReveal)
        }
    }

    private func viewportDidChange() {
        guard let list,
              viewportSize != list.bounds.size || viewportInsets != list.adjustedContentInset else { return }
        viewportSize = list.bounds.size
        viewportInsets = list.adjustedContentInset
        revealAfterLayout()
    }

    private func reveal(animated: Bool) {
        guard let list, let focusedItem else { return }
        list.layoutIfNeeded()
        guard focusedItem.section < list.numberOfSections,
              focusedItem.item < list.numberOfItems(inSection: focusedItem.section) else { return }
        guard let attributes = list.layoutAttributesForItem(at: focusedItem) else { return }
        let insets = list.adjustedContentInset
        let visibleHeight = max(1, list.bounds.height - insets.top - max(insets.bottom, bottomOcclusion))
        let desiredOffset = attributes.frame.midY - insets.top - visibleHeight / 2
        let maximumOffset = max(-insets.top, list.contentSize.height - list.bounds.height + insets.bottom)
        let offset = min(maximumOffset, max(-insets.top, desiredOffset))
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: offset), animated: animated)
    }

    private final class LayoutObserver: UIView {
        var onResize: (() -> Void)?
        private var previousSize: CGSize = .zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != previousSize else { return }
            previousSize = bounds.size
            onResize?()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            onResize?()
        }
    }
}
