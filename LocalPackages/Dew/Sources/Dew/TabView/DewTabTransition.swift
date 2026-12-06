import SwiftUI

// MARK: - DewTabTransitionPhase

/// The spatial position of a tab relative to the currently selected tab.
public enum DewTabTransitionPhase: Equatable, Sendable {
    /// The tab is positioned before (to the leading side of) the selected tab.
    case leading

    /// The tab is currently selected and visible.
    case active

    /// The tab is positioned after (to the trailing side of) the selected tab.
    case trailing

    /// Resolves the transition phase for a tab at `index` relative to `activeIndex`.
    public static func phase(for index: Int, activeIndex: Int) -> DewTabTransitionPhase {
        if index == activeIndex {
            return .active
        }
        return index < activeIndex ? .leading : .trailing
    }

    /// A Boolean value indicating whether this phase represents the active tab.
    public var isActive: Bool {
        self == .active
    }
}

// MARK: - DewTabTransition

/// A state-preserving visual transition strategy applied when switching tabs in a ``DewTabView``.
///
/// Unlike `AnyTransition`, `DewTabTransition` animates kept-alive tab views between
/// ``DewTabTransitionPhase`` states without unmounting their view hierarchies, preserving scroll
/// positions and local state across tab switches.
public struct DewTabTransition: Sendable {
    /// The animation used when switching between tabs.
    public let animation: Animation?

    /// Nominal duration of the transition animation in seconds, used to coordinate completion
    /// feedback and static-backdrop availability.
    public let duration: TimeInterval

    let applyEffect: @MainActor @Sendable (AnyView, DewTabTransitionPhase) -> AnyView

    /// Creates a custom state-preserving tab transition.
    public init<Modified: View>(
        animation: Animation? = .spring(duration: 0.26, bounce: 0.0),
        duration: TimeInterval = 0.26,
        @ViewBuilder apply: @escaping @MainActor @Sendable (AnyView, DewTabTransitionPhase) -> Modified
    ) {
        self.animation = animation
        self.duration = animation == nil ? 0 : max(0, duration)
        self.applyEffect = { view, phase in
            AnyView(apply(view, phase))
        }
    }

    /// Subtle directional horizontal slide paired with a smooth opacity crossfade.
    public static let directionalSlide = DewTabTransition(
        animation: .spring(duration: 0.26, bounce: 0.0),
        duration: 0.26
    ) { content, phase in
        let horizontalOffset: CGFloat = switch phase {
        case .leading: -18
        case .active: 0
        case .trailing: 18
        }
        content
            .offset(x: horizontalOffset)
            .opacity(phase.isActive ? 1 : 0)
    }

    /// Direction-neutral crossfade between tabs.
    public static let crossfade = DewTabTransition(
        animation: .easeInOut(duration: 0.24),
        duration: 0.24
    ) { content, phase in
        content
            .opacity(phase.isActive ? 1 : 0)
    }

    /// Subtle scale recession paired with an opacity crossfade.
    public static let scaleFade = DewTabTransition(
        animation: .spring(duration: 0.34, bounce: 0.0),
        duration: 0.34
    ) { content, phase in
        content
            .scaleEffect(phase.isActive ? 1.0 : 0.96)
            .opacity(phase.isActive ? 1 : 0)
    }

    /// Switches tabs immediately with no transition animation.
    public static let identity = DewTabTransition(animation: nil, duration: 0) { content, phase in
        content
            .opacity(phase.isActive ? 1 : 0)
    }
}

// MARK: - Environment & View Modifier

extension EnvironmentValues {
    @Entry var dewTabTransition: DewTabTransition = .directionalSlide
}

extension View {
    /// Configures the page transition applied when switching tabs inside a ``DewTabView``.
    public func dewTabTransition(_ transition: DewTabTransition) -> some View {
        environment(\.dewTabTransition, transition)
    }
}
