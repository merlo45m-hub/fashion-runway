#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

// Spatial stroke vertex shader - renders tubes in 3D space
vertex SpatialStrokeVertexOut spatialStrokeVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    device const SpatialStrokeInstance* instances [[buffer(1)]],
    device const float3* vertices [[buffer(2)]],
    device const uint* indices [[buffer(3)]]
) {
    SpatialStrokeVertexOut out;
    uint idx = indices[vertexID];
    float3 localPos = vertices[idx];

    SpatialStrokeInstance inst = instances[instanceID];

    // Transform from local tube space to world space
    float4 worldPos = inst.transform * float4(localPos, 1.0);
    out.position = inst.viewProjection * worldPos;
    out.worldPos = worldPos.xyz;
    out.normal = normalize((inst.normalMatrix * float4(localPos, 0.0)).xyz);
    out.color = inst.color;
    out.strokeID = inst.strokeID;

    return out;
}

fragment float4 spatialStrokeFragment(SpatialStrokeVertexOut in [[stage_in]]) {
    // Simple unlit shading with depth-based fog
    float depth = in.position.z / in.position.w;
    float fog = smoothstep(0.5, 1.0, depth);

    float3 color = mix(in.color.rgb, float3(0.9, 0.9, 0.95), fog * 0.3);
    return float4(color, in.color.a);
}

// Spatial grid vertex shader
vertex SpatialGridVertexOut spatialGridVertex(
    uint vertexID [[vertex_id]],
    device const SpatialGridVertex* vertices [[buffer(0)]],
    device const SpatialGridUniforms& uniforms [[buffer(1)]]
) {
    SpatialGridVertexOut out;
    float3 pos = vertices[vertexID].position;

    float4 worldPos = uniforms.transform * float4(pos, 1.0);
    out.position = uniforms.viewProjection * worldPos;
    out.worldPos = worldPos.xyz;
    out.uv = vertices[vertexID].uv;

    return out;
}

fragment float4 spatialGridFragment(SpatialGridVertexOut in [[stage_in]]) {
    // Infinite grid pattern with fade at edges
    float2 gridUV = in.uv * 10.0;
    float2 fracUV = fract(gridUV);

    float lineWidth = 0.02;
    float majorLineWidth = 0.05;

    float minorLines = step(fracUV.x, lineWidth) + step(fracUV.y, lineWidth);
    float majorLines = step(fracUV.x, majorLineWidth) + step(fracUV.y, majorLineWidth);

    // Fade at distance
    float dist = length(in.worldPos.xz);
    float fade = smoothstep(5.0, 10.0, dist);

    float alpha = (minorLines * 0.3 + majorLines * 0.6) * (1.0 - fade);

    return float4(0.5, 0.5, 0.55, alpha);
}

// Cloth simulation compute shader
kernel void clothSimulation(
    uint tid [[thread_index_in_grid]],
    device ClothParticle* particles [[buffer(0)]],
    device ClothConstraint* constraints [[buffer(1)]],
    constant ClothUniforms& uniforms [[buffer(2)]]
) {
    if (tid >= uniforms.particleCount) return;

    ClothParticle& p = particles[tid];

    // Verlet integration
    if (!p.pinned) {
        float3 velocity = p.position - p.prevPosition;
        velocity *= 0.99; // Damping

        p.prevPosition = p.position;
        p.position += velocity + uniforms.gravity * uniforms.dt * uniforms.dt;
    }

    // Constraint solving (multiple iterations in separate dispatches)
    // This kernel just does integration
}

// Cloth constraint solving
kernel void clothSolveConstraints(
    uint tid [[thread_index_in_grid]],
    device ClothParticle* particles [[buffer(0)]],
    device ClothConstraint* constraints [[buffer(1)]],
    constant ClothUniforms& uniforms [[buffer(2)]]
) {
    if (tid >= uniforms.constraintCount) return;

    ClothConstraint c = constraints[tid];
    ClothParticle& p1 = particles[c.index1];
    ClothParticle& p2 = particles[c.index2];

    float3 delta = p2.position - p1.position;
    float dist = length(delta);
    float diff = (dist - c.restLength) / dist;

    float3 correction = delta * 0.5 * diff;

    if (!p1.pinned) p1.position += correction;
    if (!p2.pinned) p2.position -= correction;
}

// Collision with mannequin (signed distance field)
kernel void clothCollision(
    uint tid [[thread_index_in_grid]],
    device ClothParticle* particles [[buffer(0)]],
    constant MannequinSDF& sdf [[buffer(1)]],
    constant ClothUniforms& uniforms [[buffer(2)]]
) {
    if (tid >= uniforms.particleCount) return;

    ClothParticle& p = particles[tid];

    // Sample SDF at particle position
    float dist = sampleSDF(sdf, p.position);

    if (dist < uniforms.collisionRadius) {
        // Push particle out of collision
        float3 normal = computeSDFNormal(sdf, p.position);
        p.position += normal * (uniforms.collisionRadius - dist);

        // Friction
        float3 velocity = p.position - p.prevPosition;
        float3 tangent = velocity - normal * dot(velocity, normal);
        p.prevPosition = p.position - tangent * uniforms.friction;
    }
}

// Data structures
struct SpatialStrokeVertexOut {
    float4 position [[position]];
    float3 worldPos;
    float3 normal;
    float4 color;
    uint strokeID;
};

struct SpatialStrokeInstance {
    float4x4 transform;
    float3x3 normalMatrix;
    float4x4 viewProjection;
    float4 color;
    uint strokeID;
};

struct SpatialGridVertex {
    float3 position;
    float2 uv;
};

struct SpatialGridUniforms {
    float4x4 transform;
    float4x4 viewProjection;
};

struct SpatialGridVertexOut {
    float4 position [[position]];
    float3 worldPos;
    float2 uv;
};

struct ClothParticle {
    float3 position;
    float3 prevPosition;
    float3 velocity;
    float mass;
    bool pinned;
};

struct ClothConstraint {
    uint index1;
    uint index2;
    float restLength;
    float stiffness;
};

struct ClothUniforms {
    uint particleCount;
    uint constraintCount;
    float dt;
    float3 gravity;
    float collisionRadius;
    float friction;
};

struct MannequinSDF {
    device float* data;
    uint3 dimensions;
    float3 boundsMin;
    float3 boundsMax;
};

float sampleSDF(constant MannequinSDF& sdf, float3 pos) {
    // Trilinear interpolation of SDF
    float3 normalized = (pos - sdf.boundsMin) / (sdf.boundsMax - sdf.boundsMin);
    float3 index = normalized * float3(sdf.dimensions - 1);

    uint3 i0 = uint3(floor(index));
    uint3 i1 = min(i0 + 1, sdf.dimensions - 1);
    float3 f = index - float3(i0);

    auto at = [&](uint3 idx) -> float {
        uint linear = idx.x + idx.y * sdf.dimensions.x + idx.z * sdf.dimensions.x * sdf.dimensions.y;
        return sdf.data[linear];
    };

    float v000 = at(i0);
    float v100 = at(uint3(i1.x, i0.y, i0.z));
    float v010 = at(uint3(i0.x, i1.y, i0.z));
    float v110 = at(uint3(i1.x, i1.y, i0.z));
    float v001 = at(uint3(i0.x, i0.y, i1.z));
    float v101 = at(uint3(i1.x, i0.y, i1.z));
    float v011 = at(uint3(i0.x, i1.y, i1.z));
    float v111 = at(uint3(i1.x, i1.y, i1.z));

    // Trilinear interpolation
    float x00 = mix(v000, v100, f.x);
    float x10 = mix(v010, v110, f.x);
    float x01 = mix(v001, v101, f.x);
    float x11 = mix(v011, v111, f.x);

    float y0 = mix(x00, x10, f.y);
    float y1 = mix(x01, x11, f.y);

    return mix(y0, y1, f.z);
}

float3 computeSDFNormal(constant MannequinSDF& sdf, float3 pos) {
    float eps = 0.001;
    float3 n;
    n.x = sampleSDF(sdf, pos + float3(eps, 0, 0)) - sampleSDF(sdf, pos - float3(eps, 0, 0));
    n.y = sampleSDF(sdf, pos + float3(0, eps, 0)) - sampleSDF(sdf, pos - float3(0, eps, 0));
    n.z = sampleSDF(sdf, pos + float3(0, 0, eps)) - sampleSDF(sdf, pos - float3(0, 0, eps));
    return normalize(n);
}