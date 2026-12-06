import SwiftUI

enum DewShaders {
    static let backdropPad: CGFloat = 40
    static let backdropMaxSampleOffset = CGSize(width: 36, height: 36)
    static let symbolMaxSampleOffset = CGSize(width: 14, height: 14)

    static func liquidBackdrop(
        dropletSize: CGSize,
        pad: CGFloat,
        barHalfHeight: CGFloat,
        expansion: CGFloat,
        isDark: Bool
    ) -> Shader {
        ShaderLibrary.bundle(.module).dewLiquidBackdrop(
            .float2(Float(dropletSize.width), Float(dropletSize.height)),
            .float(Float(pad)),
            .float(Float(barHalfHeight)),
            .float(Float(expansion)),
            .float(isDark ? 1.0 : 0.0)
        )
    }

    static func dropletSymbolLens(
        dropletSize: CGSize,
        expansion: CGFloat
    ) -> Shader {
        ShaderLibrary.bundle(.module).dewDropletSymbolLens(
            .float2(Float(dropletSize.width), Float(dropletSize.height)),
            .float(Float(expansion))
        )
    }
}
