// CardHolographicShaders.metal
// Metal holographic shine for the fullscreen card viewer only.
// SwiftUI stitchable shaders: never used in grids or list cells.
//   ptlHolographicPattern  colorEffect  procedural pattern per variant
//   ptlHolographicFoilMask colorEffect  iridescence through the real
//                                       Malie foil layer (alpha mask)
//   ptlEtchRelief          layerEffect  tilt-lit relief from the real
//                                       Malie etching layer
// Uniforms: tilt is normalized (-1...1, x = around Y, y = around X),
// intensity is the peak overlay opacity, quality 1 = full sparkle
// density, 0 = reduced (low power / thermal cap). Sparkle is a
// deterministic cell hash: same card, same stars, every frame.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float ptlHash(float2 cell) {
    return fract(sin(dot(cell, float2(127.1, 311.7))) * 43758.5453);
}

// Cosine palette in the Studio pulito iridescence family
// (cyan -> violet -> magenta -> amber -> mint), phase driven by
// position + tilt so the hue travels as the card moves.
static float3 ptlIridescence(float phase) {
    float3 a = float3(0.62, 0.62, 0.68);
    float3 b = float3(0.38, 0.38, 0.34);
    float3 c = float3(1.0, 1.0, 1.0);
    float3 d = float3(0.58, 0.72, 0.88);
    return a + b * cos(6.28318 * (c * phase + d));
}

// Smooth rounded-box mask in normalized card space (SDF based).
static float ptlRoundedBox(float2 uv, float2 center, float2 halfSize, float radius, float aspect) {
    float2 p = float2((uv.x - center.x) * aspect, uv.y - center.y);
    float2 q = abs(p) - float2(halfSize.x * aspect, halfSize.y) + radius;
    float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    return smoothstep(0.004, -0.004, dist);
}

// Approximate artwork window, matching the legacy procedural mask.
static float ptlArtworkMask(float2 uv, float aspect) {
    return ptlRoundedBox(uv, float2(0.5, 0.32), float2(0.42, 0.21), 0.03, aspect);
}

// Deterministic sparkle: one jittered glint per cell, twinkle phase
// from the cell hash plus tilt/time so glints answer the light.
static float ptlSparkle(float2 uv, float aspect, float density, float phase) {
    float2 p = float2(uv.x * aspect, uv.y) * density;
    float2 cell = floor(p);
    float2 local = fract(p);
    float seed = ptlHash(cell);
    float2 glint = float2(ptlHash(cell + 17.0), ptlHash(cell + 43.0)) * 0.7 + 0.15;
    float dist = length(local - glint);
    float core = smoothstep(0.10, 0.0, dist);
    float twinkle = pow(0.5 + 0.5 * sin(phase * 6.28318 + seed * 39.0), 6.0);
    return core * twinkle * step(0.55, seed);
}

// Voronoi F2-F1 edge for cracked-ice shards.
static float ptlVoronoiEdge(float2 uv, float aspect, float scale) {
    float2 p = float2(uv.x * aspect, uv.y) * scale;
    float2 cell = floor(p);
    float2 local = fract(p);
    float f1 = 8.0;
    float f2 = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 neighbor = float2(float(i), float(j));
            float2 point = float2(
                ptlHash(cell + neighbor),
                ptlHash(cell + neighbor + 71.0)
            );
            float dist = length(neighbor + point - local);
            if (dist < f1) {
                f2 = f1;
                f1 = dist;
            } else if (dist < f2) {
                f2 = dist;
            }
        }
    }
    return smoothstep(0.06, 0.0, f2 - f1);
}

// Poké Ball / Master Ball repeating motif: ring, band and hub.
static float ptlBallPattern(float2 uv, float aspect) {
    float diameter = aspect / 5.0;
    float2 p = float2(uv.x * aspect, uv.y);
    float row = floor(p.y / (diameter * 0.92));
    p.x += fmod(row, 2.0) * diameter * 0.5;
    float2 cell = float2(
        fmod(p.x, diameter) - diameter * 0.5,
        fmod(p.y, diameter * 0.92) - diameter * 0.46
    );
    float radius = length(cell);
    float ring = smoothstep(0.006, 0.002, abs(radius - diameter * 0.48));
    float band = smoothstep(0.004, 0.001, abs(cell.y)) * step(radius, diameter * 0.48);
    float hub = smoothstep(diameter * 0.10, diameter * 0.06, radius);
    return max(ring, max(band, hub));
}

// Stamp seal: double ring in the lower-right, as the legacy layer.
static float ptlStampSeal(float2 uv, float aspect) {
    float2 p = float2((uv.x - 0.78) * aspect, uv.y - 0.62);
    float radius = length(p);
    float outer = smoothstep(0.005, 0.002, abs(radius - 0.12));
    float inner = smoothstep(0.004, 0.001, abs(radius - 0.095));
    float disc = smoothstep(0.05, 0.02, radius) * 0.6;
    return max(outer, max(inner, disc));
}

// Pattern indices mirror CardShinePattern.shaderIndex in Swift.
// Returns mask in x and extra detail (lines/stars) in y.
static float2 ptlPattern(float pattern, float2 uv, float aspect, float quality, float phase) {
    float density = quality > 0.5 ? 46.0 : 26.0;
    if (pattern < 1.5) {           // subtleSheen
        return float2(1.0, 0.0);
    } else if (pattern < 2.5) {    // reverseFrame
        return float2(1.0 - ptlArtworkMask(uv, aspect), 0.0);
    } else if (pattern < 3.5) {    // holoArtwork
        return float2(ptlArtworkMask(uv, aspect), 0.0);
    } else if (pattern < 4.5) {    // cosmos
        float mask = ptlArtworkMask(uv, aspect);
        return float2(mask, ptlSparkle(uv, aspect, density * 0.8, phase) * mask);
    } else if (pattern < 5.5) {    // crackedIce
        return float2(1.0, ptlVoronoiEdge(uv, aspect, 7.0));
    } else if (pattern < 7.5) {    // pokeBall / masterBall
        return float2(ptlBallPattern(uv, aspect), 0.0);
    } else if (pattern < 8.5) {    // stampSeal
        return float2(ptlStampSeal(uv, aspect), 0.0);
    }                              // etchedFullArt
    float lines = 0.5 + 0.5 * sin((uv.x * aspect + uv.y) * 220.0);
    return float2(1.0, lines * 0.35);
}

// Shared holographic lighting: hue travels with tilt, a soft light
// band sweeps across, sparkle answers the same phase.
static half4 ptlHolographic(float2 uv, float aspect, float2 tilt, float intensity,
                            float mask, float detail, float time, float quality) {
    float bandCenter = tilt.x * 0.42 + tilt.y * 0.18;
    float along = dot(uv - 0.5, normalize(float2(0.82, 0.57)));
    float band = exp(-pow(along - bandCenter, 2.0) / 0.045);
    float phase = dot(uv, float2(1.35, 0.85)) + tilt.x * 0.85 - tilt.y * 0.45 + time * 0.02;
    float3 rgb = ptlIridescence(phase);
    float density = quality > 0.5 ? 46.0 : 26.0;
    float sparkle = ptlSparkle(uv, aspect, density, phase + time * 0.05);
    float light = 0.38 + 0.72 * band + detail * 0.55;
    float alpha = clamp(mask * intensity * (light + sparkle * 0.8), 0.0, 1.0);
    float3 lit = rgb * light + sparkle * 0.9 + detail * 0.35;
    return half4(half3(lit * alpha), half(alpha));
}

[[ stitchable ]]
half4 ptlHolographicPattern(float2 position, half4 color, float4 bounds, float2 tilt,
                            float intensity, float pattern, float time, float quality) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, float2(1.0));
    float aspect = bounds.z / max(bounds.w, 1.0);
    float phase = tilt.x * 0.85 - tilt.y * 0.45 + time * 0.02;
    float2 shape = ptlPattern(pattern, uv, aspect, quality, phase);
    return ptlHolographic(uv, aspect, tilt, intensity, shape.x, shape.y, time, quality);
}

// The view under this effect is the Malie foil layer through
// luminanceToAlpha, so color.a is the real foil mask.
[[ stitchable ]]
half4 ptlHolographicFoilMask(float2 position, half4 color, float4 bounds, float2 tilt,
                             float intensity, float time, float quality) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, float2(1.0));
    float aspect = bounds.z / max(bounds.w, 1.0);
    return ptlHolographic(uv, aspect, tilt, intensity, float(color.a), 0.0, time, quality);
}

// Etching relief: neighbour samples give a pseudo-normal, lit from
// the tilt direction so etched lines catch light as the card moves.
[[ stitchable ]]
half4 ptlEtchRelief(float2 position, SwiftUI::Layer layer,
                    float2 tilt, float intensity, float materialContrast) {
    half4 center = layer.sample(position);
    if (center.a <= 0.001h) {
        return center;
    }
    float step = 1.5;
    float lumC = dot(float3(center.rgb), float3(0.333));
    float lumX = dot(float3(layer.sample(position + float2(step, 0.0)).rgb), float3(0.333));
    float lumY = dot(float3(layer.sample(position + float2(0.0, step)).rgb), float3(0.333));
    float2 gradient = float2(lumX - lumC, lumY - lumC);
    float2 lightDir = normalize(float2(0.6, -0.8) + tilt * 1.4);
    // A height/normal texture modulates reflected light, it is not an
    // extra print on the artwork. Neutral grey has no soft-light effect.
    float relief = clamp(dot(gradient, lightDir) * 1.6 * intensity, -0.36, 0.36);
    // A restrained fixed component retains the engraved Ball motif at rest.
    float structure = (lumC - 0.5) * materialContrast;
    float neutral = clamp(0.5 + relief + structure, 0.0, 1.0) * float(center.a);
    return half4(half3(neutral), center.a);
}

// Studio B: a broad fixed light for paper and a separate, tighter reflection
// on the verified foil. Position is in card space, so grain stays on the stock.
[[ stitchable ]]
half4 ptlSatinStock(float2 position, half4 color, float4 bounds, float2 tilt) {
    if (color.a <= 0.001h) return color;
    float2 uv = (position - bounds.xy) / max(bounds.zw, float2(1.0));
    float ramp = dot(uv - 0.5, float2(0.48, 0.66));
    float aim = tilt.x * 0.19 - tilt.y * 0.13;
    float width = ramp - aim + 0.12;
    float silk = exp(-width * width / 0.25);
    float2 cell = floor((position - bounds.xy) * 1.7);
    float grain = fract(sin(dot(cell, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
    float illumination = 0.92 + 0.078 * silk + 0.032 * tilt.x - 0.024 * tilt.y;
    float3 rgb = float3(color.rgb) * (illumination + grain * 0.036);
    rgb += silk * float(color.a) * float3(0.010, 0.009, 0.007);
    return half4(half3(clamp(rgb, 0.0, float(color.a))), color.a);
}

[[ stitchable ]]
half4 ptlSatinFoilMask(float2 position, half4 color, float4 bounds, float2 tilt, float intensity) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, float2(1.0));
    float along = dot(uv - 0.5, float2(0.74, 0.67));
    float travel = along - tilt.x * 0.49 + tilt.y * 0.23;
    float sheen = exp(-travel * travel / 0.10);
    // The aligned artwork supplies its own gold or silver tint. This light
    // stays warm-neutral; mask alpha alone determines where it can appear.
    float alpha = min(float(color.a) * intensity * (0.18 + 0.77 * sheen), 1.0);
    return half4(half3(float3(1.0, 0.95, 0.83) * alpha), half(alpha));
}

// PTL's own light-response model. The exact printing whiteplate supplies
// the spatial mask; only the reflected light varies with viewing angle.
// No time uniform, no neighbouring samples and no synthetic card markings.
[[ stitchable ]]
half4 ptlLiveFoilMask(float2 position, half4 color, float4 bounds, float2 tilt, float intensity, float mode) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, float2(1.0));
    float sweep = dot(uv - 0.5, float2(0.78, 0.63)) - tilt.x * 0.48 + tilt.y * 0.31;
    float broad = exp(-sweep * sweep * 13.0);
    float narrow = exp(-sweep * sweep * 95.0);
    float3 light = float3(1.0, 0.97, 0.92);
    float strength = 0.08 + 0.30 * broad + 0.11 * narrow;
    float phase = 7.0 * sweep + 2.4 * tilt.x - 1.7 * tilt.y;
    float3 spectrum = 0.66 + 0.34 * cos(phase + float3(0.0, 2.0944, 4.1888));
    float reflectance = float(color.a);
    // FlatSilver and standard holo have no etch to make the finish visible
    // at rest. The whiteplate itself contains the real printed pattern.
    // Suppress its dark stock floor and give it a material-specific light
    // budget instead of the legacy procedural shine's low resting opacity.
    if (mode == 0.0) {
        reflectance = clamp((reflectance - 0.08) / 0.92, 0.0, 1.0);
        intensity = max(intensity, 0.76);
        light = float3(0.94, 0.97, 1.0);
        strength = 0.24 + 0.34 * broad + 0.18 * narrow;
    } else if (mode == 1.0) {
        reflectance = clamp((reflectance - 0.08) / 0.92, 0.0, 1.0);
        intensity = max(intensity, 0.72);
        // Directional diffraction with broad vertical colour bands.
        // Artwork coverage still comes exclusively from the whiteplate.
        float diffraction = uv.x * 8.5 + tilt.x * 3.2 - tilt.y * 1.5;
        float3 rainbow = 0.52 + 0.48 * cos(diffraction + float3(0.0, 2.0944, 4.1888));
        light = mix(float3(1.0), rainbow, 0.72);
        strength = 0.22 + 0.43 * broad + 0.12 * narrow;
    } else if (mode == 2.0) {
        light = mix(light, spectrum, 0.79);
        strength = 0.13 + 0.44 * broad + 0.08 * narrow;
    } else if (mode == 3.0) {
        light = mix(light, spectrum, 0.28);
        strength = 0.10 + 0.30 * broad + 0.13 * narrow;
    } else if (mode == 4.0) {
        // Directional pillar response to the viewing angle.
        float column = dot(uv - 0.5, float2(0.98, 0.18)) - tilt.x * 0.56;
        strength = 0.08 + 0.44 * exp(-column * column * 23.0);
        light = mix(light, spectrum, 0.48);
    }
    if (mode == 5.0) {
        // Classic collection: the verified gold stock and engraved art
        // supply the pattern; only the warm metallic light changes.
        reflectance = clamp((reflectance - 0.08) / 0.92, 0.0, 1.0);
        intensity = max(intensity, 0.66);
        light = mix(float3(1.0, 0.89, 0.64), spectrum, 0.30);
        strength = 0.20 + 0.43 * broad + 0.20 * narrow;
    }
    if (mode == 6.0) {
        // Named FlatSilver parallels: preserve the exact mask silhouette,
        // amplify reflectance differences between paper and the motif.
        // Ordinary reverse masks and etched cards keep their own response.
        reflectance = clamp((reflectance - 0.08) / 0.92, 0.0, 1.0);
        reflectance = min(1.0, 1.35 * pow(reflectance, 3.0));
        intensity = max(intensity, 0.76);
        light = float3(0.94, 0.97, 1.0);
        strength = 0.24 + 0.36 * broad + 0.18 * narrow;
    }
    float alpha = clamp(reflectance * intensity * strength, 0.0, 1.0);
    return half4(half3(light * alpha), half(alpha));
}
