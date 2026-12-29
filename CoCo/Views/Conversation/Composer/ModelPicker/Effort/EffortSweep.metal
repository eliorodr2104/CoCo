#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// How much of the text covers the point, with everything `reach` around it mixed in. Its strokes are thin: the `steps`
/// from one sample to the next must be too, or they are seen several times.
static float coverage(SwiftUI::Layer layer, float2 point, float reach, int steps) {
    if (reach < 0.05) {
        return layer.sample(point).a;
    }

    float sum   = 0.0;
    float total = 0.0;
    for (int y = -steps; y <= steps; ++y) {
        for (int x = -steps; x <= steps; ++x) {
            float2 away   = float2(x, y) / float(steps);
            float  weight = exp(-2.5 * dot(away, away));
            sum   += layer.sample(point + away * reach).a * weight;
            total += weight;
        }
    }
    return sum / total;
}

/// The wave of `MetalBlurText` over text that stays the same: ahead of it the words are quiet, behind it they have their
/// ink, and where it is they are soft, a little up, and lit. Nothing is left of it at 0 and at 1.
[[ stitchable ]] half4 effortSweep(
    float2         position,
    SwiftUI::Layer layer,
    float2         size,      // Of the layer, with the room around the text.
    float          room,
    float          progress,
    float          strength,
    float          glow,
    half4          quiet,
    half4          ink,
    half4          spark
) {
    constexpr float band = 0.6;

    float along = saturate((position.x - room) / max(size.x - 2.0 * room, 1.0));
    float local = saturate(((1.0 + band) * progress - along) / band);
    float wave  = max(sin(local * M_PI_F), 0.0);
    float head  = wave * wave * strength;

    float2 point = position + float2(0.0, 1.5 * wave * strength);
    half4  color = mix(quiet, ink, half(smoothstep(0.28, 0.72, local)));
    color = mix(color, spark, half(head)) * half(coverage(layer, point, 1.4 * pow(wave, 0.65) * strength, 2));
    if (head < 0.01) {
        return color;
    }

    // The glow reaches past the letters, and lies under them.
    half4 around = ink * half(min(1.6 * coverage(layer, point, 0.9 * room, 6), 1.0) * head * glow);
    return color + around * (1.0 - color.a);
}
