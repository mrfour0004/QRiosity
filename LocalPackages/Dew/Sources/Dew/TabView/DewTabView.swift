import SwiftUI

enum DewTabViewCoordinateSpace {
    static let name = "dewTabViewContainerSpace"
}

/// A Liquid Glass tab container that preserves child tab state across customizable transitions and
/// supports budding accessory buttons on prominent tabs.
public struct DewTabView<SelectionValue: Hashable>: View {
    @Binding private var selection: SelectionValue
    private let tabs: [DewTab<SelectionValue>]

    @Environment(\.dewTabTransition) private var configuredTransition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var backdropController = DewBackdropController()
    @State private var isTransitioning = false
    @State private var transitionEndTask: Task<Void, Never>?
    @State private var completedSelectionCount = 0

    /// Creates a Liquid Glass tab view bound to `selection`.
    @MainActor
    public init(
        selection: Binding<SelectionValue>,
        @DewTabBuilder<SelectionValue> content: () -> [DewTab<SelectionValue>]
    ) {
        self._selection = selection
        self.tabs = content()
    }

    private var standardTabs: [DewTab<SelectionValue>] {
        tabs.filter { $0.role == .standard }
    }

    private var prominentTabs: [DewTab<SelectionValue>] {
        tabs.filter { $0.role == .prominent }
    }

    private var orderedTabs: [DewTab<SelectionValue>] {
        DewTab.ordered(tabs)
    }

    private var activeIndex: Int {
        orderedTabs.firstIndex { $0.value == selection } ?? 0
    }

    private var activeTabHasDynamicBackdrop: Bool {
        orderedTabs.first { $0.value == selection }?.hasDynamicBackdrop ?? false
    }

    private var isStaticBackdropAvailable: Bool {
        !isTransitioning && !activeTabHasDynamicBackdrop
    }

    private var effectiveTransition: DewTabTransition {
        reduceMotion ? .crossfade : configuredTransition
    }

    public var body: some View {
        let currentOrderedTabs = orderedTabs
        let currentActiveIndex = activeIndex
        let transition = effectiveTransition

        ZStack {
            ForEach(Array(currentOrderedTabs.enumerated()), id: \.element.value) { index, tab in
                let phase = DewTabTransitionPhase.phase(for: index, activeIndex: currentActiveIndex)
                let isSelected = phase.isActive

                transition.applyEffect(
                    AnyView(
                        tab.content
                            .environment(\.isDewTabSelected, isSelected)
                    ),
                    phase
                )
                .zIndex(isSelected ? 1 : 0)
                .allowsHitTesting(isSelected)
                .accessibilityHidden(!isSelected)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentMargins(.bottom, DewTabBarMetrics.reservedHeight, for: .scrollContent)
        .animation(transition.animation, value: selection)
        .onChange(of: selection) { oldValue, newValue in
            guard oldValue != newValue else { return }
            markTransitionActive()
        }
        .onDisappear {
            transitionEndTask?.cancel()
            transitionEndTask = nil
            isTransitioning = false
        }
        .overlay {
            DewBackdropProbe(controller: backdropController)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            DewTabBar(
                standardTabs: standardTabs,
                prominentTabs: prominentTabs,
                selection: $selection,
                backdropController: backdropController,
                isStaticBackdropAvailable: isStaticBackdropAvailable,
                onSelect: selectTab
            )
        }
        .coordinateSpace(.named(DewTabViewCoordinateSpace.name))
        .sensoryFeedback(.selection, trigger: completedSelectionCount)
    }

    private func selectTab(_ value: SelectionValue) {
        guard selection != value else { return }
        if let animation = effectiveTransition.animation {
            withAnimation(animation) {
                selection = value
            }
        } else {
            selection = value
        }
    }

    private func markTransitionActive() {
        transitionEndTask?.cancel()
        let transition = effectiveTransition
        guard transition.animation != nil, transition.duration > 0 else {
            isTransitioning = false
            completedSelectionCount += 1
            return
        }
        isTransitioning = true
        let waitMilliseconds = Int((transition.duration * 1000).rounded()) + 20
        transitionEndTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(waitMilliseconds))
            guard !Task.isCancelled else { return }
            isTransitioning = false
            completedSelectionCount += 1
        }
    }
}
