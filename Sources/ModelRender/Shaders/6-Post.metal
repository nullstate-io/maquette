// Averaging of still frames, bloom, and the last step to display colors.
struct Quad { float4 position [[position]]; float2 uv; };
vertex Quad quadVertex(uint i [[vertex_id]]) { float2 c = float2((i << 1) & 2, i & 2); Quad q; q.position = float4(c * 2 - 1, 0, 1); q.uv = float2(c.x, 1 - c.y); return q; }

kernel void accumulate(texture2d<float> now [[texture(0)]], texture2d<float, access::read_write> sum [[texture(1)]], constant float4 &P [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    float4 c = min(now.read(id), 60.0); sum.write(P.x <= 0 ? c : mix(sum.read(id), c, 1 / (P.x + 1)), id);
}

kernel void bloomDown(texture2d<float> src [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], constant float4 &P [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1 / float2(src.get_width(), src.get_height()), uv = (float2(id) + 0.5) / float2(out.get_width(), out.get_height()); float3 c = 0; float w = 0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { float3 q = src.sample(s, uv + float2(x, y) * px * 1.5).rgb; if (P.x > 0) { q *= P.y; float m = max(q.r, max(q.g, q.b)); q *= sat((m - P.x) / max(m, 1e-4)); q = min(q, 24.0); } float k = (x == 0 ? 2 : 1) * (y == 0 ? 2 : 1); if (P.x > 0) k /= 1 + max(q.r, max(q.g, q.b)); c += q * k; w += k; }
    out.write(float4(c / w, 1), id);
}
kernel void bloomUp(texture2d<float> small [[texture(0)]], texture2d<float> same [[texture(1)]], texture2d<float, access::write> out [[texture(2)]], uint2 id [[thread_position_in_grid]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1 / float2(small.get_width(), small.get_height()), uv = (float2(id) + 0.5) / float2(out.get_width(), out.get_height()); float3 c = 0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) c += small.sample(s, uv + float2(x, y) * px).rgb * ((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1)); out.write(float4(c / 16 * 0.9 + same.read(id).rgb, 1), id);
}

static float3 aces(float3 v) { v = float3x3(float3(.59719,.07600,.02840), float3(.35458,.90834,.13383), float3(.04823,.01566,.83777)) * v; v = (v * (v + .0245786) - .000090537) / (v * (.983729 * v + .4329510) + .238081);
    return saturate(float3x3(float3(1.60475,-.10208,-.00327), float3(-.53108,1.10813,-.07276), float3(-.07367,-.00605,1.07602)) * v); }
static float3 encode(float3 c) { return select(1.055 * pow(max(c, 1e-5), 1 / 2.4) - .055, c * 12.92, c <= .0031308); }

fragment float4 finalFragment(Quad in [[stage_in]], constant FrameU &F [[buffer(2)]], texture2d<float> picture [[texture(0)]], texture2d<float> bloom [[texture(1)]], texture2d<uint> ids [[texture(2)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float4 c = picture.sample(s, in.uv); float a = sat(c.a); float3 hdr = c.rgb / max(a, 1e-3), o = a < 0.002 ? float3(0) : encode(aces(hdr * F.light.x)); o = saturate((o - 0.5) * F.bg1.w + 0.5);
    float2 d = (in.uv - float2(0.5, 0.48)) * float2(F.look.w, 1); float3 back = mix(F.bg0.rgb, F.bg1.rgb, smoothstep(0.0, 0.95, length(d))); float3 mixd = o * a + back * (1 - a), glow = bloom.sample(s, in.uv).rgb * F.look.y;
    if (a < 0.02) glow += c.rgb * F.light.x; float3 g = encode(1 - exp(-glow)); mixd = 1 - (1 - mixd) * (1 - g); float3 cut = 1 - (1 - o * a) * (1 - g * max(a, max(g.r, max(g.g, g.b)))); float line = 0;
    if (F.accent.w > 0) { int2 p = int2(in.uv * F.viewport.xy), hi = int2(F.viewport.xy) - 1; bool here = ids.read(uint2(clamp(p, 0, hi))).r >> 31; if (!here) { for (int i = 0; i < 16; i++) { float t = i * PI / 8, r = F.accent.w; int2 q = p + int2(round(float2(cos(t), sin(t)) * r)); if (ids.read(uint2(clamp(q, 0, hi))).r >> 31) line += i % 2 ? 1 : 0.8; } line = sat(line / 3); } }
    mixd = mix(mixd, F.accent.rgb, line); mixd += (hash(in.position.xy) - 0.5) / 255 * 1.4;
    if (F.bg0.w > 0.5) { float alpha = max(max(a, line), max(g.r, max(g.g, g.b))); return float4(mix(cut, F.accent.rgb, line), alpha); }
    return float4(mixd, 1);
}
