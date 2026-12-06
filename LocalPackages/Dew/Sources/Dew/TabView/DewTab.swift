import SwiftUI

// MARK: - DewTabRole

/// Semantic roles that control how a tab is positioned and styled in a ``DewTabView``.
public enum DewTabRole: Hashable, Sendable {
    /// A standard tab grouped inside the main leading Liquid Glass capsule.
    case standard

    /// A detached circular Liquid Glass tab pinned to the trailing side of the bar.
    ///
    /// Prominent tabs can optionally declare a ``DewTabAccessory`` that buds above the tab
    /// button when the prominent tab becomes active.
    case prominent
}

// MARK: - DewTabAccessory

/// A contextual circular Liquid Glass button that buds above a prominent ``DewTab`` when selected.
public struct DewTabAccessory {
    let title: Text
    let systemImage: String
    let action: @MainActor () -> Void

    /// Creates an accessory button localized from a string key.
    @MainActor
    public init(
        _ titleKey: LocalizedStringKey,
        bundle: Bundle? = .main,
        systemImage: String,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = Text(titleKey, bundle: bundle)
        self.systemImage = systemImage
        self.action = action
    }

    /// Creates an accessory button from a localized string resource.
    @MainActor
    public init(
        _ titleResource: LocalizedStringResource,
        systemImage: String,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = Text(titleResource)
        self.systemImage = systemImage
        self.action = action
    }

    /// Creates an accessory button with a verbatim string title.
    @_disfavoredOverload
    @MainActor
    public init<S: StringProtocol>(
        _ title: S,
        systemImage: String,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.action = action
    }
}

// MARK: - DewTab

/// A single tab item presented by a ``DewTabView``.
public struct DewTab<SelectionValue: Hashable> {
    /// The selection tag associated with this tab.
    public let value: SelectionValue

    /// The placement and visual prominence role of this tab.
    public let role: DewTabRole

    let title: Text
    let systemImage: String
    let accessory: DewTabAccessory?
    let content: AnyView
    var hasDynamicBackdrop = false

    /// Creates a tab localized from a string key.
    @MainActor
    public init<Content: View>(
        _ titleKey: LocalizedStringKey,
        bundle: Bundle? = .main,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .standard,
        @ViewBuilder content: () -> Content
    ) {
        self.title = Text(titleKey, bundle: bundle)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = nil
        self.content = AnyView(content())
    }

    /// Creates a tab from a localized string resource.
    @MainActor
    public init<Content: View>(
        _ titleResource: LocalizedStringResource,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .standard,
        @ViewBuilder content: () -> Content
    ) {
        self.title = Text(titleResource)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = nil
        self.content = AnyView(content())
    }

    /// Creates a tab with a verbatim string title.
    @_disfavoredOverload
    @MainActor
    public init<S: StringProtocol, Content: View>(
        _ title: S,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .standard,
        @ViewBuilder content: () -> Content
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = nil
        self.content = AnyView(content())
    }

    /// Creates a prominent tab localized from a string key with a budding accessory action.
    @MainActor
    public init<Content: View>(
        _ titleKey: LocalizedStringKey,
        bundle: Bundle? = .main,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .prominent,
        @ViewBuilder content: () -> Content,
        accessory: () -> DewTabAccessory
    ) {
        self.title = Text(titleKey, bundle: bundle)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = role == .prominent ? accessory() : nil
        self.content = AnyView(content())
    }

    /// Creates a prominent tab from a localized string resource with a budding accessory action.
    @MainActor
    public init<Content: View>(
        _ titleResource: LocalizedStringResource,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .prominent,
        @ViewBuilder content: () -> Content,
        accessory: () -> DewTabAccessory
    ) {
        self.title = Text(titleResource)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = role == .prominent ? accessory() : nil
        self.content = AnyView(content())
    }

    /// Creates a prominent tab with a verbatim title and a budding accessory action.
    @_disfavoredOverload
    @MainActor
    public init<S: StringProtocol, Content: View>(
        _ title: S,
        systemImage: String,
        value: SelectionValue,
        role: DewTabRole = .prominent,
        @ViewBuilder content: () -> Content,
        accessory: () -> DewTabAccessory
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.value = value
        self.role = role
        self.accessory = role == .prominent ? accessory() : nil
        self.content = AnyView(content())
    }
}

// MARK: - DewTab Ordering

extension DewTab {
    /// Marks a tab's backdrop as continuously animating (for example, a live camera feed) so the
    /// liquid droplet skips static backdrop snapshotting and relies on live system glass instead.
    public func dynamicBackdrop(_ isDynamic: Bool = true) -> DewTab<SelectionValue> {
        var copy = self
        copy.hasDynamicBackdrop = isDynamic
        return copy
    }

    /// Orders standard tabs in declaration order followed by prominent tabs on the trailing side.
    static func ordered(_ tabs: [DewTab<SelectionValue>]) -> [DewTab<SelectionValue>] {
        let standard = tabs.filter { $0.role == .standard }
        let prominent = tabs.filter { $0.role == .prominent }
        return standard + prominent
    }
}

// MARK: - DewTabBuilder

/// A result builder that constructs tab collections for ``DewTabView``.
@resultBuilder
public enum DewTabBuilder<SelectionValue: Hashable> {
    public static func buildExpression(_ expression: DewTab<SelectionValue>) -> [DewTab<SelectionValue>] {
        [expression]
    }

    public static func buildBlock(_ components: [DewTab<SelectionValue>]...) -> [DewTab<SelectionValue>] {
        components.flatMap { $0 }
    }

    public static func buildOptional(_ component: [DewTab<SelectionValue>]?) -> [DewTab<SelectionValue>] {
        component ?? []
    }

    public static func buildEither(first component: [DewTab<SelectionValue>]) -> [DewTab<SelectionValue>] {
        component
    }

    public static func buildEither(second component: [DewTab<SelectionValue>]) -> [DewTab<SelectionValue>] {
        component
    }

    public static func buildArray(_ components: [[DewTab<SelectionValue>]]) -> [DewTab<SelectionValue>] {
        components.flatMap { $0 }
    }
}
