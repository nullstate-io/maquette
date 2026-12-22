// Ambient occlusion from the depth picture: horizons searched in two directions per pixel at half size, then an edge-aware blur.
static inline float3 viewPos(float2 uv, float d, constant FrameU &F) {
    float2 n = float2(uv.x * 2 - 1, 1 - uv.y * 2) * F.proj.xy;
    if (F.camera.w > 0.5) return float3(n, -(F.proj.w - d * (F.proj.w - F.proj.z)));
    float z = F.proj.z / max(d, 1e-7); return float3(n * z, -z);
}

kernel void occlusion(depth2d<float> depth [[texture(0)]], texture2d<float> normals [[texture(1)]], texture2d<float, access::write> out [[texture(2)]], constant FrameU &F [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge);
    float2 uv = (float2(id) + 0.5) / float2(out.get_width(), out.get_height()); float d = depth.sample(s, uv);
    if (d <= 0) { out.write(float4(1, 0, 0, 0), id); return; }
    float3 p = viewPos(uv, d, F), v = F.camera.w > 0.5 ? float3(0, 0, 1) : normalize(-p), n = normalize((F.view * float4(normals.sample(s, uv).xyz, 0)).xyz);
    float radius = F.center.w * 0.16, px = radius / ((F.camera.w > 0.5 ? 1 : -p.z) * F.proj.y * 2); px = min(px, 0.22);
    float jitter = ign(float2(id) + 5.588238 * fmod(F.light.w, 64.0)), turn = hash(float2(id.yx) + F.light.w * 0.37), sum = 0; const int slices = 3, steps = 7;
    for (int k = 0; k < slices; k++) {
        float a = (float(k) + jitter) * PI / slices; float2 w = float2(cos(a), sin(a)), step = w * float2(px / F.look.w, -px);
        float3 dir = float3(w, 0), ortho = dir - dot(dir, v) * v, axis = normalize(cross(dir, v)), pn = n - axis * dot(n, axis); float len = length(pn); if (len < 1e-4) continue;
        float cn = sat(dot(pn, v) / len), nAng = sign(dot(ortho, pn)) * acos(cn); float2 h = float2(-1);
        for (int side = 0; side < 2; side++) for (int j = 0; j < steps; j++) {
            float t = (float(j) + turn) / steps; t = t * t + 0.004; float2 q = uv + (side ? step : -step) * t; if (any(q < 0) || any(q > 1)) break;
            float dq = depth.sample(s, q); if (dq <= 0) continue; float3 e = viewPos(q, dq, F) - p; float l = length(e); float c = dot(e / max(l, 1e-6), v);
            c = mix(c, -1.0, sat(l / radius * 1.6 - 0.6)); h[side] = max(h[side], c);
        }
        float h0 = nAng + max(-acos(h.x) - nAng, -PI / 2), h1 = nAng + min(acos(h.y) - nAng, PI / 2);
        float s0 = -cos(2 * h0 - nAng) + cn + 2 * h0 * sin(nAng), s1 = -cos(2 * h1 - nAng) + cn + 2 * h1 * sin(nAng); sum += len * (s0 + s1) / 4;
    }
    out.write(float4(sat(sum / slices), 0, 0, 0), id);
}

kernel void occlusionBlur(texture2d<float> src [[texture(0)]], depth2d<float> depth [[texture(1)]], texture2d<float, access::write> out [[texture(2)]], constant FrameU &F [[buffer(0)]], constant int4 &dir [[buffer(1)]], uint2 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge); float2 px = 1 / float2(out.get_width(), out.get_height()), uv = (float2(id) + 0.5) * px;
    float d = depth.sample(s, uv); if (d <= 0) { out.write(float4(1), id); return; } float z = viewPos(uv, d, F).z, sum = 0, w = 0;
    for (int i = -3; i <= 3; i++) { float2 q = uv + float2(dir.xy) * px * i; float dq = depth.sample(s, q); float zq = dq > 0 ? viewPos(q, dq, F).z : 1e9; float k = exp(-float(i * i) / 7) * exp(-abs(zq - z) / (F.center.w * 0.012)); sum += src.sample(s, q).r * k; w += k; }
    out.write(float4(sum / max(w, 1e-4)), id);
}
