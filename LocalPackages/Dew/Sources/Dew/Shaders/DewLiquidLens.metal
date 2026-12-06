#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace {
    inline float capsuleSignedDistance(
        float2 p,
        float halfSpine,
        float radius,
        thread float2 &outDir
    ) {
        float clampedX = clamp(p.x, -halfSpine, halfSpine);
        float2 q = float2(p.x - clampedX, p.y);
        float dist = length(q);
        outDir = (dist > 1e-4f) ? (q / dist) : float2(0.0f, -1.0f);
        return dist - radius;
    }

    inline half4 sampleScatteredBackdrop(
        SwiftUI::Layer layer,
        float2 basePos,
        float2 radialDir,
        float2 tangentDir,
        float radialSpread,
        float tangentSpread
    ) {
        half4 acc = layer.sample(basePos) * 0.28h;
        acc += layer.sample(basePos + tangentDir * tangentSpread) * 0.17h;
        acc += layer.sample(basePos - tangentDir * tangentSpread) * 0.17h;
        acc += layer.sample(basePos + tangentDir * (tangentSpread * 1.95f)) * 0.09h;
        acc += layer.sample(basePos - tangentDir * (tangentSpread * 1.95f)) * 0.09h;
        acc += layer.sample(basePos + radialDir * radialSpread) * 0.10h;
        acc += layer.sample(basePos - radialDir * radialSpread) * 0.10h;
        return acc;
    }
}

/// Real-time 3D capsule water-droplet refraction, R/G/B chromatic dispersion, and anisotropic
/// light-scattering strictly from uncovered background content outside the tab bar band.
[[ stitchable ]] half4 dewLiquidBackdrop(
    float2 position,
    SwiftUI::Layer layer,
    float2 dropletSize,
    float pad,
    float barHalfHeight,
    float expansion,
    float isDark
) {
    float expClamped = clamp(expansion, 0.0f, 1.25f);
    if (expClamped <= 0.005f || dropletSize.x < 2.0f || dropletSize.y < 2.0f) {
        return half4(0.0h);
    }

    float2 center = float2(pad + dropletSize.x * 0.5f, pad + dropletSize.y * 0.5f);
    float radius = dropletSize.y * 0.5f;
    float halfSpine = max(0.0f, (dropletSize.x - dropletSize.y) * 0.5f);
    float2 p = position - center;

    float2 dir = float2(0.0f);
    float sd = capsuleSignedDistance(p, halfSpine, radius, dir);
    if (sd >= 0.0f) {
        return half4(0.0h);
    }

    float u = saturate((sd + radius) / max(radius, 1.0f));
    float meniscusRim = smoothstep(0.64f, 0.96f, u);
    if (meniscusRim <= 0.002f) {
        return half4(0.0h);
    }

    // Grazing outward refraction at the curved meniscus rim to gather light from the uncovered
    // background above & below the tab bar (|sampleY - centerY| > barHalfHeight).
    float outerGrazing = pow(u, 3.0f);
    float2 baseOffset = dir * (16.5f * outerGrazing * expClamped);
    float2 posG = position + baseOffset;

    // Exclude any ray landing inside the tab bar vertical footprint so the droplet never reflects
    // content covered by the frosted tab bar.
    float sampleAbsY = abs(posG.y - center.y);
    float uncoveredMask = smoothstep(barHalfHeight - 1.0f, barHalfHeight + 4.0f, sampleAbsY);
    if (uncoveredMask <= 0.002f) {
        return half4(0.0h);
    }

    float edgeAA = smoothstep(0.0f, -0.9f, sd);
    float verticalEmphasis = 0.35f + 0.65f * abs(dir.y);
    float chromaMagnitude = (1.0f * meniscusRim + 4.2f * outerGrazing)
        * verticalEmphasis
        * expClamped;
    float2 chromaAxis = dir * chromaMagnitude;

    float2 posR = posG - chromaAxis;
    float2 posB = posG + chromaAxis;

    float2 tangent = float2(-dir.y, dir.x);
    float radialSpread = (1.1f + 2.4f * meniscusRim) * expClamped;
    float tangentSpread = (1.6f + 7.4f * meniscusRim * meniscusRim) * expClamped;

    half4 sR = sampleScatteredBackdrop(layer, posR, dir, tangent, radialSpread, tangentSpread);
    half4 sG = sampleScatteredBackdrop(layer, posG, dir, tangent, radialSpread, tangentSpread);
    half4 sB = sampleScatteredBackdrop(layer, posB, dir, tangent, radialSpread, tangentSpread);

    half3 rgb = half3(sR.r, sG.g, sB.b);

    half meanChroma = (rgb.r + rgb.g + rgb.b) * 0.3333h;
    half3 chromaDeltaVec = rgb - half3(meanChroma);
    rgb += chromaDeltaVec * half(0.45f * meniscusRim * expClamped);
    rgb = max(rgb, half3(0.0h));

    half luma = dot(rgb, half3(0.299h, 0.587h, 0.114h));
    half scatterBloom = max(0.0h, luma - 0.16h)
        * half((0.28f + 0.56f * meniscusRim) * expClamped);
    rgb += rgb * scatterBloom;

    float rimShade = (isDark > 0.5f) ? 0.94f : 1.00f;
    rgb *= half(rimShade);

    half finalAlpha = half(saturate(expClamped) * meniscusRim * uncoveredMask * 0.92f * edgeAA);
    return half4(rgb * finalAlpha, finalAlpha);
}

/// Per-pixel zero-gap 2D capsule meniscus refraction + subtle R/G/B dispersion for `.tint` tab
/// symbols inside `UnifiedSelectionDroplet`.
[[ stitchable ]] half4 dewDropletSymbolLens(
    float2 position,
    SwiftUI::Layer layer,
    float2 dropletSize,
    float expansion
) {
    float expClamped = clamp(expansion, 0.0f, 1.25f);
    if (expClamped <= 0.01f || dropletSize.x < 2.0f || dropletSize.y < 2.0f) {
        return layer.sample(position);
    }

    float2 center = dropletSize * 0.5f;
    float radius = dropletSize.y * 0.5f;
    float halfSpine = max(0.0f, (dropletSize.x - dropletSize.y) * 0.5f);
    float2 p = position - center;

    float2 dir = float2(0.0f);
    float sd = capsuleSignedDistance(p, halfSpine, radius, dir);
    if (sd >= 0.0f) {
        return half4(0.0h);
    }

    float u = saturate((sd + radius) / max(radius, 1.0f));
    if (u <= 0.80f) {
        return layer.sample(position);
    }

    float t = saturate((u - 0.80f) / 0.20f);
    float wave = sin(3.14159265f * t);

    float pullBase = 3.2f * wave * expClamped;
    float chromaDelta = 0.85f * wave * t * expClamped;

    float2 sampleR = position - dir * (pullBase - chromaDelta);
    float2 sampleG = position - dir * pullBase;
    float2 sampleB = position - dir * (pullBase + chromaDelta);

    float2 tangent = float2(-dir.y, dir.x);
    float scatter = 0.45f * wave * expClamped;

    half4 cR = (layer.sample(sampleR) * 0.66h
        + layer.sample(sampleR + tangent * scatter) * 0.17h
        + layer.sample(sampleR - tangent * scatter) * 0.17h);
    half4 cG = (layer.sample(sampleG) * 0.66h
        + layer.sample(sampleG + tangent * scatter) * 0.17h
        + layer.sample(sampleG - tangent * scatter) * 0.17h);
    half4 cB = (layer.sample(sampleB) * 0.66h
        + layer.sample(sampleB + tangent * scatter) * 0.17h
        + layer.sample(sampleB - tangent * scatter) * 0.17h);

    half outAlpha = max(cR.a, max(cG.a, cB.a));
    half3 outRGB = half3(cR.r, cG.g, cB.b);
    return half4(outRGB, outAlpha);
}
