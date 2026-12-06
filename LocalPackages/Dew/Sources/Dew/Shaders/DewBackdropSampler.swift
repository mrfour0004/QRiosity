import QuartzCore
import SwiftUI
import UIKit

/// Snapshot of the live tab content strip directly behind `DewTabBar` (captured strictly below the
/// tab bar layer so `DewTabBar` never refracts itself and `NavigationStack` stays untouched).
struct DewBackdropSnapshot {
    let image: UIImage
    let stripRectInContainer: CGRect
}

/// Lightweight `@MainActor` coordinator that captures a small `1.0x` bottom strip of the topmost
/// static tab content view behind `DewTabBar` during press-and-hold or drag gestures.
@MainActor
final class DewBackdropController {
    static let stripHeight: CGFloat = 156

    weak var probeView: UIView?

    func captureBottomStrip() -> DewBackdropSnapshot? {
        guard let probeView,
            let (ancestorView, probeChildLayer) = Self.findContentContainer(for: probeView)
        else {
            return nil
        }

        let bounds = ancestorView.bounds
        guard bounds.width > 2, bounds.height > 2 else {
            return nil
        }

        let captureHeight = min(Self.stripHeight, bounds.height)
        let stripRect = CGRect(
            x: 0,
            y: bounds.height - captureHeight,
            width: bounds.width,
            height: captureHeight
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: stripRect.size, format: format)
        let image = renderer.image { rendererContext in
            let cgContext = rendererContext.cgContext
            cgContext.translateBy(x: -stripRect.minX, y: -stripRect.minY)

            guard let sublayers = ancestorView.layer.sublayers else { return }

            var layersBeforeProbe: [CALayer] = []
            for sublayer in sublayers {
                if sublayer === probeChildLayer {
                    break
                }
                guard !sublayer.isHidden, sublayer.opacity > 0.001 else {
                    continue
                }
                layersBeforeProbe.append(sublayer)
            }

            let topmostVisibleViewIndex = layersBeforeProbe.lastIndex { layer in
                guard let subview = layer.delegate as? UIView,
                    !subview.isHidden,
                    subview.alpha > 0.001
                else {
                    return false
                }
                return subview.convert(subview.bounds, to: ancestorView).intersects(stripRect)
            }

            for (index, sublayer) in layersBeforeProbe.enumerated() {
                if let subview = sublayer.delegate as? UIView {
                    guard index == topmostVisibleViewIndex else {
                        continue
                    }
                    let frameInAncestor = subview.convert(subview.bounds, to: ancestorView)
                    subview.drawHierarchy(in: frameInAncestor, afterScreenUpdates: false)
                } else {
                    cgContext.saveGState()
                    cgContext.translateBy(x: sublayer.frame.origin.x, y: sublayer.frame.origin.y)
                    sublayer.render(in: cgContext)
                    cgContext.restoreGState()
                }
            }
        }

        let stripInContainer = ancestorView.convert(stripRect, to: probeView)
        return DewBackdropSnapshot(image: image, stripRectInContainer: stripInContainer)
    }

    private static func findContentContainer(for probe: UIView) -> (UIView, CALayer)? {
        var currentLayer: CALayer = probe.layer
        var currentView: UIView? = probe.superview

        while let view = currentView {
            if let sublayers = view.layer.sublayers, sublayers.count > 1,
                sublayers.contains(where: { $0 === currentLayer })
            {
                return (view, currentLayer)
            }
            currentLayer = view.layer
            currentView = view.superview
        }
        return nil
    }
}

/// Invisible zero-hit-testing `UIView` placed immediately above the tab content `ZStack` and
/// strictly below `DewTabBar` to partition content sublayers from tab bar sublayers.
struct DewBackdropProbe: UIViewRepresentable {
    let controller: DewBackdropController

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        controller.probeView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        controller.probeView = uiView
    }
}
