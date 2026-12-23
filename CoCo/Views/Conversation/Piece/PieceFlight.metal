#include <metal_stdlib>
using namespace metal;

struct PieceUniforms {
    float4 canvas;
    float4 card;
    float4 slot;
    float4 light;
    float2 velocity;
    float2 press;
    float  progress;
    float  lift;
    float  radius;
    float  closeness;
    float  pressure;
    float  blur;
    float  wave;
};

struct PieceVertex {
    float4 position [[position]];
    float2 uv;
    float  way;
    float  isShadow [[flat]];
};

constant uint  columns = 24;
constant uint  rows    = 16;
constant float shadowReach = 26.0;

/// The picture is a sheet. Pressed, it gives in towards the finger; carried, its ends trail behind the middle;
/// drawn in, the end nearest its place goes first and the sheet narrows through the glass after it. The first
/// instance is its shadow.
vertex PieceVertex pieceVertex(
    uint                      vertexID   [[vertex_id]],
    uint                      instanceID [[instance_id]],
    constant PieceUniforms&   uniforms   [[buffer(0)]]
) {
    const uint   cell   = vertexID / 6;
    const uint   corner = vertexID % 6;
    const float2 step   = float2(corner == 1 || corner == 3 || corner == 4, corner == 2 || corner == 4 || corner == 5);
    float2       uv     = (float2(cell % columns, cell / columns) + step) / float2(columns, rows);

    const bool   isShadow = instanceID == 0;
    const float2 cardSize = uniforms.card.zw;
    if (isShadow) {
        uv = (uv * (cardSize + 2.0 * shadowReach) - shadowReach) / cardSize;
    }

    float2 position = uniforms.card.xy + uv * cardSize;

    // The harder it is pressed, the more of it is drawn in, and what is near the finger first.
    const float2 finger = uniforms.card.xy + uniforms.press * cardSize;
    const float2 inward = finger - position;
    const float  force  = uniforms.pressure * uniforms.pressure;
    position += inward * force * (0.05 + 0.2 * exp(-dot(inward, inward) / (2.0 * 130.0 * 130.0)));

    // It bends across the way it goes: the ends follow the middle.
    const float2 away = (uv - 0.5) * 2.0;
    const float2 drag = clamp(uniforms.velocity * 0.014, -22.0, 22.0);
    position -= drag * away.yx * away.yx * 0.6 * uniforms.lift;
    // Off the page, towards the eye.
    position += away * 3.0 * uniforms.lift * (1.0 - uniforms.progress);

    const float2 target  = uniforms.slot.xy + uv * uniforms.slot.zw;
    const float2 centre  = uniforms.card.xy + 0.5 * cardSize;
    const float2 mouth   = uniforms.slot.xy + 0.5 * uniforms.slot.zw;
    const bool   isBelow = mouth.y >= centre.y;
    const float  late    = isBelow ? 1.0 - uv.y : uv.y;
    // Drawn out by no more than a few points, however far it goes: words that stretch are no words.
    const float  lag     = clamp(26.0 / max(abs(mouth.y - centre.y), 1.0), 0.03, 0.26);
    const float  time    = saturate((uniforms.progress - lag * saturate(late)) / (1.0 - lag));
    const float  way     = time * time * (3.0 - 2.0 * time);
    const float  across  = 1.0 - pow(1.0 - time, 2.2);
    float2 drawn = float2(mix(position.x, target.x, across), mix(position.y, target.y, way));
    // The neck: narrowest half way through.
    drawn.x = mix(drawn.x, mix(centre.x, mouth.x, way), 0.2 * sin(M_PI_F * time));

    PieceVertex out;
    out.position = float4((drawn - uniforms.canvas.xy) / uniforms.canvas.zw * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    if (isShadow) out.position.y -= 14.0 * uniforms.lift / uniforms.canvas.w;
    out.uv       = uv;
    out.way      = way;
    out.isShadow = isShadow ? 1.0 : 0.0;
    return out;
}

static float roundedBox(float2 point, float2 size, float radius) {
    const float2 q = abs(point - 0.5 * size) - 0.5 * size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// The picture out of focus: its smaller copies, softened once more so their pixels never show.
static float4 focused(texture2d<float, access::sample> picture, float2 uv, float blur) {
    constexpr sampler pixels(filter::linear, mip_filter::linear, address::clamp_to_edge);
    if (blur < 0.01) return picture.sample(pixels, uv, level(0.0));

    const float  depth = 4.2 * sqrt(blur);
    const float2 reach = exp2(depth) * 0.85 / float2(picture.get_width(), picture.get_height());
    float4 sum = picture.sample(pixels, uv, level(depth)) * 0.25;
    for (int index = 0; index < 8; index++) {
        const float angle = float(index) * M_PI_F * 0.25;
        sum += picture.sample(pixels, uv + float2(cos(angle), sin(angle)) * reach, level(depth)) * 0.09375;
    }
    return sum;
}

fragment float4 pieceFragment(
    PieceVertex                       in        [[stage_in]],
    constant PieceUniforms&           uniforms  [[buffer(0)]],
    texture2d<float, access::sample>  picture   [[texture(0)]]
) {
    const float2 size     = uniforms.card.zw;
    const float2 point    = in.uv * size;
    const float  distance = roundedBox(point, size, uniforms.radius);
    // It goes out inside the glass, where its block is by then.
    const float  left     = 1.0 - smoothstep(0.8, 1.0, in.way);

    if (in.isShadow > 0.5) {
        const float shade = 0.2 * uniforms.lift * exp(-pow(max(distance, 0.0) / 13.0, 1.6)) * left * (1.0 - in.way);
        return float4(0.0, 0.0, 0.0, shade * smoothstep(-2.0, 2.0, distance));
    }

    const float inside = 1.0 - smoothstep(-0.75, 0.75, distance);

    // The wave runs out from where the finger was, and bends what it passes.
    const float2 out_   = point - uniforms.press * size;
    const float  reach  = length(max(uniforms.press, 1.0 - uniforms.press) * size) + 40.0;
    const float  run    = 1.0 - pow(1.0 - uniforms.wave, 1.8);
    const float  behind = (length(out_) - run * reach) / 20.0;
    const float  crest  = exp(-behind * behind) * (1.0 - uniforms.wave) * step(uniforms.wave, 0.999);
    const float2 bend   = normalize(out_ + 0.001) * crest * behind * 11.0 / size;

    // A line that lands in a taller row grows ground around its words, not taller words.
    const float  taller = max(mix(1.0, uniforms.slot.w / max(size.y, 1.0), in.way), 1.0);
    const float2 place  = float2(in.uv.x, (in.uv.y - 0.5) * taller + 0.5) - bend;
    const float4 sample = focused(picture, place, uniforms.blur);
    float3 color = sample.rgb;

    // The edge catches the light, more so near the glass, and the light runs through it as it goes in.
    const float edge  = exp(-abs(distance) / 1.1) * uniforms.lift * (0.35 + 0.65 * uniforms.closeness);
    const float front = exp(-pow((in.way - 0.45) * 4.5, 2.0)) * step(0.001, uniforms.progress);
    // Pressed, a ring closes on the finger as the force goes up.
    const float closing = (length(out_) - (1.0 - uniforms.pressure) * reach) / 24.0;
    const float grip    = exp(-closing * closing) * uniforms.pressure * 0.22;
    color += uniforms.light.rgb * (0.85 * edge + 0.1 * front + 0.4 * crest + grip);

    const float alpha = max(sample.a, saturate(edge)) * inside * left;
    return float4(min(color, 1.0) * alpha, alpha);
}
