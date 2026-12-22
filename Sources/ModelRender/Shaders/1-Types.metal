#include <metal_stdlib>
using namespace metal;

// Mirrors of GPUTypes.swift. Everything is made of float4 or uint4, so both sides agree on the layout.
struct FrameU {
    float4x4 viewProj, view, invView;
    float4x4 lightVP[4];
    float4 lightDir[4];      // toward the light; w: softness
    float4 lightColor[4];    // linear, intensity included
    float4 camera;           // position; w: 1 when parallel
    float4 viewport;         // width, height, 1/width, 1/height
    float4 proj;             // tan(half fov) x and y (or half extents when parallel), near, far
    float4 light;            // exposure, environment strength, 1 while accumulating, sample number
    float4 floorPlane;       // height, strength, radius, 1 when shown
    float4 center;           // model center; w: radius
    float4 accent;           // display color; w: outline strength
    float4 lampPos, lampDir, lampColor;     // lampPos.w: 0...1 on; lampDir.w: beam length
    float4 flashPos, flashDir;              // flashPos.w: strength; flashDir.w: size
    float4 bg0, bg1;         // display colors; bg0.w: 1 = transparent output; bg1.w: contrast
    float4 look;             // surface detail, bloom strength, shadow texel (uv), aspect
};
struct DrawU {
    float4x4 model, normal;
    float4 clip;
    float4 fx;               // dissolve, ghost, highlight, seed
    uint4 ids;               // id written for picking (0 = none), material, selected, 0
};
struct MaterialU {
    float4 base, emissive;   // emissive.w: 1 when it is the lamp
    float4 surface;          // metallic, roughness, normal scale, occlusion strength
    float4 alpha;            // cutoff
    uint4 flags;             // bits below, then uv sets (one bit per texture)
    float4 uv[10];           // two rows per texture: base, mr, normal, occlusion, emissive
};
enum : uint { hasBase = 1, hasMR = 2, hasNormal = 4, hasOcclusion = 8, hasEmissive = 16, isUnlit = 32, isMask = 64, hasVertexColor = 128 };

struct Vertex { packed_float3 p; packed_float3 n; packed_float4 t; packed_float2 uv; packed_float2 uv1; uchar4 color; uint pad; };
struct SkinVertex { ushort4 joints; float4 weights; };
struct MorphDelta { packed_float3 p, n; };
struct DeformU { uint4 counts; float4 weights[2]; uint4 targets[2]; };   // counts: vertices, active shapes, 1 when skinned

constant float PI = 3.14159265;
static inline float sat(float x) { return saturate(x); }
static inline float hash(float2 p) { return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453); }
static inline float ign(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }
static inline float hash3(float3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
static inline float noise3(float3 p) {
    float3 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
    return mix(mix(mix(hash3(i), hash3(i + float3(1,0,0)), f.x), mix(hash3(i + float3(0,1,0)), hash3(i + float3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + float3(0,0,1)), hash3(i + float3(1,0,1)), f.x), mix(hash3(i + float3(0,1,1)), hash3(i + float3(1,1,1)), f.x), f.y), f.z);
}
// low-discrepancy points for the environment filters
static inline float2 hammersley(uint i, uint n) { return float2(float(i) / float(n), float(reverse_bits(i)) * 2.3283064365386963e-10); }
static inline void frameOf(float3 n, thread float3 &t, thread float3 &b) { float s = n.z >= 0 ? 1 : -1, a = -1 / (s + n.z), c = n.x * n.y * a; t = float3(1 + s * n.x * n.x * a, s * c, -s * n.x); b = float3(c, s + n.y * n.y * a, -n.y); }
