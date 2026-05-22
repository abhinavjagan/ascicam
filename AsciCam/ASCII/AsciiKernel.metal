#include <metal_stdlib>
using namespace metal;

// ============================================================================
// Param structs — must match the layout of the Swift `DownsampleParams` and
// `AsciiParams` structs in AsciiRenderer.swift.
// ============================================================================

struct DownsampleParams {
    uint  cropOriginX;
    uint  cropOriginY;
    uint  cropWidth;
    uint  cropHeight;
    uint  outputCols;
    uint  outputRows;
    uint  mirrored;
};

struct AsciiParams {
    uint  cellSize;
    uint  atlasCols;
    uint  atlasRows;
    uint  atlasCellSize;
    uint  charCount;
    uint  outputWidth;
    uint  outputHeight;
    uint  fxFlags;
    float time;
    float brightness;
    float contrast;
    float colorMix;       // 0 = pure preset color, 1 = pure source camera color
    float gamma;
    float grainStrength;
    float edgeStrength;
    float reserved0;
    float4 fgColor;
    float4 bgColor;
    float4 accentColor;
};

constant uint FX_SCANLINES = 1u << 0;
constant uint FX_BLOOM     = 1u << 1;
constant uint FX_GRAIN     = 1u << 2;
constant uint FX_CHROMATIC = 1u << 3;
constant uint FX_VIGNETTE  = 1u << 4;
constant uint FX_FLICKER   = 1u << 5;
// FX_MOTION_TRAIL (1 << 6) is handled in the trail kernel below, not here.
constant uint FX_INVERT    = 1u << 7;

inline float luminance(float3 rgb) {
    return dot(rgb, float3(0.2126, 0.7152, 0.0722));
}

inline float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

inline float3 applyBrightnessContrast(float3 color, float brightness, float contrast) {
    color = (color - 0.5) * contrast + 0.5 + brightness;
    return clamp(color, 0.0, 1.0);
}

// ============================================================================
// Pass 1 — Downsample the cropped region of the source into a single pixel per
// character cell. Each thread computes the average color of its corresponding
// source rectangle. Output is RGBA8.
// ============================================================================

kernel void downsampleKernel(
    texture2d<float, access::sample> source [[ texture(0) ]],
    texture2d<float, access::write>  dest   [[ texture(1) ]],
    constant DownsampleParams& params       [[ buffer(0) ]],
    uint2 gid                               [[ thread_position_in_grid ]]
) {
    if (gid.x >= params.outputCols || gid.y >= params.outputRows) return;

    constexpr sampler s(filter::linear,
                        address::clamp_to_edge,
                        coord::pixel);

    // Map output cell -> source pixel rectangle (centered sample is sufficient
    // because hardware bilinear sampling already averages a 2x2 neighborhood;
    // we take 4 samples for slightly better quality without much cost).
    float fx = (float(gid.x) + 0.5) / float(params.outputCols);
    float fy = (float(gid.y) + 0.5) / float(params.outputRows);
    float u  = float(params.cropOriginX) + fx * float(params.cropWidth);
    float v  = float(params.cropOriginY) + fy * float(params.cropHeight);

    float half_w = float(params.cropWidth)  / float(params.outputCols) * 0.25;
    float half_h = float(params.cropHeight) / float(params.outputRows) * 0.25;

    float4 c0 = source.sample(s, float2(u - half_w, v - half_h));
    float4 c1 = source.sample(s, float2(u + half_w, v - half_h));
    float4 c2 = source.sample(s, float2(u - half_w, v + half_h));
    float4 c3 = source.sample(s, float2(u + half_w, v + half_h));
    float4 avg = (c0 + c1 + c2 + c3) * 0.25;

    // BGRA from the camera is delivered with .b in .r in MTL — the camera
    // configures pixel format kCVPixelFormatType_32BGRA which Metal samples
    // returns swizzled to RGBA already when using `.bgra8Unorm`. So `avg.rgb`
    // is the human-perceptual RGB.
    dest.write(float4(avg.rgb, 1.0), gid);
}

// ============================================================================
// Pass 2 — ASCII paint. Each thread paints one output pixel by:
//   1. Determining which character cell it belongs to.
//   2. Reading the downsampled cell color & luminance.
//   3. Mapping luminance to a glyph index in the ramp.
//   4. Sampling the glyph atlas at the correct subpixel offset.
//   5. Compositing fg/bg + FX (scanlines, vignette, etc.).
// ============================================================================

kernel void asciiKernel(
    texture2d<float, access::sample> downTex   [[ texture(0) ]],
    texture2d<float, access::sample> glyphAtlas[[ texture(1) ]],
    texture2d<float, access::write>  output    [[ texture(2) ]],
    constant AsciiParams& params               [[ buffer(0)  ]],
    uint2 gid                                  [[ thread_position_in_grid ]]
) {
    if (gid.x >= params.outputWidth || gid.y >= params.outputHeight) return;

    uint cellSize  = params.cellSize;
    if (cellSize == 0) cellSize = 16;

    uint cellX = gid.x / cellSize;
    uint cellY = gid.y / cellSize;
    uint inCellX = gid.x - (cellX * cellSize);
    uint inCellY = gid.y - (cellY * cellSize);

    constexpr sampler cellSampler(filter::nearest,
                                  address::clamp_to_edge,
                                  coord::pixel);
    float4 cellColor = downTex.sample(cellSampler, float2(float(cellX) + 0.5, float(cellY) + 0.5));

    float lum = luminance(cellColor.rgb);

    // Optional edge emphasis: amplifies cells whose luminance differs sharply
    // from the cell directly above and to the left. Cheap and works well for
    // "Edge Dither"-style presets.
    if (params.edgeStrength > 0.001) {
        float4 leftColor = downTex.sample(cellSampler, float2(float(cellX) - 0.5, float(cellY) + 0.5));
        float4 upColor   = downTex.sample(cellSampler, float2(float(cellX) + 0.5, float(cellY) - 0.5));
        float edge = abs(lum - luminance(leftColor.rgb)) + abs(lum - luminance(upColor.rgb));
        lum = clamp(lum + edge * params.edgeStrength, 0.0, 1.0);
    }

    // Optional pre-glyph grain. Adds spatiotemporal noise to the luminance
    // before glyph selection so the ramp index dithers around hard quantization
    // boundaries.
    if (params.grainStrength > 0.001) {
        float n = hash21(float2(gid) * 0.5 + params.time * 30.0) - 0.5;
        lum = clamp(lum + n * params.grainStrength, 0.0, 1.0);
    }

    lum = clamp((lum - 0.5) * params.contrast + 0.5 + params.brightness, 0.0, 1.0);

    // Gamma. Values below 1.0 push midtones brighter (more glyph variety in
    // dark scenes); values above 1.0 crush midtones (high-contrast look).
    float safeGamma = max(params.gamma, 0.05);
    lum = pow(lum, 1.0 / safeGamma);

    uint charCount = max(params.charCount, 1u);
    uint glyphIndex = uint(clamp(lum * float(charCount - 1u), 0.0, float(charCount - 1u)));

    uint atlasCol = glyphIndex % params.atlasCols;
    uint atlasRow = glyphIndex / params.atlasCols;
    uint atlasCellSize = max(params.atlasCellSize, 1u);

    // Map the in-cell position to atlas-cell-relative coordinates.
    float subU = float(inCellX) / float(cellSize);
    float subV = float(inCellY) / float(cellSize);
    float atlasX = (float(atlasCol) + subU) * float(atlasCellSize);
    float atlasY = (float(atlasRow) + subV) * float(atlasCellSize);

    constexpr sampler glyphSampler(filter::linear,
                                   address::clamp_to_edge,
                                   coord::pixel);
    float glyphAlpha = glyphAtlas.sample(glyphSampler, float2(atlasX, atlasY)).r;

    float3 fg = params.fgColor.rgb;
    if (params.colorMix > 0.001) {
        // Blend the source camera color into the preset foreground by the
        // user-controlled mix factor.
        fg = mix(fg, cellColor.rgb, clamp(params.colorMix, 0.0, 1.0));
    }
    float3 bg = params.bgColor.rgb;
    float3 color = mix(bg, fg, glyphAlpha);

    uint fx = params.fxFlags;

    if ((fx & FX_INVERT) != 0u) {
        color = float3(1.0) - color;
    }

    if ((fx & FX_CHROMATIC) != 0u) {
        // Sample neighbour cells with a small horizontal offset for each channel.
        float2 off = float2(1.0 / float(downTex.get_width()), 0.0);
        float3 cl = downTex.sample(cellSampler, float2(float(cellX) + 0.5, float(cellY) + 0.5) - off * 0.5).rgb;
        float3 cr = downTex.sample(cellSampler, float2(float(cellX) + 0.5, float(cellY) + 0.5) + off * 0.5).rgb;
        float lumL = luminance(cl);
        float lumR = luminance(cr);
        color.r = mix(color.r, color.r * (0.6 + 0.4 * lumL), 0.4);
        color.b = mix(color.b, color.b * (0.6 + 0.4 * lumR), 0.4);
    }

    if ((fx & FX_SCANLINES) != 0u) {
        float scan = 0.85 + 0.15 * sin(float(gid.y) * 3.14159);
        color *= scan;
    }

    if ((fx & FX_BLOOM) != 0u) {
        float bloom = smoothstep(0.5, 1.0, lum);
        color += params.accentColor.rgb * bloom * 0.25;
    }

    if ((fx & FX_GRAIN) != 0u) {
        float n = hash21(float2(gid) + params.time * 60.0) - 0.5;
        color += float3(n) * 0.08;
    }

    if ((fx & FX_FLICKER) != 0u) {
        float f = 0.94 + 0.06 * sin(params.time * 53.0 + hash21(float2(gid)) * 0.5);
        color *= f;
    }

    if ((fx & FX_VIGNETTE) != 0u) {
        float2 ndc = float2(float(gid.x), float(gid.y)) /
                     float2(float(params.outputWidth), float(params.outputHeight));
        float2 d = ndc - 0.5;
        float vig = smoothstep(0.85, 0.30, length(d));
        color *= mix(0.55, 1.0, vig);
    }

    color = clamp(color, 0.0, 1.0);
    output.write(float4(color, 1.0), gid);
}

// ============================================================================
// Pass 3 (optional) — Motion trail. Blends the current rendered frame with a
// decaying copy of the previous frame so bright glyphs leave tails. Used by
// presets that opt-in via the FX_MOTION_TRAIL flag.
// ============================================================================

struct TrailParams {
    float decay;
};

kernel void motionTrailKernel(
    texture2d<float, access::read>       previous [[ texture(0) ]],
    texture2d<float, access::read_write> current  [[ texture(1) ]],
    constant TrailParams& params                  [[ buffer(0)  ]],
    uint2 gid                                     [[ thread_position_in_grid ]]
) {
    if (gid.x >= current.get_width() || gid.y >= current.get_height()) return;
    float4 prev = previous.read(gid);
    float4 cur  = current.read(gid);
    float3 blended = max(cur.rgb, prev.rgb * params.decay);
    current.write(float4(blended, 1.0), gid);
}
