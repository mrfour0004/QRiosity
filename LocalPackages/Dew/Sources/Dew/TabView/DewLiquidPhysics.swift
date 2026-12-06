import CoreGraphics
import Foundation

// MARK: - DewScrubLensCalculator

enum DewScrubLensCalculator {
    static func rubberBandedCenterX(
        at rawX: CGFloat,
        firstMidX: CGFloat,
        lastMidX: CGFloat
    ) -> CGFloat {
        if rawX < firstMidX {
            let overshoot = firstMidX - rawX
            return firstMidX - rubberBand(overshoot, limit: DewTabBarMetrics.rubberBandLimit)
        } else if rawX > lastMidX {
            let overshoot = rawX - lastMidX
            return lastMidX + rubberBand(overshoot, limit: DewTabBarMetrics.rubberBandLimit)
        }
        return rawX
    }

    static func nearestValue<SelectionValue>(
        at rawX: CGFloat,
        orderedFrames: [(value: SelectionValue, rect: CGRect)]
    ) -> SelectionValue? {
        if let containing = orderedFrames.first(where: { rawX >= $0.rect.minX && rawX <= $0.rect.maxX }) {
            return containing.value
        }
        return orderedFrames.min { abs($0.rect.midX - rawX) < abs($1.rect.midX - rawX) }?.value
    }

    static func interpolatedWidth<SelectionValue>(
        at clampedX: CGFloat,
        orderedFrames: [(value: SelectionValue, rect: CGRect)]
    ) -> CGFloat {
        guard orderedFrames.count > 1 else {
            return orderedFrames.first?.rect.width ?? 68
        }

        for index in 0..<(orderedFrames.count - 1) {
            let left = orderedFrames[index].rect
            let right = orderedFrames[index + 1].rect
            if clampedX >= left.midX && clampedX <= right.midX {
                let span = max(1, right.midX - left.midX)
                let progress = (clampedX - left.midX) / span
                return left.width + (right.width - left.width) * progress
            }
        }
        return orderedFrames.last?.rect.width ?? 68
    }

    private static func rubberBand(_ distance: CGFloat, limit: CGFloat) -> CGFloat {
        guard distance > 0, limit > 0 else { return 0 }
        return limit * (1 - exp(-distance / (limit * 2.2)))
    }
}

// MARK: - DewLiquidPhysicsState

/// Two-edge viscous liquid simulator matching native iOS Liquid Glass `UITabBar` dynamics:
/// - Leading edge tracks the finger closely while trailing edge lags behind and whips forward
///   with an underdamped bounce (creating liquid taffy stretch across tabs and rebound on stop).
/// - Volume conservation couples dynamic horizontal stretch into vertical compression & pop.
/// - Natural ~0.38s liquid bloom & settle timing prevents abrupt snapping.
struct DewLiquidPhysicsState: Equatable {
    var leftEdgeX: CGFloat = 0
    var leftVelocityX: CGFloat = 0
    var rightEdgeX: CGFloat = 76
    var rightVelocityX: CGFloat = 0
    var expansion: CGFloat = 0
    var expansionVelocity: CGFloat = 0
    var barExpansion: CGFloat = 0
    var barExpansionVelocity: CGFloat = 0
    var barOffsetX: CGFloat = 0
    var barOffsetVelocityX: CGFloat = 0
    var isInitialized = false

    var centerX: CGFloat {
        (leftEdgeX + rightEdgeX) * 0.5
    }

    var dynamicWidth: CGFloat {
        max(44, rightEdgeX - leftEdgeX)
    }

    mutating func initialize(slotRect: CGRect) {
        leftEdgeX = slotRect.minX
        rightEdgeX = slotRect.maxX
        leftVelocityX = 0
        rightVelocityX = 0
        expansion = 0
        expansionVelocity = 0
        barExpansion = 0
        barExpansionVelocity = 0
        barOffsetX = 0
        barOffsetVelocityX = 0
        isInitialized = true
    }

    mutating func injectTouchDownImpulse(reduceMotion: Bool) {
        guard !reduceMotion else { return }
        expansionVelocity = max(expansionVelocity, 2.2)
        barExpansionVelocity = max(barExpansionVelocity, 1.8)
    }

    mutating func injectReleaseImpulse(reduceMotion: Bool) {
        guard !reduceMotion else { return }
        expansionVelocity = min(expansionVelocity, -0.8)
    }

    mutating func step(
        dt rawDt: TimeInterval,
        targetLeftX: CGFloat,
        targetRightX: CGFloat,
        targetExpansion: CGFloat,
        targetBarOffsetX: CGFloat,
        isFingerDown: Bool,
        reduceMotion: Bool
    ) {
        let clampedTotalDt = min(max(rawDt, 1.0 / 240.0), 1.0 / 30.0)
        let subSteps = clampedTotalDt > (1.0 / 90.0) ? 2 : 1
        let dt = CGFloat(clampedTotalDt / Double(subSteps))
        let targetMidX = (targetLeftX + targetRightX) * 0.5

        for _ in 0..<subSteps {
            let currentMidX = (leftEdgeX + rightEdgeX) * 0.5
            let deltaMidX = targetMidX - currentMidX

            let omegaLead: CGFloat = isFingerDown ? 21.0 : 16.5
            let zetaLead: CGFloat = reduceMotion ? 1.0 : 0.60
            let omegaTrail: CGFloat = isFingerDown ? 11.0 : 14.0
            let zetaTrail: CGFloat = reduceMotion ? 1.0 : 0.38
            let omegaNeutral: CGFloat = 15.0
            let zetaNeutral: CGFloat = reduceMotion ? 1.0 : 0.42

            let omegaLeft: CGFloat
            let zetaLeft: CGFloat
            let omegaRight: CGFloat
            let zetaRight: CGFloat

            if reduceMotion {
                omegaLeft = 22.0
                zetaLeft = 1.0
                omegaRight = 22.0
                zetaRight = 1.0
            } else if deltaMidX > 1.5 {
                omegaRight = omegaLead
                zetaRight = zetaLead
                omegaLeft = omegaTrail
                zetaLeft = zetaTrail
            } else if deltaMidX < -1.5 {
                omegaLeft = omegaLead
                zetaLeft = zetaLead
                omegaRight = omegaTrail
                zetaRight = zetaTrail
            } else {
                omegaLeft = omegaNeutral
                zetaLeft = zetaNeutral
                omegaRight = omegaNeutral
                zetaRight = zetaNeutral
            }

            let accelLeft = -omegaLeft * omegaLeft * (leftEdgeX - targetLeftX)
                - 2.0 * zetaLeft * omegaLeft * leftVelocityX
            leftVelocityX += accelLeft * dt
            leftEdgeX += leftVelocityX * dt

            let accelRight = -omegaRight * omegaRight * (rightEdgeX - targetRightX)
                - 2.0 * zetaRight * omegaRight * rightVelocityX
            rightVelocityX += accelRight * dt
            rightEdgeX += rightVelocityX * dt

            if rightEdgeX - leftEdgeX < 44 {
                let mid = (leftEdgeX + rightEdgeX) * 0.5
                leftEdgeX = mid - 22
                rightEdgeX = mid + 22
            }

            let omegaExp: CGFloat = targetExpansion > 0.5 ? 16.5 : 13.5
            let zetaExp: CGFloat = reduceMotion ? 1.0 : (targetExpansion > 0.5 ? 0.40 : 0.44)
            let accelExp = -omegaExp * omegaExp * (expansion - targetExpansion)
                - 2.0 * zetaExp * omegaExp * expansionVelocity
            expansionVelocity += accelExp * dt
            expansion += expansionVelocity * dt

            let omegaBarExp: CGFloat = 15.0
            let zetaBarExp: CGFloat = reduceMotion ? 1.0 : 0.40
            let accelBarExp = -omegaBarExp * omegaBarExp * (barExpansion - targetExpansion)
                - 2.0 * zetaBarExp * omegaBarExp * barExpansionVelocity
            barExpansionVelocity += accelBarExp * dt
            barExpansion += barExpansionVelocity * dt

            let omegaBarX: CGFloat = 16.0
            let zetaBarX: CGFloat = reduceMotion ? 1.0 : 0.48
            let targetBar = reduceMotion ? 0 : targetBarOffsetX
            let accelBarX = -omegaBarX * omegaBarX * (barOffsetX - targetBar)
                - 2.0 * zetaBarX * omegaBarX * barOffsetVelocityX
            barOffsetVelocityX += accelBarX * dt
            barOffsetX += barOffsetVelocityX * dt
        }
    }

    func isAtRest(
        targetLeftX: CGFloat,
        targetRightX: CGFloat,
        targetExpansion: CGFloat,
        targetBarOffsetX: CGFloat
    ) -> Bool {
        abs(leftEdgeX - targetLeftX) < 0.08
            && abs(rightEdgeX - targetRightX) < 0.08
            && abs(leftVelocityX) < 0.4
            && abs(rightVelocityX) < 0.4
            && abs(expansion - targetExpansion) < 0.002
            && abs(expansionVelocity) < 0.01
            && abs(barExpansion - targetExpansion) < 0.002
            && abs(barExpansionVelocity) < 0.01
            && abs(barOffsetX - targetBarOffsetX) < 0.05
            && abs(barOffsetVelocityX) < 0.3
    }
}
