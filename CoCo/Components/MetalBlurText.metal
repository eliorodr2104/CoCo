#include <metal_stdlib>
using namespace metal;

struct MetalBlurTextUniforms {
    float  progress;
    float  bandWidth;
    float  maxBlurPixels;
    float  padding;
    float2 texelSize;
    float2 oldScale;
    float2 newScale;
};

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut metalBlurTextVertex(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[4] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2( 1.0,  1.0)
    };
    constexpr float2 uvs[4] = {
        float2(0.0, 1.0),
        float2(1.0, 1.0),
        float2(0.0, 0.0),
        float2(1.0, 0.0)
    };

    VertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv       = uvs[vertexID];
    return out;
}

static float4 sampleSafe(
    texture2d<float, access::sample> tex,
    sampler                          smp,
    float2                           uv
) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        return float4(0.0);
    }
    return tex.sample(smp, uv);
}

static float4 sampleBlurred(
    texture2d<float, access::sample> tex,
    sampler                          smp,
    float2                           uv,
    float2                           stepSize
) {
    constexpr float offsets[7] = { -3.0, -2.0, -1.0, 0.0, 1.0, 2.0, 3.0 };
    constexpr float weights[7] = { 0.030, 0.105, 0.222, 0.286, 0.222, 0.105, 0.030 };

    if (stepSize.x < 0.0001 && stepSize.y < 0.0001) {
        return sampleSafe(tex, smp, uv);
    }

    float4 sum = float4(0.0);
    for (int i = 0; i < 7; ++i) {
        float2 ox = float2(offsets[i] * stepSize.x, 0.0);
        sum += sampleSafe(tex, smp, uv + ox) * (weights[i] * 0.44);
    }
    for (int j = 0; j < 7; ++j) {
        float2 oy = float2(0.0, offsets[j] * stepSize.y);
        sum += sampleSafe(tex, smp, uv + oy) * (weights[j] * 0.36);
    }

    float2 d = stepSize * 1.45;
    sum += sampleSafe(tex, smp, uv + float2( d.x,  d.y)) * 0.05;
    sum += sampleSafe(tex, smp, uv + float2(-d.x,  d.y)) * 0.05;
    sum += sampleSafe(tex, smp, uv + float2( d.x, -d.y)) * 0.05;
    sum += sampleSafe(tex, smp, uv + float2(-d.x, -d.y)) * 0.05;
    return sum;
}

fragment float4 metalBlurTextFragment(
    VertexOut                         in       [[stage_in]],
    texture2d<float, access::sample>  oldTex   [[texture(0)]],
    texture2d<float, access::sample>  newTex   [[texture(1)]],
    constant MetalBlurTextUniforms&   uniforms [[buffer(0)]]
) {
    constexpr sampler linearSampler(
        mag_filter::linear,
        min_filter::linear,
        address::clamp_to_edge
    );

    float wavePos    = mix(-uniforms.bandWidth, 1.0 + uniforms.bandWidth, uniforms.progress);
    float local      = clamp((wavePos - in.uv.x) / max(uniforms.bandWidth, 0.001), 0.0, 1.0);
    float sine       = max(sin(local * M_PI_F), 0.0);
    float blurFactor = pow(sine, 0.65);
    float morphMix   = smoothstep(0.28, 0.72, local);

    float2 blurStep = uniforms.texelSize * (blurFactor * uniforms.maxBlurPixels);
    float2 oldUV    = in.uv * uniforms.oldScale;
    float2 newUV    = in.uv * uniforms.newScale;

    // Gentle vertical lift inside the blur wave so the incoming glyphs feel fluid.
    oldUV.y += blurFactor * 2.5 * uniforms.texelSize.y;
    newUV.y -= blurFactor * 2.5 * uniforms.texelSize.y;

    float4 oldColor = sampleBlurred(oldTex, linearSampler, oldUV, blurStep);
    float4 newColor = sampleBlurred(newTex, linearSampler, newUV, blurStep);

    return mix(oldColor, newColor, morphMix);
}

// MARK: - Per glyph

/// One glyph of the old or the new text. Matches `MetalBlurText.Cell`.
struct MetalBlurGlyphCell {
    float2 uvMin;
    float2 uvMax;
    float2 center;    // Pixels from the canvas's top left corner.
    float2 halfSize;
    float  start;     // 0 for the first glyph to change, 1 for the last.
    float  isShared;  // The same glyph is there in the other text.
};

struct MetalBlurGlyphUniforms {
    float2 canvas;
    float2 texelSize;
    float  progress;
    float  window;    // Part of the whole change that a single glyph takes.
    float  isNew;
    float  scale;
};

struct GlyphVertexOut {
    float4 position [[position]];
    float2 uv;
    float2 uvMin   [[flat]];
    float2 uvMax   [[flat]];
    float2 blur    [[flat]];
    float  opacity [[flat]];
};

vertex GlyphVertexOut metalBlurGlyphVertex(
    uint                               vertexID   [[vertex_id]],
    uint                               instanceID [[instance_id]],
    const device MetalBlurGlyphCell*   cells      [[buffer(0)]],
    constant MetalBlurGlyphUniforms&   uniforms   [[buffer(1)]]
) {
    MetalBlurGlyphCell cell = cells[instanceID];

    float local = saturate((uniforms.progress - cell.start * (1.0 - uniforms.window)) / uniforms.window);
    bool  isNew = uniforms.isNew > 0.5;
    // How far the glyph is from resting in place: the old one leaves before the new one is there.
    float away  = isNew ? 1.0 - smoothstep(0.30, 1.0, local) : smoothstep(0.0, 0.62, local);
    float shown = 1.0 - away;

    if (cell.isShared > 0.5) {
        // Stays where it is and only takes the new color. The two halves add up to one glyph.
        away  = 0.0;
        shown = isNew ? smoothstep(0.0, 1.0, local) : 1.0 - smoothstep(0.0, 1.0, local);
    }

    float  radius = 2.6 * uniforms.scale;
    float  lift   = 4.0 * uniforms.scale * (isNew ? away : -away);
    float2 corner = float2((vertexID & 1) ? 1.0 : -1.0, (vertexID & 2) ? 1.0 : -1.0);
    // Room around the glyph for its own blur.
    float2 extent = corner * (cell.halfSize + ceil(radius) + 1.0);
    float2 pixel  = cell.center + float2(0.0, lift) + extent * (1.0 - 0.28 * away);

    GlyphVertexOut out;
    out.position = float4(
        pixel.x / uniforms.canvas.x * 2.0 - 1.0,
        1.0 - pixel.y / uniforms.canvas.y * 2.0,
        0.0,
        1.0
    );
    out.uv       = (cell.uvMin + cell.uvMax) * 0.5 + extent * uniforms.texelSize;
    out.uvMin    = cell.uvMin;
    out.uvMax    = cell.uvMax;
    out.blur     = uniforms.texelSize * (radius / 3.0 * away);
    out.opacity  = shown;
    return out;
}

fragment float4 metalBlurGlyphFragment(
    GlyphVertexOut                    in  [[stage_in]],
    texture2d<float, access::sample>  tex [[texture(0)]]
) {
    constexpr sampler linearSampler(
        mag_filter::linear,
        min_filter::linear,
        address::clamp_to_edge
    );
    constexpr float weights[7] = { 0.030, 0.105, 0.222, 0.286, 0.222, 0.105, 0.030 };

    if (in.opacity <= 0.0) {
        return float4(0.0);
    }
    if (in.blur.x <= 0.0) {
        bool isInside = all(in.uv >= in.uvMin) && all(in.uv <= in.uvMax);
        return isInside ? tex.sample(linearSampler, in.uv) * in.opacity : float4(0.0);
    }

    // Reads this glyph only: the ones next to it change at their own time.
    float4 sum = float4(0.0);
    for (int y = -3; y <= 3; ++y) {
        for (int x = -3; x <= 3; ++x) {
            float2 uv = in.uv + float2(x, y) * in.blur;
            if (all(uv >= in.uvMin) && all(uv <= in.uvMax)) {
                sum += tex.sample(linearSampler, uv) * (weights[x + 3] * weights[y + 3]);
            }
        }
    }
    return sum * in.opacity;
}
