import SwiftUI

/// Detached trailing circular Liquid Glass tab that optionally buds a contextual accessory button
/// above itself using `GlassEffectContainer` matched-geometry transitions when selected.
struct ProminentTabCluster<SelectionValue: Hashable>: View {
    let tab: DewTab<SelectionValue>
    let isSelected: Bool
    let index: Int
    let namespace: Namespace.ID
    let onSelect: (SelectionValue) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAccessoryExpanded: Bool

    init(
        tab: DewTab<SelectionValue>,
        isSelected: Bool,
        index: Int,
        namespace: Namespace.ID,
        onSelect: @escaping (SelectionValue) -> Void
    ) {
        self.tab = tab
        self.isSelected = isSelected
        self.index = index
        self.namespace = namespace
        self.onSelect = onSelect
        self._isAccessoryExpanded = State(initialValue: isSelected)
    }

    private var budAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(duration: 0.46, bounce: 0.38)
    }

    var body: some View {
        GlassEffectContainer(spacing: DewTabBarMetrics.glassMergeSpacing) {
            VStack(spacing: DewTabBarMetrics.accessorySpacing) {
                if isAccessoryExpanded, let accessory = tab.accessory {
                    accessoryButton(accessory)
                }

                prominentButton
            }
        }
        .onChange(of: isSelected) { _, newValue in
            withAnimation(budAnimation) {
                isAccessoryExpanded = newValue
            }
        }
    }

    private func accessoryButton(_ accessory: DewTabAccessory) -> some View {
        Button {
            accessory.action()
        } label: {
            Label {
                accessory.title
            } icon: {
                Image(systemName: accessory.systemImage)
                    .font(.system(size: 20, weight: .semibold))
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.primary)
            .frame(width: DewTabBarMetrics.accessorySize, height: DewTabBarMetrics.accessorySize)
            .contentShape(.circle)
        }
        .buttonStyle(DewTabItemButtonStyle())
        .glassEffect(.regular.interactive(), in: .circle)
        .glassEffectID("accessory-\(index)", in: namespace)
        .glassEffectTransition(.matchedGeometry)
    }

    private var prominentButton: some View {
        Button {
            onSelect(tab.value)
        } label: {
            Label {
                tab.title
            } icon: {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 20, weight: .semibold))
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(width: DewTabBarMetrics.barHeight, height: DewTabBarMetrics.barHeight)
            .contentShape(.circle)
        }
        .buttonStyle(DewTabItemButtonStyle())
        .glassEffect(.regular.interactive(), in: .circle)
        .glassEffectID("prominent-\(index)", in: namespace)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Plain button style with no default opacity dimming so Liquid Glass handles press feedback.
struct DewTabItemButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
