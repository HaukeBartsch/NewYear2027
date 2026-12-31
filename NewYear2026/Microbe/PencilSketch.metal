//
//  PencilSketch.metal
//  NewYear2026
//
//  Turns a colour drawing into a coloured-pencil plate on old paper, for the
//  field album: wobbly graphite outlines, muted pigment laid down in strokes
//  that catch on the paper's tooth, hatching in the darker parts, and a
//  stained, foxed page that ages towards its outer edges.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hashS(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static float noiseS(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hashS(i), b = hashS(i + float2(1, 0)), c = hashS(i + float2(0, 1)), d = hashS(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbmS(float2 p) {
    float v = 0.0, amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        v += amplitude * noiseS(p);
        p *= 2.03;
        amplitude *= 0.5;
    }
    return v;
}

/// Brightness of the drawing at `p`, composited over white paper.
static float inkAt(SwiftUI::Layer layer, float2 p) {
    half4 s = layer.sample(p);
    float3 c = float3(s.rgb) + (1.0 - float(s.a));
    return dot(c, float3(0.30, 0.59, 0.11));
}

/// Coverage of the drawing at `p` (0 = bare paper).
static float coverAt(SwiftUI::Layer layer, float2 p) {
    return float(layer.sample(p).a);
}

/// - Parameters:
///   - size: page size in points.
///   - seed: varies the paper and strokes from page to page.
///   - spine: +1 if the spine is on the right (a left-hand page), −1 if on the left.
[[ stitchable ]] half4 pencilSketch(float2 position, SwiftUI::Layer layer, float2 size, float seed, float spine) {
    float2 uv = position / size;

    // Old paper: warm cream with fibres, foxing stains and a darker spine.
    float3 paper = float3(0.95, 0.92, 0.84);
    float stains = fbmS(position * 0.006 + seed * 13.0);
    paper *= 0.95 + 0.08 * stains;
    float foxing = smoothstep(0.72, 0.8, fbmS(position * 0.02 + seed * 7.0));
    paper = mix(paper, paper * float3(0.93, 0.85, 0.72), foxing * 0.5);
    float fibres = noiseS(float2(position.x * 0.9, position.y * 0.08) + seed);
    paper *= 0.985 + 0.03 * fibres;
    // Age the outer edges only: the spine edge stays clean, so the pages
    // meet at the stitched seam rather than in a smudged fold.
    float2 rim = abs(uv - 0.5) * 2.0;
    bool towardsSpine = spine > 0.0 ? uv.x > 0.5 : uv.x < 0.5;
    if (towardsSpine) { rim.x = 0.0; }
    paper = mix(paper, paper * float3(0.90, 0.84, 0.72), smoothstep(0.86, 1.0, max(rim.x, rim.y)) * 0.6);

    // The drawing.
    half4 s = layer.sample(position);
    float alpha = float(s.a);
    float3 colour = alpha > 0.001 ? float3(s.rgb) / alpha : float3(1.0);
    float lum = dot(colour, float3(0.30, 0.59, 0.11));
    // Coloured pencils are less saturated and can't reach full depth.
    float3 pigment = mix(float3(lum), colour, 0.85);
    pigment = mix(pigment, float3(1.0), 0.08);

    // Strokes: streaky noise along a slanted direction, plus the paper's tooth.
    float2 rotated = float2(position.x * 0.8 - position.y * 0.6, position.x * 0.6 + position.y * 0.8);
    float strokes = noiseS(float2(rotated.x * 0.55, rotated.y * 0.045) + seed * 3.0);
    float tooth = noiseS(position * 0.85 + seed * 5.0);
    float cover = clamp(alpha * (0.78 + 0.55 * (strokes - 0.5) + 0.35 * (tooth - 0.5)), 0.0, 1.0);
    float3 c = paper * mix(float3(1.0), pigment, cover);

    // Hatching in the darker areas.
    float darkness = (1.0 - lum) * alpha;
    float hatch = smoothstep(0.6, 0.95, fract((position.x + position.y) * 0.21 + strokes * 0.7));
    c *= 1.0 - 0.3 * darkness * hatch;

    // Form shading, as if each body were rounded and lit from the upper left.
    // Sample how much drawing surrounds this point: the gradient of that
    // coverage points inwards, so its opposite is the outward surface normal,
    // and the amount of surrounding coverage tells how far in from the rim we are.
    float2 inward = float2(0.0);
    float around = 0.0;
    for (int k = 0; k < 8; k++) {
        float a = float(k) * 0.785398 + 0.39;
        float2 d = float2(cos(a), sin(a));
        float near = coverAt(layer, position + d * 7.0);
        float far = coverAt(layer, position + d * 18.0);
        inward += d * (near + far);
        around += near + far;
    }
    around /= 16.0;
    float2 normal = length(inward) > 0.01 ? -normalize(inward) : float2(0.0);
    float2 light = normalize(float2(-1.0, -1.2));
    float facing = dot(normal, light);                    // +1 towards the light, −1 away
    float edgeBand = clamp(1.0 - around, 0.0, 1.0) * step(0.02, alpha);
    float shadow = edgeBand * clamp(0.35 - facing, 0.0, 1.35);
    float lit = edgeBand * clamp(facing, 0.0, 1.0);
    // Shadow side: graded tone plus cross-hatching that thickens towards the rim.
    float cross = smoothstep(0.55, 0.9, fract((position.x - position.y) * 0.19 + strokes * 0.6));
    float hatch2 = smoothstep(0.5, 0.9, fract((position.x + position.y) * 0.17 + tooth * 0.4));
    c *= 1.0 - shadow * (0.22 + 0.22 * cross + 0.12 * hatch2);
    // Lit side: the pencil lifts off, letting the paper shine through.
    c = mix(c, paper, lit * 0.35);
    // A soft cast shadow on the paper below and to the right of each body.
    float cast = coverAt(layer, position - float2(5.0, 7.0)) * (1.0 - alpha);
    c *= 1.0 - 0.12 * cast * (0.6 + 0.4 * strokes);

    // Graphite outlines from the drawing's edges, with a slight hand-drawn wobble.
    float2 wobble = (float2(noiseS(position * 0.05 + seed), noiseS(position * 0.05 + seed + 9.0)) - 0.5) * 1.8;
    float2 q = position + wobble;
    float gx = inkAt(layer, q + float2(1.4, 0)) - inkAt(layer, q - float2(1.4, 0));
    float gy = inkAt(layer, q + float2(0, 1.4)) - inkAt(layer, q - float2(0, 1.4));
    float edge = smoothstep(0.04, 0.28, length(float2(gx, gy)));
    float graphite = edge * (0.6 + 0.4 * tooth);
    c = mix(c, float3(0.20, 0.19, 0.18), graphite * 0.8);

    // A whisper of grain everywhere.
    c += (hashS(position + seed) - 0.5) * 0.025;
    return half4(half3(clamp(c, 0.0, 1.0)), 1.0h);
}
