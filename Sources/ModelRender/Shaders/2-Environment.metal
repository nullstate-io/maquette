// The studio: a soft gradient with light boxes in it, drawn into a cube and filtered for rough reflections and diffuse light.
struct EnvU { float4 top, bottom; uint4 count; float4 center[8], right[8], up[8], color[8]; };   // right.w, up.w: half sizes

static float3 cubeDir(uint face, float2 uv) {
    float2 p = uv * 2 - 1; p.y = -p.y;
    switch (face) { case 0: return normalize(float3(1, p.y, -p.x)); case 1: return normalize(float3(-1, p.y, p.x)); case 2: return normalize(float3(p.x, 1, -p.y));
        case 3: return normalize(float3(p.x, -1, p.y)); case 4: return normalize(float3(p.x, p.y, 1)); default: return normalize(float3(-p.x, p.y, -1)); }
}

kernel void envBase(texturecube<float, access::write> out [[texture(0)]], constant EnvU &E [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    float3 sum = 0;
    for (int s = 0; s < 4; s++) {
        float3 d = cubeDir(id.z, (float2(id.xy) + 0.25 + 0.5 * float2(s & 1, s >> 1)) / float(out.get_width()));
        float3 c = mix(E.bottom.rgb, E.top.rgb, smoothstep(-0.35, 0.5, d.y));
        for (uint i = 0; i < E.count.x; i++) {
            float3 q = E.center[i].xyz; float dist = length(q); float3 n = q / dist; float k = dot(d, n); if (k <= 0.01) continue;
            float3 h = d * (dist / k) - q; float2 e = abs(float2(dot(h, E.right[i].xyz), dot(h, E.up[i].xyz))) - float2(E.right[i].w, E.up[i].w);
            c = mix(c, E.color[i].rgb, 1 - smoothstep(-0.12, 0.06, max(e.x, e.y)));
        }
        sum += c;
    }
    out.write(float4(sum / 4, 1), id.xy, id.z);
}

static float3 ggxHalf(float2 x, float a, float3 n) {
    float phi = 2 * PI * x.x, c = sqrt((1 - x.y) / (1 + (a * a - 1) * x.y)), s = sqrt(max(0.0, 1 - c * c)); float3 t, b; frameOf(n, t, b);
    return normalize(t * (s * cos(phi)) + b * (s * sin(phi)) + n * c);
}

kernel void envFilter(texturecube<float> src [[texture(0)]], texturecube<float, access::write> out [[texture(1)]], constant float4 &P [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::linear, mip_filter::linear);
    float3 n = cubeDir(id.z, (float2(id.xy) + 0.5) / float(out.get_width())), sum = 0; float w = 0, a = P.x * P.x; const uint N = 384; float texel = 4 * PI / (6 * P.y * P.y);
    if (P.x < 0.01) { out.write(src.sample(s, n, level(0)), id.xy, id.z); return; }
    for (uint i = 0; i < N; i++) {
        float3 h = ggxHalf(hammersley(i, N), a, n), l = 2 * dot(n, h) * h - n; float nl = dot(n, l); if (nl <= 0) continue;
        float nh = sat(dot(n, h)), d = (nh * nh) * (a * a - 1) + 1, pdf = a * a / (PI * d * d) / 4, solid = 1 / (float(N) * pdf + 1e-4);
        sum += src.sample(s, l, level(max(0.0, 0.5 * log2(solid / texel) + 0.5))).rgb * nl; w += nl;
    }
    out.write(float4(sum / max(w, 1e-4), 1), id.xy, id.z);
}

kernel void envDiffuse(texturecube<float> src [[texture(0)]], texturecube<float, access::write> out [[texture(1)]], uint3 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::linear, mip_filter::linear);
    float3 n = cubeDir(id.z, (float2(id.xy) + 0.5) / float(out.get_width())), t, b, sum = 0; frameOf(n, t, b); const uint N = 512;
    for (uint i = 0; i < N; i++) { float2 x = hammersley(i, N); float r = sqrt(x.y), p = 2 * PI * x.x; sum += src.sample(s, t * (r * cos(p)) + b * (r * sin(p)) + n * sqrt(1 - x.y), level(3)).rgb; }
    out.write(float4(sum / N, 1), id.xy, id.z);      // irradiance / pi
}

kernel void brdfTable(texture2d<float, access::write> out [[texture(0)]], uint2 id [[thread_position_in_grid]]) {
    float nv = max((float(id.x) + 0.5) / out.get_width(), 1e-3), r = (float(id.y) + 0.5) / out.get_height(), a = r * r, A = 0, B = 0; float3 v = float3(sqrt(1 - nv * nv), 0, nv); const uint N = 512;
    for (uint i = 0; i < N; i++) {
        float3 h = ggxHalf(hammersley(i, N), a, float3(0, 0, 1)), l = 2 * dot(v, h) * h - v; float nl = l.z; if (nl <= 0) continue;
        float nh = max(h.z, 1e-4), vh = sat(dot(v, h)), gv = nl * sqrt(nv * nv * (1 - a * a) + a * a), gl = nv * sqrt(nl * nl * (1 - a * a) + a * a), vis = 0.5 / (gv + gl) * 4 * nl * vh / nh, f = pow(1 - vh, 5);
        A += (1 - f) * vis; B += f * vis;
    }
    out.write(float4(A / N, B / N, 0, 1), id);
}
