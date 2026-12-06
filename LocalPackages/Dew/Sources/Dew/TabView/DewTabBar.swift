import SwiftUI

enum DewTabBarMetrics {
    static let barHeight: CGFloat = 60
    static let capsuleInset: CGFloat = 4
    static let itemSpacing: CGFloat = 2
    static let interGroupSpacing: CGFloat = 12
    static let horizontalMargin: CGFloat = 20
    static let bottomPadding: CGFloat = 4
    static let accessorySize: CGFloat = 48
    static let accessorySpacing: CGFloat = 14
    static let glassMergeSpacing: CGFloat = 14
    static let lensWidthExpansion: CGFloat = 18
    static let lensHeightExpansion: CGFloat = 14
    static let rubberBandLimit: CGFloat = 8
    static let barRefractionPull: CGFloat = 0.067
    static let reservedHeight: CGFloat = barHeight + bottomPadding + 8
    static let standardCapsuleCoordinateSpace = "dewStandardCapsule"
}

// MARK: - DewTabBar

/// The floating Liquid Glass bottom bar rendered by ``DewTabView``.
struct DewTabBar<SelectionValue: Hashable>: View {
    let standardTabs: [DewTab<SelectionValue>]
    let prominentTabs: [DewTab<SelectionValue>]
    @Binding var selection: SelectionValue
    let backdropController: DewBackdropController
    let isStaticBackdropAvailable: Bool
    let onSelect: (SelectionValue) -> Void

    @Environment(\.dewTabBarSizing) private var sizing
    @Namespace private var prominentGlassNamespace

    var body: some View {
        HStack(alignment: .bottom, spacing: DewTabBarMetrics.interGroupSpacing) {
            if !standardTabs.isEmpty {
                StandardTabCapsule(
                    tabs: standardTabs,
                    sizing: sizing,
                    selection: $selection,
                    backdropController: backdropController,
                    isStaticBackdropAvailable: isStaticBackdropAvailable,
                    onSelect: onSelect
                )
            }

            if sizing != .flexible && !standardTabs.isEmpty && !prominentTabs.isEmpty {
                Spacer(minLength: DewTabBarMetrics.interGroupSpacing)
            }

            ForEach(Array(prominentTabs.enumerated()), id: \.element.value) { index, tab in
                ProminentTabCluster(
                    tab: tab,
                    isSelected: selection == tab.value,
                    index: index,
                    namespace: prominentGlassNamespace,
                    onSelect: onSelect
                )
            }
        }
        .padding(.horizontal, DewTabBarMetrics.horizontalMargin)
        .padding(.bottom, DewTabBarMetrics.bottomPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dewTabBar")
    }
}

// MARK: - StandardTabCapsule

private struct StandardTabCapsule<SelectionValue: Hashable>: View {
    let tabs: [DewTab<SelectionValue>]
    let sizing: DewTabBarSizing
    @Binding var selection: SelectionValue
    let backdropController: DewBackdropController
    let isStaticBackdropAvailable: Bool
    let onSelect: (SelectionValue) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tabFrames: [SelectionValue: CGRect] = [:]
    @State private var barWidth: CGFloat = 0
    @State private var baseCapsuleFrame: CGRect = .zero
    @State private var lastActiveSlotRect: CGRect?
    @State private var backdropSnapshot: DewBackdropSnapshot?
    @State private var backdropCaptureTask: Task<Void, Never>?
    @State private var isFingerDown = false
    @State private var isTapHoldingBloom = false
    @State private var isPhysicsRunning = false
    @State private var physics = DewLiquidPhysicsState()
    @State private var lastPhysicsStepDate: Date?
    @State private var scrubLocationX: CGFloat?
    @State private var hoveredScrubValue: SelectionValue?
    @State private var touchDownInstant: ContinuousClock.Instant?
    @State private var lastGestureEndInstant: ContinuousClock.Instant?
    @State private var maxTouchTravel: CGFloat = 0
    @State private var touchDownLocation: CGPoint?
    @State private var suppressExternalPulseValue: SelectionValue?
    @State private var tapHoldTask: Task<Void, Never>?

    private var isTargetExpanded: Bool {
        isFingerDown || isTapHoldingBloom
    }

    private var tabValues: [SelectionValue] {
        tabs.map(\.value)
    }

    private var orderedFrames: [(value: SelectionValue, rect: CGRect)] {
        tabs.compactMap { tab in
            guard let rect = tabFrames[tab.value] else { return nil }
            return (tab.value, rect)
        }
    }

    private var restingSlotHeight: CGFloat {
        DewTabBarMetrics.barHeight - DewTabBarMetrics.capsuleInset * 2
    }

    private var indicatorTarget: IndicatorTargetState {
        if isPhysicsRunning, let first = orderedFrames.first?.rect, let last = orderedFrames.last?.rect {
            let center = physics.centerX
            let width = physics.dynamicWidth
            let clampedCenter = min(max(center, first.midX), last.midX)
            let baseSlotWidth = DewScrubLensCalculator.interpolatedWidth(
                at: clampedCenter,
                orderedFrames: orderedFrames
            )
            let nominalWidth = max(44, baseSlotWidth + DewTabBarMetrics.lensWidthExpansion * physics.expansion)
            let volumeHeightScale = reduceMotion
                ? 1.0
                : min(max(sqrt(nominalWidth / width), 0.90), 1.07)

            let expandedHeight = DewTabBarMetrics.barHeight + DewTabBarMetrics.lensHeightExpansion
            let rawHeight = restingSlotHeight + (expandedHeight - restingSlotHeight) * physics.expansion
            let height = max(32, rawHeight * volumeHeightScale)
            let isPresent = tabFrames[selection] != nil || isTargetExpanded || physics.expansion > 0.02

            return IndicatorTargetState(
                centerX: center,
                width: width,
                height: height,
                expansion: physics.expansion,
                isPresent: isPresent
            )
        }

        if let selectedRect = tabFrames[selection] {
            return IndicatorTargetState(
                centerX: selectedRect.midX,
                width: selectedRect.width,
                height: selectedRect.height,
                expansion: 0.0,
                isPresent: true
            )
        }

        let fallback = lastActiveSlotRect
            ?? orderedFrames.first?.rect
            ?? CGRect(x: 4, y: 4, width: 76, height: restingSlotHeight)
        return IndicatorTargetState(
            centerX: fallback.midX,
            width: fallback.width,
            height: restingSlotHeight,
            expansion: 0.0,
            isPresent: false
        )
    }

    private var barScaleX: CGFloat {
        guard isPhysicsRunning, !reduceMotion else { return 1.0 }
        return max(0.95, 1.0 + 0.044 * physics.barExpansion + abs(physics.barOffsetX) * 0.002)
    }

    private var barScaleY: CGFloat {
        guard isPhysicsRunning, !reduceMotion else { return 1.0 }
        return max(0.95, 1.0 + 0.058 * physics.barExpansion - abs(physics.barOffsetX) * 0.0015)
    }

    private var barScaleAnchor: UnitPoint {
        guard isPhysicsRunning, barWidth > 0 else { return .center }
        let touchFraction = min(max(physics.centerX / barWidth, 0.15), 0.85)
        return UnitPoint(x: 0.5 + (0.5 - touchFraction) * 0.45, y: 0.5)
    }

    var body: some View {
        let target = indicatorTarget
        let isDark = colorScheme == .dark
        let activeDropletWidth = target.isPresent ? target.width : 0
        let activeDropletHeight = target.isPresent ? target.height : 0
        let activeBarWarpExpansion = (target.isPresent && !reduceMotion) ? target.expansion : 0
        let dropletCenterInContainer = dropletCenterInContainerSpace(centerX: target.centerX)

        interactiveHitTargetsRow
            .padding(DewTabBarMetrics.capsuleInset)
            .frame(height: DewTabBarMetrics.barHeight)
            .coordinateSpace(.named(DewTabBarMetrics.standardCapsuleCoordinateSpace))
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                barWidth = newWidth
            }
            .glassEffect(
                .regular,
                in: RefractedTabCapsuleShape(
                    centerX: target.centerX,
                    dropletWidth: activeDropletWidth,
                    dropletHeight: activeDropletHeight,
                    expansion: activeBarWarpExpansion
                )
            )
            .overlay {
                DewImmediateTouchOverlay(
                    onTouchBegan: handleTouchBegan,
                    onTouchMoved: handleTouchMoved,
                    onTouchEnded: handleTouchEnded,
                    onTouchCancelled: releaseFromCancelledTouch
                )
            }
            .overlay {
                ZStack(alignment: .leading) {
                    primaryLabelsLayer(
                        centerX: target.centerX,
                        width: activeDropletWidth,
                        height: activeDropletHeight
                    )

                    if target.isPresent, barWidth > 0 {
                        UnifiedSelectionDroplet(
                            barWidth: barWidth,
                            centerX: target.centerX,
                            dropletWidth: target.width,
                            dropletHeight: target.height,
                            expansion: target.expansion,
                            dropletCenterInContainer: dropletCenterInContainer,
                            backdropSnapshot: (isStaticBackdropAvailable && !reduceMotion)
                                ? backdropSnapshot
                                : nil,
                            isDark: isDark,
                            reduceMotion: reduceMotion,
                            tintedRow: visualLabelsRow(
                                style: AnyShapeStyle(.tint),
                                isProminentWeight: true
                            )
                        )
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .scaleEffect(x: barScaleX, y: barScaleY, anchor: barScaleAnchor)
            .offset(x: isPhysicsRunning ? physics.barOffsetX : 0)
            .background {
                Color.clear
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(DewTabViewCoordinateSpace.name))
                    } action: { newFrame in
                        baseCapsuleFrame = newFrame
                    }
            }
            .background {
                TimelineView(.animation(paused: !isPhysicsRunning)) { context in
                    Color.clear
                        .onChange(of: context.date) { _, newDate in
                            advancePhysicsFrame(at: newDate)
                        }
                }
            }
            .onChange(of: isStaticBackdropAvailable) { _, isAvailable in
                if !isAvailable {
                    clearBackdropSnapshot()
                }
            }
            .onChange(of: tabValues) { _, validValues in
                let validSet = Set(validValues)
                tabFrames = tabFrames.filter { validSet.contains($0.key) }
            }
            .onChange(of: selection) { oldValue, newValue in
                handleExternalSelectionChange(from: oldValue, to: newValue)
            }
            .onDisappear {
                cancelInteraction()
            }
    }

    // MARK: - Subviews

    private var interactiveHitTargetsRow: some View {
        HStack(spacing: DewTabBarMetrics.itemSpacing) {
            ForEach(tabs, id: \.value) { tab in
                let isSelected = selection == tab.value
                Button {
                    triggerAccessibilityTapSelection(tab.value)
                } label: {
                    tabLabelContent(for: tab, isProminentWeight: isSelected)
                        .foregroundStyle(.clear)
                        .modifier(TabItemSizingModifier(sizing: sizing))
                        .contentShape(.capsule)
                }
                .buttonStyle(DewTabItemButtonStyle())
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named(DewTabBarMetrics.standardCapsuleCoordinateSpace))
                } action: { newFrame in
                    tabFrames[tab.value] = newFrame
                    if selection == tab.value {
                        lastActiveSlotRect = newFrame
                        if !isPhysicsRunning {
                            physics.initialize(slotRect: newFrame)
                        }
                    }
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func primaryLabelsLayer(
        centerX: CGFloat,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        visualLabelsRow(style: AnyShapeStyle(.primary), isProminentWeight: false)
            .modifier(
                AnimatableOuterCutoutModifier(
                    centerX: centerX,
                    width: width,
                    height: height
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func visualLabelsRow(style: AnyShapeStyle, isProminentWeight: Bool) -> some View {
        HStack(spacing: DewTabBarMetrics.itemSpacing) {
            ForEach(tabs, id: \.value) { tab in
                tabLabelContent(for: tab, isProminentWeight: isProminentWeight)
                    .foregroundStyle(style)
                    .modifier(TabItemSizingModifier(sizing: sizing))
            }
        }
        .padding(DewTabBarMetrics.capsuleInset)
        .frame(height: DewTabBarMetrics.barHeight)
    }

    private func tabLabelContent(for tab: DewTab<SelectionValue>, isProminentWeight: Bool) -> some View {
        Label {
            tab.title
                .font(.system(size: 10, weight: isProminentWeight ? .semibold : .medium))
                .lineLimit(1)
        } icon: {
            Image(systemName: tab.systemImage)
                .font(.system(size: 19, weight: isProminentWeight ? .semibold : .medium))
                .frame(height: 22)
        }
        .labelStyle(StackedTabLabelStyle())
    }

    // MARK: - Interaction & Physics Driver

    private func physicsTargetEdges() -> (left: CGFloat, right: CGFloat) {
        guard let first = orderedFrames.first?.rect, let last = orderedFrames.last?.rect else {
            return (physics.leftEdgeX, physics.rightEdgeX)
        }

        if isTargetExpanded {
            let activeValue = hoveredScrubValue ?? selection
            let fallbackX = tabFrames[activeValue]?.midX ?? lastActiveSlotRect?.midX ?? first.midX
            let rawX = scrubLocationX ?? fallbackX
            let center = DewScrubLensCalculator.rubberBandedCenterX(
                at: rawX,
                firstMidX: first.midX,
                lastMidX: last.midX
            )
            let clampedX = min(max(center, first.midX), last.midX)
            let slotW = DewScrubLensCalculator.interpolatedWidth(
                at: clampedX,
                orderedFrames: orderedFrames
            )
            let expandedHalfW = (slotW + DewTabBarMetrics.lensWidthExpansion) * 0.5
            return (center - expandedHalfW, center + expandedHalfW)
        }

        let settled = tabFrames[selection] ?? lastActiveSlotRect ?? first
        return (settled.minX, settled.maxX)
    }

    private var physicsTargetBarOffsetX: CGFloat {
        guard isFingerDown,
            !reduceMotion,
            let rawX = scrubLocationX,
            let first = orderedFrames.first?.rect,
            let last = orderedFrames.last?.rect
        else {
            return 0
        }
        if rawX < first.midX {
            return -min((first.midX - rawX) * 0.10, 4.5)
        } else if rawX > last.midX {
            return min((rawX - last.midX) * 0.10, 4.5)
        }
        return 0
    }

    private func handleTouchBegan(at location: CGPoint) {
        tapHoldTask?.cancel()
        tapHoldTask = nil
        isTapHoldingBloom = false
        touchDownInstant = ContinuousClock.now
        touchDownLocation = location
        maxTouchTravel = 0

        let nearest = DewScrubLensCalculator.nearestValue(
            at: location.x,
            orderedFrames: orderedFrames
        )
        let initialRect = tabFrames[selection]
            ?? nearest.flatMap { tabFrames[$0] }
            ?? lastActiveSlotRect
            ?? CGRect(x: location.x - 38, y: 4, width: 76, height: restingSlotHeight)

        startPhysicsIfNeeded(initialSlotRect: initialRect)
        physics.injectTouchDownImpulse(reduceMotion: reduceMotion)
        isFingerDown = true
        scheduleDeferredBackdropCapture()

        if let nearest, nearest == selection, let slotRect = tabFrames[nearest] {
            scrubLocationX = slotRect.midX
        } else {
            scrubLocationX = location.x
        }
        hoveredScrubValue = nearest

        let targetEdges = physicsTargetEdges()
        physics.step(
            dt: 1.0 / 60.0,
            targetLeftX: targetEdges.left,
            targetRightX: targetEdges.right,
            targetExpansion: 1.0,
            targetBarOffsetX: physicsTargetBarOffsetX,
            isFingerDown: true,
            reduceMotion: reduceMotion
        )
    }

    private func handleTouchMoved(to location: CGPoint) {
        if !isFingerDown {
            handleTouchBegan(at: location)
            return
        }
        let start = touchDownLocation ?? location
        let travel = hypot(location.x - start.x, location.y - start.y)
        maxTouchTravel = max(maxTouchTravel, travel)

        if travel >= 4, backdropSnapshot == nil {
            captureBackdropIfNeeded()
        }

        let nearest = DewScrubLensCalculator.nearestValue(
            at: location.x,
            orderedFrames: orderedFrames
        )
        if travel < 4, let nearest, nearest == selection, let slotRect = tabFrames[nearest] {
            scrubLocationX = slotRect.midX
        } else {
            scrubLocationX = location.x
        }
        hoveredScrubValue = nearest
    }

    private func handleTouchEnded(at location: CGPoint) {
        lastGestureEndInstant = ContinuousClock.now
        let target = DewScrubLensCalculator.nearestValue(
            at: location.x,
            orderedFrames: orderedFrames
        ) ?? hoveredScrubValue

        if let target {
            if target != selection {
                suppressExternalPulseValue = target
                clearBackdropSnapshot()
            }
            if let targetRect = tabFrames[target] {
                lastActiveSlotRect = targetRect
            }
            onSelect(target)
        }

        let elapsed = touchDownInstant.map { ContinuousClock.now - $0 } ?? .milliseconds(220)
        let isQuickTap = maxTouchTravel < 8 && elapsed < .milliseconds(180)
        isFingerDown = false
        touchDownLocation = nil
        maxTouchTravel = 0
        backdropCaptureTask?.cancel()
        backdropCaptureTask = nil

        if isQuickTap, let target, let targetRect = tabFrames[target] {
            scrubLocationX = targetRect.midX
            hoveredScrubValue = target
            holdBriefTapBloomThenRelease()
        } else {
            physics.injectReleaseImpulse(reduceMotion: reduceMotion)
            isTapHoldingBloom = false
            scrubLocationX = nil
            hoveredScrubValue = nil
        }
    }

    private func dropletCenterInContainerSpace(centerX: CGFloat) -> CGPoint {
        guard baseCapsuleFrame.width > 1 else {
            return .zero
        }
        let anchor = barScaleAnchor
        let anchorX = anchor.x * baseCapsuleFrame.width
        let anchorY = anchor.y * baseCapsuleFrame.height
        let mappedX = baseCapsuleFrame.minX
            + anchorX
            + (centerX - anchorX) * barScaleX
            + (isPhysicsRunning ? physics.barOffsetX : 0)
        let mappedY = baseCapsuleFrame.minY
            + anchorY
            + (baseCapsuleFrame.height * 0.5 - anchorY) * barScaleY
        return CGPoint(x: mappedX, y: mappedY)
    }

    private func startPhysicsIfNeeded(initialSlotRect: CGRect) {
        if !physics.isInitialized || !isPhysicsRunning {
            if !isPhysicsRunning {
                physics.initialize(slotRect: initialSlotRect)
            }
            lastPhysicsStepDate = nil
            isPhysicsRunning = true
        }
    }

    private func scheduleDeferredBackdropCapture() {
        backdropCaptureTask?.cancel()
        guard isStaticBackdropAvailable, !reduceMotion, backdropSnapshot == nil else {
            return
        }
        backdropCaptureTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(55))
            guard !Task.isCancelled, isFingerDown, isStaticBackdropAvailable else {
                return
            }
            captureBackdropIfNeeded()
        }
    }

    private func captureBackdropIfNeeded() {
        backdropCaptureTask?.cancel()
        backdropCaptureTask = nil
        guard isStaticBackdropAvailable, !reduceMotion, backdropSnapshot == nil else {
            return
        }
        backdropSnapshot = backdropController.captureBottomStrip()
    }

    private func clearBackdropSnapshot() {
        backdropCaptureTask?.cancel()
        backdropCaptureTask = nil
        backdropSnapshot = nil
    }

    private func advancePhysicsFrame(at date: Date) {
        guard isPhysicsRunning else { return }
        let dt: TimeInterval
        if let lastDate = lastPhysicsStepDate {
            dt = date.timeIntervalSince(lastDate)
        } else {
            dt = 1.0 / 60.0
        }
        lastPhysicsStepDate = date

        let targetEdges = physicsTargetEdges()
        let targetExpansion: CGFloat = isTargetExpanded ? 1.0 : 0.0
        let targetBarX = physicsTargetBarOffsetX

        physics.step(
            dt: dt,
            targetLeftX: targetEdges.left,
            targetRightX: targetEdges.right,
            targetExpansion: targetExpansion,
            targetBarOffsetX: targetBarX,
            isFingerDown: isTargetExpanded,
            reduceMotion: reduceMotion
        )

        if let selectedRect = tabFrames[selection] {
            lastActiveSlotRect = selectedRect
        }

        if !isTargetExpanded,
            physics.isAtRest(
                targetLeftX: targetEdges.left,
                targetRightX: targetEdges.right,
                targetExpansion: targetExpansion,
                targetBarOffsetX: targetBarX
            )
        {
            physics.leftEdgeX = targetEdges.left
            physics.rightEdgeX = targetEdges.right
            physics.leftVelocityX = 0
            physics.rightVelocityX = 0
            physics.expansion = 0
            physics.expansionVelocity = 0
            physics.barExpansion = 0
            physics.barExpansionVelocity = 0
            physics.barOffsetX = 0
            physics.barOffsetVelocityX = 0
            lastPhysicsStepDate = nil
            isPhysicsRunning = false
            clearBackdropSnapshot()
        }
    }

    private func holdBriefTapBloomThenRelease() {
        tapHoldTask?.cancel()
        isTapHoldingBloom = true
        tapHoldTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, !isFingerDown else { return }
            physics.injectReleaseImpulse(reduceMotion: reduceMotion)
            isTapHoldingBloom = false
            scrubLocationX = nil
            hoveredScrubValue = nil
            tapHoldTask = nil
        }
    }

    private func releaseFromCancelledTouch() {
        tapHoldTask?.cancel()
        tapHoldTask = nil
        backdropCaptureTask?.cancel()
        backdropCaptureTask = nil
        isFingerDown = false
        isTapHoldingBloom = false
        touchDownLocation = nil
        maxTouchTravel = 0
        scrubLocationX = nil
        hoveredScrubValue = nil
        physics.injectReleaseImpulse(reduceMotion: reduceMotion)
    }

    private func triggerAccessibilityTapSelection(_ value: SelectionValue) {
        if isFingerDown {
            return
        }
        if let lastEnd = lastGestureEndInstant,
            ContinuousClock.now - lastEnd < .milliseconds(120)
        {
            return
        }
        let previousValue = selection
        if let targetRect = tabFrames[value] {
            if previousValue != value {
                suppressExternalPulseValue = value
            }
            lastActiveSlotRect = targetRect
            beginProgrammaticPulse(from: previousValue, to: value)
        }
        onSelect(value)
    }

    private func handleExternalSelectionChange(from oldValue: SelectionValue, to newValue: SelectionValue) {
        if suppressExternalPulseValue == newValue {
            suppressExternalPulseValue = nil
            return
        }
        suppressExternalPulseValue = nil
        guard !isFingerDown else { return }
        if let targetRect = tabFrames[newValue] {
            lastActiveSlotRect = targetRect
            beginProgrammaticPulse(from: oldValue, to: newValue)
        } else {
            tapHoldTask?.cancel()
            tapHoldTask = nil
            isTapHoldingBloom = false
            scrubLocationX = nil
            hoveredScrubValue = nil
            lastPhysicsStepDate = nil
            withAnimation(.spring(duration: 0.38, bounce: 0.32)) {
                isPhysicsRunning = false
                physics.expansion = 0
                physics.barExpansion = 0
            }
            clearBackdropSnapshot()
        }
    }

    private func beginProgrammaticPulse(from sourceValue: SelectionValue?, to targetValue: SelectionValue) {
        let initialRect = sourceValue.flatMap { tabFrames[$0] }
            ?? tabFrames[targetValue]
            ?? lastActiveSlotRect
            ?? CGRect(x: 4, y: 4, width: 76, height: restingSlotHeight)
        startPhysicsIfNeeded(initialSlotRect: initialRect)
        physics.injectTouchDownImpulse(reduceMotion: reduceMotion)
        hoveredScrubValue = targetValue
        scrubLocationX = tabFrames[targetValue]?.midX
        holdBriefTapBloomThenRelease()
    }

    private func cancelInteraction() {
        tapHoldTask?.cancel()
        tapHoldTask = nil
        isFingerDown = false
        isTapHoldingBloom = false
        isPhysicsRunning = false
        lastPhysicsStepDate = nil
        touchDownLocation = nil
        maxTouchTravel = 0
        scrubLocationX = nil
        hoveredScrubValue = nil
        suppressExternalPulseValue = nil
        clearBackdropSnapshot()
    }
}

// MARK: - Supporting Types

private struct IndicatorTargetState {
    let centerX: CGFloat
    let width: CGFloat
    let height: CGFloat
    let expansion: CGFloat
    let isPresent: Bool
}

private struct TabItemSizingModifier: ViewModifier {
    let sizing: DewTabBarSizing

    @ViewBuilder
    func body(content: Content) -> some View {
        switch sizing {
        case .fitted(let minItemWidth, let horizontalPadding):
            content
                .padding(.horizontal, horizontalPadding)
                .frame(minWidth: minItemWidth, maxHeight: .infinity)
                .fixedSize(horizontal: true, vertical: false)
        case .fixed(let itemWidth):
            content
                .frame(width: itemWidth)
                .frame(maxHeight: .infinity)
        case .flexible:
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct StackedTabLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 2) {
            configuration.icon
            configuration.title
        }
    }
}
