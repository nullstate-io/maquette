// Shapes and skin: runs once per frame, before any drawing, so shadows and picture use the same posed points.
kernel void deform(device const Vertex *in [[buffer(0)]], device Vertex *out [[buffer(1)]], device const SkinVertex *skin [[buffer(2)]], device const MorphDelta *morph [[buffer(3)]],
                   constant float4x4 *joints [[buffer(4)]], constant DeformU &U [[buffer(5)]], uint i [[thread_position_in_grid]]) {
    Vertex v = in[i]; float3 p = v.p, n = v.n, t = float3(v.t[0], v.t[1], v.t[2]);
    for (uint k = 0; k < U.counts.y; k++) { device const MorphDelta &m = morph[U.targets[k / 4][k % 4] * U.counts.x + i]; float w = U.weights[k / 4][k % 4]; p += w * float3(m.p); n += w * float3(m.n); }
    if (U.counts.z) {
        device const SkinVertex &s = skin[i]; float4x4 M = joints[s.joints.x] * s.weights.x + joints[s.joints.y] * s.weights.y + joints[s.joints.z] * s.weights.z + joints[s.joints.w] * s.weights.w;
        float3x3 R = float3x3(M[0].xyz, M[1].xyz, M[2].xyz); p = (M * float4(p, 1)).xyz; n = R * n; t = R * t;
    }
    float l = length(n); v.p = p; v.n = l > 1e-9 ? n / l : float3(0, 1, 0); l = length(t); if (l > 1e-9) t /= l; v.t = float4(t, v.t[3]); out[i] = v;
}

struct Varying {
    float4 position [[position]];
    float3 world, normal, local;
    float4 tangent, color;
    float2 uv, uv1;
};

vertex Varying meshVertex(uint i [[vertex_id]], device const Vertex *V [[buffer(0)]], device const Vertex *rest [[buffer(1)]], constant FrameU &F [[buffer(2)]], constant DrawU &D [[buffer(3)]]) {
    device const Vertex &v = V[i]; Varying o; float4 w = D.model * float4(v.p, 1);
    o.world = w.xyz; o.position = F.viewProj * w; o.normal = (D.normal * float4(v.n, 0)).xyz; o.tangent = float4((D.model * float4(v.t[0], v.t[1], v.t[2], 0)).xyz, v.t[3]);
    o.local = rest[i].p; o.color = float4(v.color) / 255; o.uv = v.uv; o.uv1 = v.uv1; return o;
}

struct ShadowVarying { float4 position [[position]]; float3 local; float2 uv, uv1; };
vertex ShadowVarying shadowVertex(uint i [[vertex_id]], device const Vertex *V [[buffer(0)]], device const Vertex *rest [[buffer(1)]], constant float4x4 &VP [[buffer(2)]], constant DrawU &D [[buffer(3)]]) {
    ShadowVarying o; o.position = VP * (D.model * float4(V[i].p, 1)); o.local = rest[i].p; o.uv = V[i].uv; o.uv1 = V[i].uv1; return o;
}

static inline float2 mapUV(constant MaterialU &M, uint tex, float2 a, float2 b) { float3 p = float3((M.flags.y >> tex) & 1 ? b : a, 1); return float2(dot(M.uv[tex * 2].xyz, p), dot(M.uv[tex * 2 + 1].xyz, p)); }

/// Cut halves, parts materializing during assembly, and cut-out materials.
static inline bool cutAway(float3 local, constant DrawU &D, constant FrameU &F) {
    if (dot(D.clip, float4(local, 1)) < 0) return true;
    if (D.fx.x <= 0) return false;
    float k = 34 / max(F.center.w, 1e-6); return noise3(local * k) * 0.7 + noise3(local * k * 3.1) * 0.3 < D.fx.x * 1.02;
}

fragment void shadowFragment(ShadowVarying in [[stage_in]], constant FrameU &F [[buffer(2)]], constant DrawU &D [[buffer(3)]], constant MaterialU &M [[buffer(4)]], texture2d<float> tBase [[texture(0)]], sampler S [[sampler(0)]]) {
    if (cutAway(in.local, D, F)) discard_fragment();
    if ((M.flags.x & isMask) && (M.flags.x & hasBase) && tBase.sample(S, mapUV(M, 0, in.uv, in.uv1)).a * M.base.a < M.alpha.x) discard_fragment();
}

struct PrepassOut { float4 normal [[color(0)]]; uint id [[color(1)]]; };
fragment PrepassOut prepassFragment(Varying in [[stage_in]], bool front [[front_facing]], constant FrameU &F [[buffer(2)]], constant DrawU &D [[buffer(3)]], constant MaterialU &M [[buffer(4)]], texture2d<float> tBase [[texture(0)]], sampler S [[sampler(0)]]) {
    if (cutAway(in.local, D, F)) discard_fragment();
    if ((M.flags.x & isMask) && (M.flags.x & hasBase) && tBase.sample(S, mapUV(M, 0, in.uv, in.uv1)).a * M.base.a < M.alpha.x) discard_fragment();
    PrepassOut o; float3 n = normalize(in.normal); o.normal = float4(front ? n : -n, 0); o.id = D.ids.x | (D.ids.z << 31); return o;
}
// solid draws need no discard, which keeps the GPU's early depth rejection
fragment PrepassOut prepassSolid(Varying in [[stage_in]], bool front [[front_facing]], constant DrawU &D [[buffer(3)]]) { PrepassOut o; float3 n = normalize(in.normal); o.normal = float4(front ? n : -n, 0); o.id = D.ids.x | (D.ids.z << 31); return o; }
