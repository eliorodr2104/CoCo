#include <metal_stdlib>
using namespace metal;

/// Ambient onboarding light, returned premultiplied. `horizon` blends from a round focal glow (0)
/// to a wide, shallow glow hugging an arc (1). `drift` scales a slow sway and is 0 at rest, so
/// pausing the clock never makes the light jump.
///
/// `trail` stretches the arc's glow upward into a curtain of light while the horizon comes down, and
/// is 0 once it is in place.
[[ stitchable ]] half4 onboardingLight(
    float2 position,
    float2 center,
    float  radius,
    float  horizon,
    float  intensity,
    float  trail,
    float  drift,
    float  time,
    half4  tone
) {
    float  safeRadius = max(radius, 1.0);
    float2 sway       = float2(sin(time * 0.31), cos(time * 0.23) * 0.4) * safeRadius * 0.07 * drift;
    float2 offset     = position - center - sway;

    // Focal glow, flattened as it turns into a horizon so text below it keeps its contrast.
    float2 focalScale = float2(safeRadius, safeRadius * mix(1.0, 0.36, horizon));
    float2 focal      = offset / focalScale;
    float  glow       = exp(-dot(focal, focal));

    // Limb: a tight band along the arc, softer above it than below.
    float  across     = offset.x / safeRadius;
    float  curve      = offset.y - across * across * safeRadius * 0.08;
    float  falloff    = curve < 0.0 ? 0.22 + 0.55 * trail : 0.15;
    float  limb       = exp(-pow(curve / (safeRadius * falloff), 2.0)) * exp(-across * across * 1.6);

    float  breath     = 1.0 + 0.08 * sin(time * 0.47) * drift;
    float  light      = mix(glow, glow * 0.55 + limb * 0.45, horizon) * breath * intensity;

    float  alpha      = clamp(light, 0.0, 1.0);
    return half4(tone.rgb * half(alpha), half(alpha));
}
