#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

// MARK: - Uniforms

struct Uniforms {
    float4x4 projectionMatrix;
    float zoomScale;
    float2 panOffset;
    float2 canvasSize;
};

struct LayerFragmentUniforms {
    float opacity;
    uint blendMode;
    uint isSelected;
    float _padding;
};

// MARK: - Vertex Structures

struct StrokeVertex {
    float2 position;
    float size;
    float4 color;
    float pressure;
    float azimuth;
    float altitude;
};

struct LayerVertex {
    float2 position;
    float2 texCoord;
};

struct StrokeVertexOut {
    float4 position [[position]];
    float4 color;
    float2 texCoord;
    float size;
    float pressure;
    float azimuth;
    float altitude;
};

struct LayerVertexOut {
    float4 position [[position]];
    float2 texCoord;
};

// MARK: - Stroke Vertex Shader

vertex StrokeVertexOut strokeVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    device const StrokeVertex* vertices [[buffer(0)]],
    constant Uniforms& uniforms [[buffer(1)]]
) {
    StrokeVertexOut out;
    uint pointIndex = vertexID / 4;
    uint cornerIndex = vertexID % 4;

    const StrokeVertex v = vertices[pointIndex];

    float2 pos = v.position * uniforms.zoomScale + uniforms.panOffset;

    float halfSize = v.size * 0.5;
    float2 corners[4] = {
        float2(-halfSize, -halfSize),
        float2(halfSize, -halfSize),
        float2(-halfSize, halfSize),
        float2(halfSize, halfSize)
    };

    float2 rotatedCorner = corners[cornerIndex];

    float c = cos(v.azimuth);
    float s = sin(v.azimuth);
    float2 rotated = float2(
        rotatedCorner.x * c - rotatedCorner.y * s,
        rotatedCorner.x * s + rotatedCorner.y * c
    );

    float altitudeScale = sin(v.altitude);
    rotated.y *= altitudeScale;

    pos += rotated;

    float4 clipPos = uniforms.projectionMatrix * float4(pos, 0.0, 1.0);

    out.position = clipPos;
    out.color = v.color;
    out.size = v.size;
    out.pressure = v.pressure;
    out.azimuth = v.azimuth;
    out.altitude = v.altitude;

    float2 texCoords[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    out.texCoord = texCoords[cornerIndex];

    return out;
}

// MARK: - Stroke Fragment Shader

float strokeSDF(float2 uv, float pressure, float azimuth, float altitude) {
    float2 center = float2(0.5, 0.5);
    float2 d = uv - center;

    float c = cos(azimuth);
    float s = sin(azimuth);
    float2 rotated = float2(d.x * c - d.y * s, d.x * s + d.y * c);

    float altitudeScale = sin(altitude);
    rotated.y /= max(altitudeScale, 0.1);

    float dist = length(rotated) * 2.0;

    float feather = mix(0.02, 0.08, 1.0 - pressure);
    return 1.0 - smoothstep(0.5 - feather, 0.5 + feather, dist);
}

fragment float4 strokeFragment(
    StrokeVertexOut in [[stage_in]],
    constant Uniforms& uniforms [[buffer(1)]]
) {
    float alpha = in.color.a * strokeSDF(in.texCoord, in.pressure, in.azimuth, in.altitude);

    float3 color = in.color.rgb;

    return float4(color, alpha);
}

// MARK: - Layer Vertex Shader

vertex LayerVertexOut layerVertex(
    uint vertexID [[vertex_id]],
    device const LayerVertex* vertices [[buffer(0)]],
    constant Uniforms& uniforms [[buffer(1)]]
) {
    LayerVertexOut out;
    float2 pos = vertices[vertexID].position * uniforms.zoomScale + uniforms.panOffset;
    out.position = uniforms.projectionMatrix * float4(pos, 0.0, 1.0);
    out.texCoord = vertices[vertexID].texCoord;
    return out;
}

// MARK: - Blend Mode Functions

float3 blendNormal(float3 base, float3 blend, float opacity) {
    return mix(base, blend, opacity);
}

float3 blendMultiply(float3 base, float3 blend, float opacity) {
    float3 result = base * blend;
    return mix(base, result, opacity);
}

float3 blendScreen(float3 base, float3 blend, float opacity) {
    float3 result = 1.0 - (1.0 - base) * (1.0 - blend);
    return mix(base, result, opacity);
}

float3 blendOverlay(float3 base, float3 blend, float opacity) {
    float3 low = 2.0 * base * blend;
    float3 high = 1.0 - 2.0 * (1.0 - base) * (1.0 - blend);
    float3 result = mix(low, high, step(0.5, base));
    return mix(base, result, opacity);
}

float3 blendSoftLight(float3 base, float3 blend, float opacity) {
    float3 invBase = 1.0 - base;
    float3 mask = 1.0 - step(0.5, blend);
    float3 result = mask * (base - invBase * blend * (1.0 - 2.0 * blend))
                 + (1.0 - mask) * (base + invBase * (2.0 * blend - 1.0) * (sqrt(base) - base));
    return mix(base, result, opacity);
}

float3 blendHardLight(float3 base, float3 blend, float opacity) {
    float3 low = 2.0 * base * blend;
    float3 high = 1.0 - 2.0 * (1.0 - base) * (1.0 - blend);
    float3 result = mix(low, high, step(0.5, blend));
    return mix(base, result, opacity);
}

float3 blendColorDodge(float3 base, float3 blend, float opacity) {
    float3 result = base / max(1.0 - blend, 0.001);
    return mix(base, min(result, 1.0), opacity);
}

float3 blendColorBurn(float3 base, float3 blend, float opacity) {
    float3 result = 1.0 - (1.0 - base) / max(blend, 0.001);
    return mix(base, max(result, 0.0), opacity);
}

float3 blendDarken(float3 base, float3 blend, float opacity) {
    float3 result = min(base, blend);
    return mix(base, result, opacity);
}

float3 blendLighten(float3 base, float3 blend, float opacity) {
    float3 result = max(base, blend);
    return mix(base, result, opacity);
}

float3 blendDifference(float3 base, float3 blend, float opacity) {
    float3 result = abs(base - blend);
    return mix(base, result, opacity);
}

float3 blendExclusion(float3 base, float3 blend, float opacity) {
    float3 result = base + blend - 2.0 * base * blend;
    return mix(base, result, opacity);
}

float3 rgbToHSL(float3 rgb) {
    float maxC = max(max(rgb.r, rgb.g), rgb.b);
    float minC = min(min(rgb.r, rgb.g), rgb.b);
    float delta = maxC - minC;

    float l = (maxC + minC) * 0.5;
    float h = 0.0;
    float s = 0.0;

    if (delta > 0.0) {
        s = (l < 0.5) ? (delta / (maxC + minC)) : (delta / (2.0 - maxC - minC));

        if (maxC == rgb.r) h = (rgb.g - rgb.b) / delta + (rgb.g < rgb.b ? 6.0 : 0.0);
        else if (maxC == rgb.g) h = (rgb.b - rgb.r) / delta + 2.0;
        else h = (rgb.r - rgb.g) / delta + 4.0;
        h /= 6.0;
    }

    return float3(h, s, l);
}

float3 hslToRGB(float3 hsl) {
    float h = hsl.x;
    float s = hsl.y;
    float l = hsl.z;

    float c = (1.0 - abs(2.0 * l - 1.0)) * s;
    float x = c * (1.0 - abs(fmod(h * 6.0, 2.0) - 1.0));
    float m = l - c * 0.5;

    float3 rgb;
    if (h < 1.0/6.0) rgb = float3(c, x, 0);
    else if (h < 2.0/6.0) rgb = float3(x, c, 0);
    else if (h < 3.0/6.0) rgb = float3(0, c, x);
    else if (h < 4.0/6.0) rgb = float3(0, x, c);
    else if (h < 5.0/6.0) rgb = float3(x, 0, c);
    else rgb = float3(c, 0, x);

    return rgb + m;
}

float3 blendHue(float3 base, float3 blend, float opacity) {
    float3 baseHSL = rgbToHSL(base);
    float3 blendHSL = rgbToHSL(blend);
    float3 resultHSL = float3(blendHSL.x, baseHSL.y, baseHSL.z);
    float3 result = hslToRGB(resultHSL);
    return mix(base, result, opacity);
}

float3 blendSaturation(float3 base, float3 blend, float opacity) {
    float3 baseHSL = rgbToHSL(base);
    float3 blendHSL = rgbToHSL(blend);
    float3 resultHSL = float3(baseHSL.x, blendHSL.y, baseHSL.z);
    float3 result = hslToRGB(resultHSL);
    return mix(base, result, opacity);
}

float3 blendColor(float3 base, float3 blend, float opacity) {
    float3 baseHSL = rgbToHSL(base);
    float3 blendHSL = rgbToHSL(blend);
    float3 resultHSL = float3(blendHSL.x, blendHSL.y, baseHSL.z);
    float3 result = hslToRGB(resultHSL);
    return mix(base, result, opacity);
}

float3 blendLuminosity(float3 base, float3 blend, float opacity) {
    float3 baseHSL = rgbToHSL(base);
    float3 blendHSL = rgbToHSL(blend);
    float3 resultHSL = float3(baseHSL.x, baseHSL.y, blendHSL.z);
    float3 result = hslToRGB(resultHSL);
    return mix(base, result, opacity);
}

float3 applyBlendMode(uint mode, float3 base, float3 blend, float opacity) {
    switch (mode) {
        case 0: return blendNormal(base, blend, opacity);
        case 1: return blendMultiply(base, blend, opacity);
        case 2: return blendScreen(base, blend, opacity);
        case 3: return blendOverlay(base, blend, opacity);
        case 4: return blendSoftLight(base, blend, opacity);
        case 5: return blendHardLight(base, blend, opacity);
        case 6: return blendColorDodge(base, blend, opacity);
        case 7: return blendColorBurn(base, blend, opacity);
        case 8: return blendDarken(base, blend, opacity);
        case 9: return blendLighten(base, blend, opacity);
        case 10: return blendDifference(base, blend, opacity);
        case 11: return blendExclusion(base, blend, opacity);
        case 12: return blendHue(base, blend, opacity);
        case 13: return blendSaturation(base, blend, opacity);
        case 14: return blendColor(base, blend, opacity);
        case 15: return blendLuminosity(base, blend, opacity);
        default: return blendNormal(base, blend, opacity);
    }
}

// MARK: - Layer Fragment Shader

fragment float4 layerFragment(
    LayerVertexOut in [[stage_in]],
    texture2d<float, access::sample> layerTexture [[texture(0)]],
    sampler layerSampler [[sampler(0)]],
    constant LayerFragmentUniforms& uniforms [[buffer(0)]]
) {
    float4 texColor = layerTexture.sample(layerSampler, in.texCoord);

    if (texColor.a < 0.001) {
        return float4(0.0, 0.0, 0.0, 0.0);
    }

    float3 result = texColor.rgb;

    if (uniforms.isSelected == 1) {
        result = result * 0.8 + float3(1.0, 0.6, 0.0) * 0.2;
    }

    return float4(result, texColor.a * uniforms.opacity);
}

// MARK: - Grid Vertex Shader

vertex LayerVertexOut gridVertex(
    uint vertexID [[vertex_id]],
    constant Uniforms& uniforms [[buffer(1)]]
) {
    LayerVertexOut out;
    float2 positions[4] = {
        float2(-uniforms.canvasSize.x, -uniforms.canvasSize.y),
        float2(uniforms.canvasSize.x * 2, -uniforms.canvasSize.y),
        float2(-uniforms.canvasSize.x, uniforms.canvasSize.y * 2),
        float2(uniforms.canvasSize.x * 2, uniforms.canvasSize.y * 2)
    };
    float2 texCoords[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    float2 pos = positions[vertexID] * uniforms.zoomScale + uniforms.panOffset;
    out.position = uniforms.projectionMatrix * float4(pos, 0.0, 1.0);
    out.texCoord = texCoords[vertexID];
    return out;
}

// MARK: - Grid Fragment Shader

fragment float4 gridFragment(
    LayerVertexOut in [[stage_in]],
    constant Uniforms& uniforms [[buffer(1)]]
) {
    float gridSize = 20.0 / uniforms.zoomScale;
    float2 gridPos = floor(in.texCoord * uniforms.canvasSize / gridSize);

    float lineWidth = 0.5 / uniforms.zoomScale;
    float2 dist = abs(fract(in.texCoord * uniforms.canvasSize / gridSize) - 0.5);

    float alpha = 0.0;
    if (dist.x < lineWidth || dist.y < lineWidth) {
        alpha = 0.05 * (1.0 - max(dist.x, dist.y) / lineWidth);
    }

    return float4(0.5, 0.5, 0.5, alpha);
}