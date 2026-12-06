import CoreGraphics
import SwiftUI
import Testing
@testable import Dew

private enum SampleTab: Hashable {
    case scan
    case collected
    case history
}

struct DewTabTests {
    @Test
    @MainActor
    func prominentTabsSortAfterStandardTabs() {
        let tabs = buildTabs {
            DewTab("Scan", systemImage: "qrcode.viewfinder", value: SampleTab.scan, role: .prominent) {
                EmptyView()
            } accessory: {
                DewTabAccessory("Create", systemImage: "plus") {}
            }
            .dynamicBackdrop()
            DewTab("Collected", systemImage: "tray.fill", value: SampleTab.collected) {
                EmptyView()
            }
            DewTab("History", systemImage: "rectangle.stack", value: SampleTab.history) {
                EmptyView()
            }
        }
        let ordered = DewTab.ordered(tabs)

        #expect(ordered.map(\.value) == [.collected, .history, .scan])
        #expect(ordered.last?.accessory != nil)
        #expect(ordered.last?.hasDynamicBackdrop == true)
        #expect(ordered.first?.hasDynamicBackdrop == false)
    }

    @Test
    func transitionPhaseReflectsSpatialOrder() {
        #expect(DewTabTransitionPhase.phase(for: 0, activeIndex: 1) == .leading)
        #expect(DewTabTransitionPhase.phase(for: 1, activeIndex: 1) == .active)
        #expect(DewTabTransitionPhase.phase(for: 2, activeIndex: 1) == .trailing)
        #expect(DewTabTransition.identity.duration == 0)
        #expect(DewTabTransition.directionalSlide.duration > 0)
    }

    @Test
    func scrubLensCalculatorInterpolatesWidthAndRubberBandsAtEdges() {
        let frames: [(value: SampleTab, rect: CGRect)] = [
            (.collected, CGRect(x: 4, y: 4, width: 72, height: 48)),
            (.history, CGRect(x: 78, y: 4, width: 96, height: 48))
        ]

        // Midpoint between midX=40 and midX=126 is x=83 -> interpolated base width = 84.
        let midWidth = DewScrubLensCalculator.interpolatedWidth(at: 83, orderedFrames: frames)
        #expect(midWidth == 84)

        let centerInside = DewScrubLensCalculator.rubberBandedCenterX(
            at: 83,
            firstMidX: 40,
            lastMidX: 126
        )
        #expect(centerInside == 83)

        // Dragging past leading/trailing edges applies damped rubber-banding rather than unclamped travel.
        let leadingOvershoot = DewScrubLensCalculator.rubberBandedCenterX(
            at: -50,
            firstMidX: 40,
            lastMidX: 126
        )
        #expect(leadingOvershoot < 40)
        #expect(leadingOvershoot > 40 - DewTabBarMetrics.rubberBandLimit)

        let trailingOvershoot = DewScrubLensCalculator.rubberBandedCenterX(
            at: 260,
            firstMidX: 40,
            lastMidX: 126
        )
        #expect(trailingOvershoot > 126)
        #expect(trailingOvershoot < 126 + DewTabBarMetrics.rubberBandLimit)

        #expect(DewScrubLensCalculator.nearestValue(at: 20, orderedFrames: frames) == .collected)
        #expect(DewScrubLensCalculator.nearestValue(at: 120, orderedFrames: frames) == .history)
    }

    @Test
    func liquidPhysicsStretchesViscouslyDuringSwipeAndBouncesOnSettle() {
        var state = DewLiquidPhysicsState()
        state.initialize(slotRect: CGRect(x: 4, y: 4, width: 84, height: 52))
        state.injectTouchDownImpulse(reduceMotion: false)

        let nominalExpandedWidth: CGFloat = 84 + DewTabBarMetrics.lensWidthExpansion
        var maxBloomExpansion: CGFloat = 0
        var maxSwipeWidth: CGFloat = 0
        var minCatchupWidth: CGFloat = .greatestFiniteMagnitude

        // 1. Swipe right from x=46 (slot 1) to x=134 (slot 2) and hold finger on slot 2.
        for frame in 0..<55 {
            let center: CGFloat = frame < 12 ? 46 + CGFloat(frame) * (88.0 / 12.0) : 134
            let halfW = nominalExpandedWidth * 0.5
            state.step(
                dt: 1.0 / 60.0,
                targetLeftX: center - halfW,
                targetRightX: center + halfW,
                targetExpansion: 1.0,
                targetBarOffsetX: 0,
                isFingerDown: true,
                reduceMotion: false
            )
            maxBloomExpansion = max(maxBloomExpansion, state.expansion)
            maxSwipeWidth = max(maxSwipeWidth, state.dynamicWidth)
            if frame >= 18 {
                minCatchupWidth = min(minCatchupWidth, state.dynamicWidth)
            }
        }

        // Leading edge pulls ahead while trailing edge lags -> stretches wide, then rebounds narrower.
        #expect(maxBloomExpansion > 1.10)
        #expect(maxSwipeWidth > nominalExpandedWidth + 16)
        #expect(minCatchupWidth < nominalExpandedWidth)

        // 2. Release onto slot 2 (width 84): shrinks smoothly (~0.38s) with cushion bounce to rest.
        state.injectReleaseImpulse(reduceMotion: false)
        var minReleaseExpansion: CGFloat = 1.0
        for _ in 0..<80 {
            state.step(
                dt: 1.0 / 60.0,
                targetLeftX: 92,
                targetRightX: 176,
                targetExpansion: 0.0,
                targetBarOffsetX: 0,
                isFingerDown: false,
                reduceMotion: false
            )
            minReleaseExpansion = min(minReleaseExpansion, state.expansion)
        }

        #expect(minReleaseExpansion < -0.06)
        #expect(
            state.isAtRest(
                targetLeftX: 92,
                targetRightX: 176,
                targetExpansion: 0,
                targetBarOffsetX: 0
            )
        )
    }

    @Test
    func liquidPhysicsUsesCriticalDampingWithoutOvershootWhenReduceMotionEnabled() {
        var state = DewLiquidPhysicsState()
        state.initialize(slotRect: CGRect(x: 4, y: 4, width: 84, height: 52))
        state.injectTouchDownImpulse(reduceMotion: true)

        var maxExpansion: CGFloat = 0
        for _ in 0..<60 {
            state.step(
                dt: 1.0 / 60.0,
                targetLeftX: 92,
                targetRightX: 176,
                targetExpansion: 1.0,
                targetBarOffsetX: 4.0,
                isFingerDown: true,
                reduceMotion: true
            )
            maxExpansion = max(maxExpansion, state.expansion)
            #expect(abs(state.barOffsetX) < 0.001)
        }
        #expect(maxExpansion <= 1.01)

        state.injectReleaseImpulse(reduceMotion: true)
        var minExpansion: CGFloat = 1.0
        for _ in 0..<60 {
            state.step(
                dt: 1.0 / 60.0,
                targetLeftX: 92,
                targetRightX: 176,
                targetExpansion: 0.0,
                targetBarOffsetX: 0,
                isFingerDown: false,
                reduceMotion: true
            )
            minExpansion = min(minExpansion, state.expansion)
        }
        #expect(minExpansion >= -0.01)
        #expect(
            state.isAtRest(
                targetLeftX: 92,
                targetRightX: 176,
                targetExpansion: 0,
                targetBarOffsetX: 0
            )
        )
    }

    @MainActor
    private func buildTabs(
        @DewTabBuilder<SampleTab> _ builder: () -> [DewTab<SampleTab>]
    ) -> [DewTab<SampleTab>] {
        builder()
    }
}
