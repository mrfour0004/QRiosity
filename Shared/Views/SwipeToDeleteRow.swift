import SwiftUI

// MARK: - SwipeToDeleteRow

private enum Design {
    static let revealedButtonWidth = 72.0
    static let minimumButtonWidth = 56.0
    static let buttonSpacing = 16.0
    static let buttonCornerRadius = 24.0
    /// The gap below which the button's glass blends into the content's glass.
    static let glassMergeSpacing = 12.0
    static let iconFadeWidths = 32.0...minimumButtonWidth
    static let fullSwipeRatio = 0.6
    /// The time over which release velocity is projected to decide whether the row settles open.
    static let velocityProjectionDuration = 0.1
}

/// A row with a trailing delete action that behaves like a list swipe action
/// and appears as a full-height glass button, similar to Notification Center.
///
/// Rows sharing the same `revealedID` binding keep at most one delete action revealed at a time.
struct SwipeToDeleteRow<ID: Equatable, Content: View>: View {
    let id: ID
    @Binding var revealedID: ID?
    let onDelete: () -> Void
    @ViewBuilder let content: Content

    @State private var offset = 0.0
    @State private var dragStartOffset = 0.0
    @State private var rowWidth = 0.0
    @State private var fullSwipeFeedbackTrigger = 0

    private var revealedOffset: Double {
        -(Design.revealedButtonWidth + Design.buttonSpacing)
    }

    private var isPastFullSwipeThreshold: Bool {
        -offset > rowWidth * Design.fullSwipeRatio
    }

    /// The button keeps its minimum width while it emerges from behind the content and separates from it,
    /// and then widens with the swipe.
    private var buttonWidth: Double {
        max(Design.minimumButtonWidth, -offset - Design.buttonSpacing)
    }

    private var iconOpacity: Double {
        let visibleWidth = min(-offset, buttonWidth)
        let fadeWidths = Design.iconFadeWidths
        let progress = (visibleWidth - fadeWidths.lowerBound) / (fadeWidths.upperBound - fadeWidths.lowerBound)
        return min(max(progress, 0), 1)
    }

    var body: some View {
        GlassEffectContainer(spacing: Design.glassMergeSpacing) {
            row
        }
    }

    private var row: some View {
        content
            .overlay {
                // While any row is revealed, a tap only closes it, as with list swipe actions.
                if revealedID != nil {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { revealedID = nil }
                }
            }
            .offset(x: offset)
            .background(alignment: .trailing) { deleteButton }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { rowWidth = $0 }
            .gesture(
                HorizontalPanGesture(
                    onBegan: beginSwipe,
                    onChanged: updateSwipe(translation:),
                    onEnded: endSwipe(translation:velocity:)
                )
            )
            .onChange(of: revealedID) { _, revealedID in
                if revealedID != id { withAnimation(.snappy) { offset = 0 } }
            }
            .onDisappear {
                if revealedID == id { revealedID = nil }
            }
            .accessibilityAction(named: Text("Delete"), onDelete)
            .sensoryFeedback(.impact(weight: .medium), trigger: fullSwipeFeedbackTrigger)
    }

    private var deleteButton: some View {
        Button(action: delete) {
            Label("Delete", systemImage: "trash")
                .labelStyle(.iconOnly)
                .font(.title3)
                .opacity(iconOpacity)
                .frame(width: buttonWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassEffect(
            .regular.interactive(),
            in: RoundedRectangle(cornerRadius: Design.buttonCornerRadius, style: .continuous)
        )
        .opacity(offset < 0 ? 1 : 0)
        .accessibilityHidden(true)
    }

    private func beginSwipe() {
        dragStartOffset = offset
        revealedID = id
    }

    private func updateSwipe(translation: Double) {
        let wasPastFullSwipeThreshold = isPastFullSwipeThreshold
        offset = min(max(dragStartOffset + translation, -rowWidth), 0)
        if isPastFullSwipeThreshold && !wasPastFullSwipeThreshold { fullSwipeFeedbackTrigger += 1 }
    }

    private func endSwipe(translation: Double, velocity: Double) {
        updateSwipe(translation: translation)
        let projectedOffset = offset + velocity * Design.velocityProjectionDuration
        if isPastFullSwipeThreshold {
            delete()
        } else if projectedOffset < revealedOffset / 2 {
            withAnimation(.snappy) { offset = revealedOffset }
        } else {
            revealedID = nil
            withAnimation(.snappy) { offset = 0 }
        }
    }

    private func delete() {
        withAnimation(.snappy) {
            offset = -rowWidth
            onDelete()
        }
    }
}

// MARK: - HorizontalPanGesture

/// A pan gesture that begins only for horizontal movement, leaving vertical scrolling to the enclosing scroll view.
private struct HorizontalPanGesture: UIGestureRecognizerRepresentable {
    let onBegan: () -> Void
    let onChanged: (Double) -> Void
    let onEnded: (Double, Double) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let panGesture = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = panGesture.velocity(in: panGesture.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let panGesture = UIPanGestureRecognizer()
        panGesture.delegate = context.coordinator
        return panGesture
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .began:
            onBegan()
            onChanged(translation)
        case .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation, recognizer.velocity(in: recognizer.view).x)
        case .cancelled:
            // Settle back to the state the row had before the swipe.
            onEnded(0, 0)
        default:
            break
        }
    }
}
