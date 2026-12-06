import SwiftUI

// MARK: - DewTabBarSizing

/// Controls how standard tab items size themselves horizontally inside a ``DewTabView`` bar.
public enum DewTabBarSizing: Equatable, Sendable {
    /// Sizes each tab item to fit its own icon and title with horizontal padding, keeping the
    /// capsule compact rather than stretching across all remaining space.
    case fitted(minItemWidth: CGFloat, horizontalPadding: CGFloat)

    /// Assigns an explicit fixed width to every standard tab item.
    case fixed(itemWidth: CGFloat)

    /// Expands standard tab items evenly to fill all remaining horizontal space in the bar.
    case flexible

    /// Default compact sizing where each tab item has its own content-driven width, matching
    /// native iOS Liquid Glass tab bars.
    public static let fitted = DewTabBarSizing.fitted(minItemWidth: 68, horizontalPadding: 20)
}

// MARK: - Environment & View Modifier

extension EnvironmentValues {
    @Entry var dewTabBarSizing: DewTabBarSizing = .fitted
}

extension View {
    /// Configures how standard tab items are sized horizontally in a ``DewTabView``.
    public func dewTabBarSizing(_ sizing: DewTabBarSizing) -> some View {
        environment(\.dewTabBarSizing, sizing)
    }
}
