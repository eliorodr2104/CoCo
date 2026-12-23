#include <metal_stdlib>
using namespace metal;

struct NeonUniforms {
    float4 head;
    float4 tail;
    float2 size;
    float  room;
    float  radius;
    float  progress;
};

struct NeonVertex {
    float4 position [[position]];
    float2 point;
};

vertex NeonVertex neonEdgeVertex(uint vertexID [[vertex_id]], constant NeonUniforms& uniforms [[buffer(0)]]) {
    const float2 corner = float2(vertexID & 1, vertexID >> 1);
    NeonVertex out;
    out.position = float4(corner * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    out.point    = corner * uniforms.size;
    return out;
}

/// How far along the outline the nearest point of it is, from 0 at the middle of its leading side, clockwise.
static float along(float2 point, float2 size) {
    const float2 p     = clamp(point, 0.0, size);
    const float  total = 2.0 * (size.x + size.y);
    const float4 away  = float4(p.x, p.y, size.x - p.x, size.y - p.y);
    const float  least = min(min(away.x, away.y), min(away.z, away.w));
    float way;
    if (least == away.x)      way = size.y - p.y;
    else if (least == away.y) way = size.y + p.x;
    else if (least == away.z) way = size.y + size.x + p.y;
    else                      way = 2.0 * size.y + size.x + (size.x - p.x);
    return fract((way - 0.5 * size.y) / total + 1.0);
}

/// Two lights leave the leading side, one each way, and meet across from it. Behind them the outline stays lit
/// and goes out at the end.
fragment float4 neonEdgeFragment(NeonVertex in [[stage_in]], constant NeonUniforms& uniforms [[buffer(0)]]) {
    const float2 size  = uniforms.size - 2.0 * uniforms.room;
    const float2 point = in.point - uniforms.room;
    const float2 q     = abs(point - 0.5 * size) - 0.5 * size + uniforms.radius;
    const float  away  = abs(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uniforms.radius);

    const float way    = along(point, size);
    const float half_  = 2.0 * min(way, 1.0 - way);
    const float reach  = 1.12 * (1.0 - pow(1.0 - saturate(uniforms.progress / 0.72), 2.2));
    const float behind = reach - half_;
    const float lit    = smoothstep(0.0, 0.05, behind) * exp(-2.2 * max(behind, 0.0));
    const float head   = exp(-pow(behind / 0.05, 2.0));
    const float out    = 1.0 - smoothstep(0.6, 1.0, uniforms.progress);

    const float core   = exp(-pow(away / 1.0, 2.0));
    const float bloom  = 0.42 * exp(-away / 5.0) + 0.16 * exp(-away / 13.0);
    const float power  = (lit * (0.9 * core + bloom) + head * (core + 1.5 * bloom)) * out;
    const float3 color = mix(uniforms.tail.rgb, uniforms.head.rgb, saturate(head + exp(-4.0 * max(behind, 0.0))));
    // The bloom fades over the whole room, so that the canvas has no edge of its own.
    const float2 rim   = min(in.point, uniforms.size - in.point);
    const float alpha  = saturate(power) * smoothstep(0.0, 0.85 * uniforms.room, min(rim.x, rim.y));
    return float4(saturate(color + 0.35 * head * core) * alpha, alpha);
}
