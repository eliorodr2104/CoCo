#include <metal_stdlib>
using namespace metal;

/// One moment of `OnboardingDeparture`. Matches `OnboardingDepartureFrame`, which says what is what.
struct DepartureFrame {
    float4 view;
    float4 stage;
    float4 line;
    float4 lineLight;
    float4 neck;
    float4 cut;
    float4 drop;
    float4 bead;
    float4 box;
    float4 glass;
    float4 ripple;
    float4 composer;
    float4 content;
    float4 wave;
    float4 text;
    float4 forming;
    float4 tone;
};

struct DepartureVertex {
    float4 position [[position]];
};

vertex DepartureVertex onboardingDepartureVertex(uint id [[vertex_id]]) {
    // One triangle that covers the window.
    float2 corner = float2((id << 1) & 2, id & 2);
    DepartureVertex out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

constexpr sampler departureSampler(filter::linear, address::clamp_to_edge);

// MARK: - Shapes

/// Distance to an ellipse, close enough near its edge, where it matters.
static float departureEllipse(float2 p, float2 axes) {
    float outer = length(p / axes);
    float inner = length(p / (axes * axes));
    float edge  = outer < 0.0001 ? -min(axes.x, axes.y) : outer * (outer - 1.0) / inner;
    // Off the ends of a flat one the guess is far too close.
    return max(edge, abs(p.x) - axes.x);
}

static float departureBox(float2 p, float4 box, float corner) {
    float2 q = abs(p - box.xy) - box.zw + corner;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

/// The closer of two shapes, run together where they are within `k` of each other.
static float departureJoin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/// All the glass there is: the line, what hangs from it, and the box it lands in.
static float departureGlass(float2 p, constant DepartureFrame& f) {
    float d = 100000.0;
    float k = f.cut.w;

    if (f.line.w > 0.02) {
        float  across = (p.x - f.line.x) / max(f.line.z, 1.0);
        float2 q      = p - f.line.xy - float2(0.0, f.lineLight.x * min(across * across, 1.5));
        d = departureEllipse(q, f.line.zw);
    }
    if (f.drop.z > 0.0) {
        d = departureJoin(d, departureEllipse(p - f.drop.xy, f.drop.zw), k);

        // Two horns that meet at the waist, and part there once it has snapped.
        float top = f.neck.y, bottom = f.neck.z, end = f.neck.w, waist = f.cut.z;
        if (f.cut.x - top > 1.0) {
            float y    = clamp(p.y, top, f.cut.x);
            float part = (y - top) / (f.cut.x - top);
            d = departureJoin(d, length(p - float2(f.neck.x, y)) - mix(end, waist, 1.0 - (1.0 - part) * (1.0 - part)), k * 0.5);
        }
        if (bottom - f.cut.y > 1.0) {
            float y    = clamp(p.y, f.cut.y, bottom);
            float part = (bottom - y) / (bottom - f.cut.y);
            d = departureJoin(d, length(p - float2(f.neck.x, y)) - mix(end, waist, 1.0 - (1.0 - part) * (1.0 - part)), k * 0.5);
        }
    }
    if (f.bead.z > 0.0) {
        d = departureJoin(d, length(p - f.bead.xy) - f.bead.z, 6.0);
    }
    if (f.box.z > 0.0) {
        d = departureJoin(d, departureBox(p, f.box, f.glass.x), k);
    }
    return d;
}

// MARK: - Pictures

/// A window's picture at `p`, out of focus by `blur`: from sharp through three blurs, each about three
/// times the one before, so in between there is never a sharp edge inside a soft one.
static float3 departurePicture(
    texture2d<float>       sharp,
    texture2d_array<float> blurred,
    float2                 p,
    float                  blur,
    constant DepartureFrame& f
) {
    float2 uv    = p / f.view.xy;
    float  depth = saturate(blur) * 3.0;
    float4 color;
    if (depth < 0.001) {
        color = sharp.sample(departureSampler, uv, level(0));
    } else {
        uint  lower = uint(min(depth, 2.999));
        float part  = depth - float(lower);
        float4 a = lower == 0 ? sharp.sample(departureSampler, uv, level(0)) : blurred.sample(departureSampler, uv, lower - 1);
        color = mix(a, blurred.sample(departureSampler, uv, lower), part);
    }
    // The corners of a window are see-through, and dark where a blur takes them in.
    return color.a > 0.001 ? color.rgb / color.a : float3(0.0);
}

fragment float4 onboardingDepartureFragment(
    DepartureVertex          in            [[stage_in]],
    constant DepartureFrame& f             [[buffer(0)]],
    texture2d<float>         before        [[texture(0)]],
    texture2d_array<float>   beforeBlurred [[texture(1)]],
    texture2d<float>         after         [[texture(2)]],
    texture2d_array<float>   afterBlurred  [[texture(3)]]
) {
    float2 p      = in.position.xy / f.view.z;
    bool   isDark = f.view.w > 0.5;
    float3 tone   = f.tone.rgb;

    // The wave, measured from the composer it leaves.
    float2 nudge     = float2(0.75, 0.0);
    float  rim       = departureBox(p, f.composer, 20.0);
    float2 outward   = normalize(float2(
        departureBox(p + nudge.xy, f.composer, 20.0) - departureBox(p - nudge.xy, f.composer, 20.0),
        departureBox(p + nudge.yx, f.composer, 20.0) - departureBox(p - nudge.yx, f.composer, 20.0)
    ) + 0.00001);
    float  ahead     = rim - f.wave.x;
    float  crest     = exp(-pow(ahead / 26.0, 2.0)) * f.wave.y;
    float  unfocused = f.stage.x * smoothstep(-34.0, 30.0, ahead);
    float2 push      = outward * (ahead / 26.0) * crest * 15.0;

    // The welcome comes up out of its own blur, which clears from its middle outward and from the top
    // line down. Until then there is only the ground it stands on.
    float2 drift  = float2(0.0);
    float  hidden = 0.0;
    if (f.text.z > 0.0) {
        float2 q      = (p - f.text.xy) / max(f.text.zw, 1.0);
        float  inside = smoothstep(1.6, 1.2, abs(q.x)) * smoothstep(3.4, 2.4, abs(q.y));
        float  delay  = 0.3 * min(abs(q.x), 1.0) + 0.08 * saturate(q.y * 0.5 + 0.5);
        float  formed = smoothstep(0.0, 1.0, saturate((f.forming.x * 1.5 - delay) / 1.0));
        float  left   = (1.0 - formed) * inside;
        unfocused     = max(unfocused, left * step(0.0001, f.stage.w));
        hidden        = inside * (1.0 - smoothstep(0.0, 0.3, saturate(f.forming.x * 1.5 - delay)));
        // The words move as one, or their letters would lean on each other.
        float  rest   = pow(1.0 - f.forming.x, 3.0);
        drift         = float2((p.x - f.text.x) * -0.07, -f.forming.y) * rest * inside;
    }

    // The composer is not on stage before the box is: the light brings it.
    float3 ground = departurePicture(after, afterBlurred, f.composer.xy - float2(0.0, f.composer.w + 40.0), 1.0, f);
    float3 blank  = departurePicture(after, afterBlurred, f.text.xy - float2(0.0, f.text.w + 60.0), 0.0, f);

    // What is on stage: the onboarding screen turning into the workspace, both out of focus.
    auto stage = [&](float2 at, float blur) {
        float3 color = float3(0.0);
        if (f.stage.w < 1.0) {
            float2 middle = f.view.xy * 0.5;
            color = departurePicture(before, beforeBlurred, middle + (at - middle) / f.stage.y, blur, f);
        }
        if (f.stage.w > 0.0) {
            float3 next = departurePicture(after, afterBlurred, at, blur, f);
            float  away = departureBox(at, f.composer, 20.0);
            next  = mix(next, ground, smoothstep(2.0 + 70.0 * blur, 0.0, away) * (1.0 - f.content.x));
            next  = mix(next, blank, hidden);
            color = mix(color, next, f.stage.w);
        }
        return color * f.stage.z;
    };

    float3 color;
    if (crest > 0.004) {
        // Colours part only where the wave bends them.
        color.r = stage(p + drift + push * 0.72, unfocused).r;
        color.g = stage(p + drift + push, unfocused).g;
        color.b = stage(p + drift + push * 1.28, unfocused).b;
        // The crest is a prism: a soft band of light with its colours a little apart.
        float3 band = exp(-pow((ahead + float3(-3.0, 1.0, 5.0)) / 13.0, 2.0)) * f.wave.y;
        // On a light window, which has no room for more light, what is missing of each colour is seen.
        color = isDark ? color + tone * band * 0.17 : color * (1.0 - 0.09 * (band.r + band.g + band.b - band) * 0.5);
    } else {
        color = stage(p + drift, unfocused);
    }

    // Glass.
    float d = departureGlass(p, f);
    if (d < 90.0) {
        // Light spills around the line and the drop, and glass throws a shadow on a light window.
        float  spill  = exp(-max(d, 0.0) / 18.0) * 0.26 + exp(-max(d, 0.0) / 4.0) * 0.34;
        float  glow   = f.lineLight.y * spill;
        float  shadow = f.bead.w * smoothstep(30.0, -8.0, departureGlass(p - float2(0.0, 9.0), f));
        color *= 1.0 - shadow * (isDark ? 0.30 : 0.10);
        color  = isDark ? color + tone * glow : mix(color, tone, glow * 0.34);
    }
    if (f.lineLight.z > 0.01) {
        // The snap: a point of light where the neck gave way.
        float2 q = p - float2(f.neck.x, mix(f.cut.x, f.cut.y, 0.5));
        float  r = length(q * float2(1.0, 0.6));
        color += (isDark ? tone : float3(0.45)) * f.lineLight.z * (exp(-r / 5.0) * 0.9 + exp(-r / 22.0) * 0.18);
    }

    float cover = smoothstep(0.5, -0.5, d * f.view.z);
    if (cover > 0.0) {
        float2 normal = normalize(float2(
            departureGlass(p + nudge.xy, f) - departureGlass(p - nudge.xy, f),
            departureGlass(p + nudge.yx, f) - departureGlass(p - nudge.yx, f)
        ) + 0.00001);
        // Thick in the middle and curved toward the edge, where it bends the most.
        float slope = 1.0 - saturate(-d / 24.0);
        float2 bent = normal * f.glass.y * slope * slope * slope;

        if (f.glass.w > 0.01) {
            float2 away = p - f.ripple.xy;
            float  r    = length(away);
            float  ring = r - f.ripple.z;
            bent += away / max(r, 1.0) * sin(ring / 9.0) * exp(-pow(ring / 40.0, 2.0)) * f.glass.w * 16.0;
        }
        // Through the glass the stage is in focus, whatever it is around it.
        float  soft = 0.10 * f.stage.x;
        float3 seen;
        seen.r = stage(p + bent * (1.0 - f.glass.z), soft).r;
        seen.g = stage(p + bent, soft).g;
        seen.b = stage(p + bent * (1.0 + f.glass.z), soft).b;

        // Lit from above. A dark window takes light on the rim, a light one a line of shade and a glint.
        float up     = -normal.y;
        float fringe = pow(slope, 5.0);
        float hair   = smoothstep(2.4, 0.6, -d);
        float glint  = hair * pow(saturate(dot(normal, normalize(float2(-0.35, -1.0)))), 3.0);
        float bulk   = saturate(f.glass.y / 30.0);
        if (isDark) {
            seen = seen * 1.12 + tone * (0.07 + fringe * (0.22 + 0.34 * saturate(up)) + hair * 0.20 + glint * 0.6) * bulk;
        } else {
            seen = seen * (1.0 - (0.03 + fringe * (0.16 - 0.08 * up) + hair * 0.12) * bulk) + glint * 0.5 * bulk;
        }
        if (f.box.z <= 0.0) {
            // Barely any glass is all light: the line before it gathers.
            seen = mix(isDark ? tone * 0.95 : tone * 0.8, seen, bulk);
        }
        if (f.box.z > 0.0) {
            // What is written in the composer keeps its distance from the side it is closer to.
            float2 side = p - f.box.xy;
            float2 at   = f.composer.xy + float2(side.x + sign(side.x) * (f.composer.z - f.box.z), side.y);
            seen = mix(seen, departurePicture(after, afterBlurred, at, saturate(f.content.y), f), f.content.x);
        }
        color = mix(color, seen, cover);
    }

    // Two lights leave the middle of the composer's lower edge and meet over the upper one.
    if (f.wave.z > 0.01 && abs(rim) < 40.0) {
        float2 half2 = f.composer.zw;
        float2 q     = float2(abs(p.x - f.composer.x), f.composer.y + half2.y - p.y);
        float  whole = 2.0 * half2.x + 2.0 * half2.y;
        bool   isTop = (2.0 * half2.y - q.y) < min(half2.x - q.x, q.y);
        float  along = isTop ? 2.0 * half2.y + 2.0 * half2.x - q.x : q.x + max(q.y, 0.0);
        float  gap   = f.content.z * whole - along;
        // A head and the tail it draws.
        float  lamp  = gap < 0.0 ? exp(-pow(gap / 16.0, 2.0)) : exp(-gap / 90.0);
        float  line  = exp(-pow((rim + 0.6) / 1.1, 2.0)) + 0.24 * exp(-abs(rim) / 7.0);
        float  light = lamp * line * f.wave.z;
        color = isDark ? color + tone * light * 0.95 : mix(color, tone * 0.72, saturate(light * 0.8));
    }

    // Wide soft gradients band in eight bits; a sharp picture is left as it is.
    float noise = fract(52.9829189 * fract(dot(in.position.xy, float2(0.06711056, 0.00583715)))) - 0.5;
    color += noise / 255.0 * saturate(unfocused * 4.0);

    // Where the window's round corners let something through, its own edge is right as it is.
    float outline = step(0.999, after.sample(departureSampler, p / f.view.xy, level(0)).a);
    return float4(saturate(color) * outline, outline);
}
