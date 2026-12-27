//
//  Watercolor.metal
//  NewYear2026
//
//  SwiftUI layer shader that turns flat map renderings into a pencil drawing
//  washed with watercolours: pigment bleeding, wet edges, blotchy pigment
//  density, granulation, paper texture, graphite hatching in shadows and
//  pencil contours along colour edges.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amplitude * valueNoise(p);
        p *= 2.03;
        amplitude *= 0.5;
    }
    return value;
}

static float3 unpremultiply(half4 c) {
    return c.a > 0.001h ? float3(c.rgb) / float(c.a) : float3(0.0);
}

static float luma(float3 c) {
    return dot(c, float3(0.299, 0.587, 0.114));
}

[[ stitchable ]] half4 watercolor(float2 position, SwiftUI::Layer layer, float time, float strength) {
    // Pigment bleeding: wobble the sample position with low-frequency noise.
    float2 wobble = float2(fbm(position * 0.035 + 3.1), fbm(position * 0.035 + 17.7)) - 0.5;
    float2 p = position + wobble * 5.0 * strength;
    half4 base = layer.sample(p);
    if (base.a < 0.002h) {
        return base;
    }
    float3 c = unpremultiply(base);

    // Wet edges: pigment pools where the colour changes.
    float r = 2.5;
    float3 right = unpremultiply(layer.sample(p + float2(r, 0.0)));
    float3 left = unpremultiply(layer.sample(p - float2(r, 0.0)));
    float3 down = unpremultiply(layer.sample(p + float2(0.0, r)));
    float3 up = unpremultiply(layer.sample(p - float2(0.0, r)));
    float edge = length(right - left) + length(down - up);
    c *= 1.0 - clamp(edge * 0.45, 0.0, 0.35) * strength;

    // Uneven pigment density (slowly drying washes) and granulation.
    float blotch = fbm(position * 0.012 + float2(7.0, time * 0.01));
    c *= mix(1.0, 0.86 + 0.28 * blotch, strength);
    float grain = valueNoise(position * 0.7);
    c *= mix(1.0, 0.94 + 0.08 * grain, strength);

    // Cold-pressed paper texture with faint fibres.
    float fibres = smoothstep(0.6, 0.9, valueNoise(float2(position.x * 0.05, position.y * 1.2)));
    float paper = 0.95 + 0.05 * fbm(position * 0.5) - 0.03 * fibres;
    c *= mix(1.0, paper, strength);

    // Pencil: hatching in the shadows, cross-hatching in deep shadow.
    float L = luma(c);
    float jitter = valueNoise(position * 0.15) * 2.0;
    float hatchA = abs(fract((position.x + position.y + jitter) / 6.0) - 0.5);
    float hatchB = abs(fract((position.x - position.y + jitter) / 7.0) - 0.5);
    float shade = smoothstep(0.55, 0.25, L);
    float deep = smoothstep(0.35, 0.15, L);
    float hatch = (1.0 - smoothstep(0.04, 0.12, hatchA)) * shade + (1.0 - smoothstep(0.04, 0.12, hatchB)) * deep;
    float3 graphite = float3(0.22, 0.21, 0.20);
    c = mix(c, graphite, clamp(hatch * 0.22 * strength, 0.0, 0.4));

    // Graphite contours along strong luminance edges, with a sketchy, broken line.
    float gx = luma(right) - luma(left);
    float gy = luma(down) - luma(up);
    float contour = smoothstep(0.12, 0.4, sqrt(gx * gx + gy * gy)) * (0.6 + 0.4 * valueNoise(position * 0.3));
    c = mix(c, graphite, contour * 0.55 * strength);

    return half4(half3(clamp(c, 0.0, 1.0)) * base.a, base.a);
}
