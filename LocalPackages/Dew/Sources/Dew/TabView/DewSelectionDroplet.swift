import SwiftUI

// MARK: - RefractedTabCapsuleShape

/// Refracts the underlying `.glassEffect(.regular)` tab bar capsule gently inward (~2pt) strictly
/// inside the water droplet's footprint using a lightweight 68-point perimeter for 120Hz fluidity.
struct RefractedTabCapsuleShape: Shape, Animatable {
    var centerX: CGFloat
    var dropletWidth: CGFloat
    var dropletHeight: CGFloat
    var expansion: CGFloat

    nonisolated var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>,
        AnimatablePair<CGFloat, CGFloat>
    > {
        get {
            AnimatablePair(
                AnimatablePair(centerX, dropletWidth),
                AnimatablePair(dropletHeight, expansion)
            )
        }
        set {
            centerX = newValue.first.first
            dropletWidth = newValue.first.second
            dropletHeight = newValue.second.first
            expansion = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let clampedExpansion = min(max(expansion, 0), 1.3)
        guard clampedExpansion > 0.002,
            dropletWidth > 2,
            dropletHeight > 2,
            rect.width > 0,
            rect.height > 0
        else {
            return Capsule().path(in: rect)
        }

        let radius = min(rect.width, rect.height) * 0.5
        let straightStartX = rect.minX + radius
        let straightEndX = rect.maxX - radius
        let straightSegments = 20
        let arcSegments = 14

        var perimeter: [CGPoint] = []
        perimeter.reserveCapacity((straightSegments + arcSegments) * 2)

        if straightEndX > straightStartX {
            for step in 0..<straightSegments {
                let fraction = CGFloat(step) / CGFloat(straightSegments)
                let x = straightStartX + (straightEndX - straightStartX) * fraction
                perimeter.append(CGPoint(x: x, y: rect.minY))
            }
        }

        for step in 0..<arcSegments {
            let angle = -.pi * 0.5 + .pi * (CGFloat(step) / CGFloat(arcSegments))
            perimeter.append(
                CGPoint(
                    x: straightEndX + cos(angle) * radius,
                    y: rect.midY + sin(angle) * radius
                )
            )
        }

        if straightEndX > straightStartX {
            for step in 0..<straightSegments {
                let fraction = CGFloat(step) / CGFloat(straightSegments)
                let x = straightEndX - (straightEndX - straightStartX) * fraction
                perimeter.append(CGPoint(x: x, y: rect.maxY))
            }
        }

        for step in 0..<arcSegments {
            let angle = .pi * 0.5 + .pi * (CGFloat(step) / CGFloat(arcSegments))
            perimeter.append(
                CGPoint(
                    x: straightStartX + cos(angle) * radius,
                    y: rect.midY + sin(angle) * radius
                )
            )
        }

        let lensRadius = dropletHeight * 0.5
        let spineHalfLength = max(0, (dropletWidth - dropletHeight) * 0.5)
        let lensMidY = rect.midY

        var warpedPath = Path()
        for (index, point) in perimeter.enumerated() {
            let warped = refractedPoint(
                point,
                centerX: centerX,
                lensMidY: lensMidY,
                lensRadius: lensRadius,
                spineHalfLength: spineHalfLength,
                clampedExpansion: clampedExpansion
            )
            if index == 0 {
                warpedPath.move(to: warped)
            } else {
                warpedPath.addLine(to: warped)
            }
        }
        warpedPath.closeSubpath()
        return warpedPath
    }

    private func refractedPoint(
        _ point: CGPoint,
        centerX: CGFloat,
        lensMidY: CGFloat,
        lensRadius: CGFloat,
        spineHalfLength: CGFloat,
        clampedExpansion: CGFloat
    ) -> CGPoint {
        let spineX = min(max(point.x, centerX - spineHalfLength), centerX + spineHalfLength)
        let distance = hypot(point.x - spineX, point.y - lensMidY)
        let normalizedRadius = distance / lensRadius
        guard normalizedRadius < 1.0 else {
            return point
        }

        let ramp = min(max((1.0 - normalizedRadius) / 0.17, 0), 1)
        let smoothRamp = ramp * ramp * (3 - 2 * ramp)
        let pull = DewTabBarMetrics.barRefractionPull * smoothRamp * clampedExpansion

        return CGPoint(
            x: centerX + (point.x - centerX) * (1.0 - pull * 0.72),
            y: lensMidY + (point.y - lensMidY) * (1.0 - pull)
        )
    }
}

// MARK: - AnimatableOuterCutoutModifier

struct AnimatableOuterCutoutModifier: ViewModifier, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var height: CGFloat

    nonisolated var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(centerX, AnimatablePair(width, height)) }
        set {
            centerX = newValue.first
            width = newValue.second.first
            height = newValue.second.second
        }
    }

    func body(content: Content) -> some View {
        content.mask {
            Canvas { context, size in
                var path = Path(CGRect(origin: .zero, size: size))
                if width > 0.5 && height > 0.5 {
                    let cutout = CGRect(
                        x: centerX - width * 0.5,
                        y: (size.height - height) * 0.5,
                        width: width,
                        height: height
                    )
                    path.addPath(Capsule().path(in: cutout))
                }
                context.fill(path, with: .color(.black), style: FillStyle(eoFill: true))
            }
        }
    }
}

// MARK: - UnifiedSelectionDroplet

/// Single continuous view serving as both the recessed resting pill (`expansion == 0`) and the
/// refracting liquid droplet (`expansion == 1`):
/// - Renders GPU Metal grazing light-scattering & chromatic dispersion along the outer meniscus
///   strictly from uncovered background content above and below the tab bar.
/// - Refracts `.tint` tab icons and labels via `dewDropletSymbolLens` (`1.0x` crisp center for
///   `u <= 0.80`, `0.0pt` seamless boundary join at `u = 1.0`).
struct UnifiedSelectionDroplet<TintedRow: View>: View {
    let barWidth: CGFloat
    let centerX: CGFloat
    let dropletWidth: CGFloat
    let dropletHeight: CGFloat
    let expansion: CGFloat
    let dropletCenterInContainer: CGPoint
    let backdropSnapshot: DewBackdropSnapshot?
    let isDark: Bool
    let reduceMotion: Bool
    let tintedRow: TintedRow

    var body: some View {
        let opacityExp = min(max(expansion, 0), 1)
        let restingFillOpacity = isDark ? 0.38 : 0.075
        let activeBodyShade = isDark ? 0.14 : 0.02
        let bodyDarkOpacity = restingFillOpacity * (1.0 - opacityExp) + activeBodyShade * opacityExp
        let dropletOffsetX = centerX - dropletWidth * 0.5
        let safeWidth = max(1, dropletWidth)
        let safeHeight = max(1, dropletHeight)

        ZStack {
            Capsule()
                .fill(Color.black.opacity(bodyDarkOpacity))

            if !reduceMotion,
                opacityExp > 0.008,
                let snapshot = backdropSnapshot,
                dropletCenterInContainer != .zero
            {
                dropletBackdropScatteringLayer(
                    snapshot: snapshot,
                    safeWidth: safeWidth,
                    safeHeight: safeHeight,
                    opacityExp: opacityExp
                )
            }

            Color.clear
                .frame(width: safeWidth, height: safeHeight)
                .overlay(alignment: .leading) {
                    tintedRow
                        .frame(width: barWidth, height: DewTabBarMetrics.barHeight)
                        .offset(x: -dropletOffsetX)
                }
                .compositingGroup()
                .layerEffect(
                    DewShaders.dropletSymbolLens(
                        dropletSize: CGSize(width: safeWidth, height: safeHeight),
                        expansion: opacityExp
                    ),
                    maxSampleOffset: DewShaders.symbolMaxSampleOffset,
                    isEnabled: opacityExp > 0.01 && !reduceMotion
                )
                .mask {
                    Capsule()
                }

            if opacityExp > 0.004 {
                dropletSpecularMeniscus(opacityExp: opacityExp)
            }
        }
        .frame(width: safeWidth, height: safeHeight)
        .shadow(
            color: .black.opacity((isDark ? 0.38 : 0.12) * opacityExp),
            radius: 10,
            x: 0,
            y: 4 * opacityExp
        )
        .offset(x: dropletOffsetX)
    }

    private func dropletBackdropScatteringLayer(
        snapshot: DewBackdropSnapshot,
        safeWidth: CGFloat,
        safeHeight: CGFloat,
        opacityExp: CGFloat
    ) -> some View {
        let pad = DewShaders.backdropPad
        let canvasWidth = safeWidth + pad * 2
        let canvasHeight = safeHeight + pad * 2
        let stripRect = snapshot.stripRectInContainer
        let imageOffsetX = (canvasWidth * 0.5) - (dropletCenterInContainer.x - stripRect.minX)
        let imageOffsetY = (canvasHeight * 0.5) - (dropletCenterInContainer.y - stripRect.minY)

        return Color.clear
            .frame(width: canvasWidth, height: canvasHeight)
            .overlay(alignment: .topLeading) {
                Image(uiImage: snapshot.image)
                    .resizable()
                    .frame(width: stripRect.width, height: stripRect.height)
                    .offset(x: imageOffsetX, y: imageOffsetY)
            }
            .clipped()
            .compositingGroup()
            .layerEffect(
                DewShaders.liquidBackdrop(
                    dropletSize: CGSize(width: safeWidth, height: safeHeight),
                    pad: pad,
                    barHalfHeight: DewTabBarMetrics.barHeight * 0.5,
                    expansion: opacityExp,
                    isDark: isDark
                ),
                maxSampleOffset: DewShaders.backdropMaxSampleOffset,
                isEnabled: true
            )
            .frame(width: safeWidth, height: safeHeight)
            .mask {
                Capsule()
            }
    }

    private func dropletSpecularMeniscus(opacityExp: CGFloat) -> some View {
        Capsule()
            .inset(by: 0.35)
            .strokeBorder(
                AngularGradient(
                    stops: [
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.03 : 0.10) * opacityExp),
                            location: 0.02
                        ),
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.50 : 0.78) * opacityExp),
                            location: 0.25
                        ),
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.03 : 0.10) * opacityExp),
                            location: 0.48
                        ),
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.03 : 0.10) * opacityExp),
                            location: 0.52
                        ),
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.60 : 0.85) * opacityExp),
                            location: 0.75
                        ),
                        Gradient.Stop(
                            color: .white.opacity((isDark ? 0.03 : 0.10) * opacityExp),
                            location: 0.98
                        )
                    ],
                    center: .center
                ),
                lineWidth: 0.85
            )
    }
}
