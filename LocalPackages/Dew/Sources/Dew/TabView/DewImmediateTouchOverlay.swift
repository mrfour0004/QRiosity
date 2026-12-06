import SwiftUI
import UIKit

/// Transparent overlay that delivers `touchesBegan` / `touchesMoved` / `touchesEnded` directly
/// from UIKit on Frame 0 (`0ms` delay) without waiting for SwiftUI `DragGesture` / `Button`
/// disambiguation timeouts.
struct DewImmediateTouchOverlay: UIViewRepresentable {
    let onTouchBegan: (CGPoint) -> Void
    let onTouchMoved: (CGPoint) -> Void
    let onTouchEnded: (CGPoint) -> Void
    let onTouchCancelled: () -> Void

    func makeUIView(context: Context) -> DewImmediateTouchView {
        let view = DewImmediateTouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.onTouchBegan = onTouchBegan
        view.onTouchMoved = onTouchMoved
        view.onTouchEnded = onTouchEnded
        view.onTouchCancelled = onTouchCancelled
        return view
    }

    func updateUIView(_ uiView: DewImmediateTouchView, context: Context) {
        uiView.onTouchBegan = onTouchBegan
        uiView.onTouchMoved = onTouchMoved
        uiView.onTouchEnded = onTouchEnded
        uiView.onTouchCancelled = onTouchCancelled
    }
}

final class DewImmediateTouchView: UIView, UIGestureRecognizerDelegate {
    var onTouchBegan: ((CGPoint) -> Void)?
    var onTouchMoved: ((CGPoint) -> Void)?
    var onTouchEnded: ((CGPoint) -> Void)?
    var onTouchCancelled: (() -> Void)?

    private let touchRecognizer = DewImmediateTouchGestureRecognizer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        touchRecognizer.delegate = self
        touchRecognizer.cancelsTouchesInView = false
        touchRecognizer.delaysTouchesBegan = false
        touchRecognizer.delaysTouchesEnded = false
        touchRecognizer.onBegan = { [weak self] point in
            self?.onTouchBegan?(point)
        }
        touchRecognizer.onMoved = { [weak self] point in
            self?.onTouchMoved?(point)
        }
        touchRecognizer.onEnded = { [weak self] point in
            self?.onTouchEnded?(point)
        }
        touchRecognizer.onCancelled = { [weak self] in
            self?.onTouchCancelled?()
        }
        addGestureRecognizer(touchRecognizer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

private final class DewImmediateTouchGestureRecognizer: UIGestureRecognizer {
    var onBegan: ((CGPoint) -> Void)?
    var onMoved: ((CGPoint) -> Void)?
    var onEnded: ((CGPoint) -> Void)?
    var onCancelled: (() -> Void)?

    private weak var trackedTouch: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard trackedTouch == nil, let touch = touches.first else { return }
        trackedTouch = touch
        state = .began
        onBegan?(touch.location(in: view))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let trackedTouch, touches.contains(trackedTouch) else { return }
        state = .changed
        onMoved?(trackedTouch.location(in: view))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        guard let trackedTouch, touches.contains(trackedTouch) else { return }
        let location = trackedTouch.location(in: view)
        self.trackedTouch = nil
        state = .ended
        onEnded?(location)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        guard let trackedTouch, touches.contains(trackedTouch) else { return }
        self.trackedTouch = nil
        state = .cancelled
        onCancelled?()
    }

    override func reset() {
        super.reset()
        trackedTouch = nil
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }
}
