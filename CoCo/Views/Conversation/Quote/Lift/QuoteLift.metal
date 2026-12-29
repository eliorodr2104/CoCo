#include <metal_stdlib>
using namespace metal;

struct QuoteLiftWord {
    float4 page;
    float4 card;
    float  start;
    float  flies;
};

struct QuoteLiftUniforms {
    float4 canvas;
    float4 page;
    float4 card;
    float  progress;
    float  window;
};

struct QuoteLiftVertex {
    float4 position [[position]];
    float2 pageUV;
    float2 cardUV;
    float  pageShare;
    float  cardShare;
};

/// Each word is a quad that comes off the page first, and only then goes to its place in the card. One that
/// does not fly is gone from the page before it is in the card.
vertex QuoteLiftVertex quoteLiftVertex(
    uint                         vertexID   [[vertex_id]],
    uint                         instanceID [[instance_id]],
    constant QuoteLiftWord*      words      [[buffer(0)]],
    constant QuoteLiftUniforms&  uniforms   [[buffer(1)]]
) {
    const QuoteLiftWord word   = words[instanceID];
    const float2        corner = float2(vertexID & 1, vertexID >> 1);
    const float2        page   = word.page.xy + corner * word.page.zw;
    const float2        card   = word.card.xy + corner * word.card.zw;

    const float time = saturate((uniforms.progress - word.start) / uniforms.window);
    // Most of the way early on, so the glass opening around the words does not get to the card before them.
    const float pace = 1.0 - pow(1.0 - time, 1.7);
    const float way  = pace * pace * pace * (pace * (pace * 6.0 - 15.0) + 10.0);
    float2 position  = mix(page, uniforms.card.xy + card, word.flies > 0.5 ? way : step(0.5, time));
    // Off the page before anything else moves, and down on the card as it gets there.
    position.y -= 4.0 * sin(M_PI_F * pow(time, 0.7));

    QuoteLiftVertex out;
    out.position = float4((position - uniforms.canvas.xy) / uniforms.canvas.zw * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    out.pageUV   = (page - uniforms.page.xy) / uniforms.page.zw;
    out.cardUV   = card / uniforms.card.zw;
    if (word.flies > 0.5) {
        out.cardShare = smoothstep(0.35, 0.95, way);
        out.pageShare = 1.0 - out.cardShare;
    } else {
        out.cardShare = smoothstep(0.6, 1.0, time);
        out.pageShare = 1.0 - smoothstep(0.0, 0.35, time);
    }
    return out;
}

/// One text at any time: what the page's loses the card's gains, on the same quad.
fragment float4 quoteLiftFragment(
    QuoteLiftVertex                   in        [[stage_in]],
    texture2d<float, access::sample>  pageText  [[texture(0)]],
    texture2d<float, access::sample>  cardText  [[texture(1)]]
) {
    constexpr sampler pixels(filter::linear, address::clamp_to_zero);
    return pageText.sample(pixels, in.pageUV) * in.pageShare + cardText.sample(pixels, in.cardUV) * in.cardShare;
}
