//
//  Microscope.metal
//  NewYear2026
//
//  SwiftUI layer shader that makes the Microbe Dive look like a real
//  bright-field microscope image:
//  • granular texture inside organisms (cytoplasm, shells), clear water outside
//  • bright "phase" halos along the edges of everything in focus
//  • chromatic aberration growing towards the rim of the field of view
//  • uneven illumination and slide thickness that move with the slide
//  • tiny particles jiggling with Brownian motion, and camera sensor grain
//
//  Noise that is tied to the slide is periodic over the world size, so it
//  wraps seamlessly on the torus.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hashP(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

/// Value noise whose lattice repeats every `period` units.
static float periodicNoise(float2 p, float period) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 i0 = fmod(fmod(i, period) + period, period);
    float2 i1 = fmod(i0 + 1.0, period);
    float a = hashP(i0);
    float b = hashP(float2(i1.x, i0.y));
    float c = hashP(float2(i0.x, i1.y));
    float d = hashP(i1);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

/// Fractal noise over a periodic domain: `p` is in lattice units, `period` the repeat.
static float periodicFbm(float2 p, float period, int octaves = 4) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < octaves; i++) {
        value += amplitude * periodicNoise(p, period);
        p *= 2.0;
        period *= 2.0;
        amplitude *= 0.5;
    }
    // Scale fewer octaves to the same range as four (0…0.9375).
    return value * (0.9375 / (1.0 - amplitude * 2.0));
}

static float3 unpremultiply(half4 c) {
    return c.a > 0.001h ? float3(c.rgb) / float(c.a) : float3(0.0);
}

/// - Parameters:
///   - size: size of the view in points.
///   - origin: world coordinate of the view's top-left corner (moves with the slide).
///   - worldSize: width (= height) of the periodic world.
///   - water: colour of the clear water, so organisms can be told apart from it.
///   - time: seconds, for grain and Brownian motion.
[[ stitchable ]] half4 microscopeOptics(float2 position, SwiftUI::Layer layer, float2 size, float2 origin,
                                        float worldSize, half4 water, float time) {
    float2 centre = size * 0.5;
    float2 d = position - centre;
    float fieldRadius = min(size.x, size.y) * 0.62;
    float rn = length(d) / fieldRadius;
    float2 dir = length(d) > 0.5 ? d / length(d) : float2(0.0);
    // Outside the eyepiece everything is black anyway; skip the optics there so
    // samples beyond the view's edge can't leak colour in.
    if (rn > 1.0) {
        return half4(0.0h, 0.0h, 0.0h, 1.0h);
    }

    // Chromatic aberration: red and blue focus at slightly different radii.
    float ca = 3.0 * rn * rn;
    half4 base = layer.sample(position);
    float3 c = unpremultiply(base);
    c.r = unpremultiply(layer.sample(position + dir * ca)).r;
    c.b = unpremultiply(layer.sample(position - dir * ca)).b;

    // Phase halos: a gentle unsharp mask leaves bright rims around dark edges.
    // Four diagonal samples (each 4 points away) are enough for the soft halo.
    float3 blur = unpremultiply(layer.sample(position + float2(2.83, 2.83)))
                + unpremultiply(layer.sample(position + float2(-2.83, 2.83)))
                + unpremultiply(layer.sample(position + float2(2.83, -2.83)))
                + unpremultiply(layer.sample(position + float2(-2.83, -2.83)));
    blur /= 4.0;
    c += (c - blur) * 0.55;

    // Slide coordinates, wrapped into one period.
    float2 world = fmod(fmod(position + origin, worldSize) + worldSize, worldSize);

    // Inside organisms (anything that differs from the clear water) add a
    // fine granular texture, like cytoplasm or a mineral shell.
    float3 clear = float3(water.rgb);
    float organism = smoothstep(0.04, 0.14, distance(unpremultiply(base), clear));
    float granules = periodicFbm(world * (240.0 / worldSize), 240.0);
    c *= 1.0 + organism * (granules - 0.5) * 0.22;

    // The water itself is not perfectly even: slow variations in thickness and
    // tint that move with the slide.
    // Two octaves: finer detail would be invisible in such slow variations.
    float thickness = periodicFbm(world * (12.0 / worldSize), 12.0, 2);
    float tint = periodicFbm(world * (6.0 / worldSize) + 5.0, 6.0, 2);
    c *= 0.92 + 0.14 * thickness;
    c = mix(c, c * float3(1.03, 1.0, 0.95), (tint - 0.5) * (1.0 - organism));

    // Tiny particles dancing with Brownian motion.
    float2 cell = floor(world / 7.0);
    float seed = hashP(cell + 0.37);
    if (seed > 0.985) {
        float2 jiggle = float2(sin(time * 7.0 + seed * 60.0), cos(time * 6.0 + seed * 90.0)) * 1.5;
        float2 speck = (cell + 0.5) * 7.0 + jiggle;
        float2 delta = world - speck;
        float dist = length(delta - worldSize * round(delta / worldSize));
        c *= 1.0 - 0.35 * (1.0 - smoothstep(0.6, 1.4, dist));
    }

    // Uneven illumination: brighter in the middle of the field.
    c *= 1.05 - 0.16 * rn * rn;

    // Out-of-focus dust on the eyepiece stays fixed on screen.
    float dust = smoothstep(0.80, 0.9, periodicNoise(position * 0.015 + 11.0, 4096.0));
    c *= 1.0 - 0.07 * dust;

    // Sensor grain.
    float grain = hashP(position + fract(time * 13.0) * 97.0) - 0.5;
    c += grain * 0.03;

    return half4(half3(clamp(c, 0.0, 1.0)) * base.a, base.a);
}
