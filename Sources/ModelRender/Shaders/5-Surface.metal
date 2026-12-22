// The picture: metal/rough surfaces under three lights with soft shadows, the studio around them, the lamp and a muzzle flash.
struct Maps {
    texture2d<float> base [[texture(0)]], mr [[texture(1)]], normal [[texture(2)]], occlusion [[texture(3)]], emissive [[texture(4)]];
    texturecube<float> env [[texture(5)]], diffuse [[texture(6)]]; texture2d<float> table [[texture(7)]], ao [[texture(8)]]; depth2d_array<float> shadow [[texture(9)]];
};
constant float2 disk[16] = { {0.18,0.0},{-0.226,0.207},{0.035,-0.394},{0.284,0.371},{-0.523,-0.092},{0.494,-0.314},{-0.16,0.615},{-0.317,-0.608},{0.683,0.248},{-0.712,0.293},{0.342,-0.732},{0.256,0.808},{-0.763,-0.442},{0.892,-0.199},{-0.546,0.78},{-0.123,-0.976} };

static float shadowAt(depth2d_array<float> map, constant FrameU &F, uint l, float3 p, float3 n, float2 px, float soften) {
    constexpr sampler c(filter::linear, address::clamp_to_edge, compare_func::less_equal), near(filter::nearest, address::clamp_to_edge);
    float nl = dot(n, F.lightDir[l].xyz), texel = F.look.z; float3 q = p + n * (F.center.w * 0.0035 * (1.2 - sat(nl))); float4 h = F.lightVP[l] * float4(q, 1); float2 uv = float2(h.x * 0.5 + 0.5, 0.5 - h.y * 0.5);
    if (any(uv < 0.001) || any(uv > 0.999)) return 1; float z = h.z - 0.0006, r = texel * 1.6;
    float a = ign(px) * 2 * PI; float2x2 R = float2x2(cos(a), sin(a), -sin(a), cos(a));
    if (F.light.z < 0.5) {       // while things move: estimate how far the blocker is to widen the edge
        float w = F.lightDir[l].w * 0.35 * soften, sum = 0, n = 0; for (int i = 0; i < 8; i++) { float b = map.sample(near, uv + R * disk[i * 2] * w * 0.35, l); if (b < z) { sum += b; n += 1; } }
        if (n == 0) return 1; r = clamp((z - sum / n) * w * 1.6, texel * 1.4, texel * 26);
    } else r *= soften;
    float s = 0; for (int i = 0; i < 16; i++) s += map.sample_compare(c, uv + R * disk[i] * r, l, z); return s / 16;
}

static inline float3 fresnel(float3 f0, float vh) { float f = exp2((-5.55473 * vh - 6.98316) * vh); return f0 * (1 - f) + f; }
struct Lit { float3 diffuse = 0, specular = 0; };
static void addLight(thread Lit &o, float3 l, float3 c, float3 n, float3 v, float3 albedo, float3 f0, float a) {
    float nl = sat(dot(n, l)); if (nl <= 0) return; float3 h = normalize(l + v); float nv = max(dot(n, v), 1e-3), nh = sat(dot(n, h)), vh = sat(dot(v, h)), a2 = a * a, d = nh * nh * (a2 - 1) + 1;
    float D = a2 / (PI * d * d), V = 0.5 / max(nl * sqrt(nv * nv * (1 - a2) + a2) + nv * sqrt(nl * nl * (1 - a2) + a2), 1e-5); float3 S = fresnel(f0, vh);
    o.specular += c * nl * D * V * S; o.diffuse += c * nl * albedo / PI;
}

static float4 shade(Varying in, bool front, constant FrameU &F, constant DrawU &D, constant MaterialU &M, Maps T, sampler S) {
    if (cutAway(in.local, D, F)) discard_fragment();
    uint f = M.flags.x; constexpr sampler ls(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float4 base = M.base * in.color; if (f & hasBase) base *= T.base.sample(S, mapUV(M, 0, in.uv, in.uv1));
    if ((f & isMask) && base.a < M.alpha.x) discard_fragment();
    float metal = M.surface.x, rough = M.surface.y, occ = 1; if (f & hasMR) { float4 t = T.mr.sample(S, mapUV(M, 1, in.uv, in.uv1)); rough *= t.g; metal *= t.b; }
    if (f & hasOcclusion) occ = mix(1.0, T.occlusion.sample(S, mapUV(M, 3, in.uv, in.uv1)).r, M.surface.w);
    float3 v = F.camera.w > 0.5 ? F.invView[2].xyz : normalize(F.camera.xyz - in.world), gn = normalize(in.normal); if (!front) gn = -gn; if (dot(gn, v) < 0 && F.camera.w < 0.5) gn = normalize(gn - v * (dot(gn, v) - 1e-3));
    float3 n = gn;
    if (f & hasNormal) { float3 t = normalize(in.tangent.xyz - gn * dot(gn, in.tangent.xyz)), b = cross(gn, t) * in.tangent.w, m = T.normal.sample(S, mapUV(M, 2, in.uv, in.uv1)).xyz * 2 - 1; m.xy *= M.surface.z; n = normalize(t * m.x + b * m.y + gn * m.z); if (any(isnan(n))) n = gn; }
    if (F.look.x > 0 && !(f & (hasBase | hasMR | hasNormal))) {     // bare materials get a little life: mottling and a fine grain
        float k = 1 / F.center.w; float3 q = in.local * k + D.fx.w; float a = noise3(q * 22) * 0.6 + noise3(q * 71) * 0.4, g = noise3(q * 260), e = F.look.x;
        base.rgb *= mix(1.0, 0.72 + 0.56 * a, e * (metal > 0.5 ? 0.75 : 0.5)); rough = clamp(rough + (a - 0.5) * 0.30 * e + (g - 0.5) * 0.06 * e, 0.12, 1.0);
        float3 dn = float3(noise3(q * 48 + 7.1), noise3(q * 48 + 19.7), noise3(q * 48 + 41.3)) - 0.5; n = normalize(n + dn * 0.05 * e);
    }
    // small normal detail that no longer fits in a pixel turns into roughness instead of sparkle
    float3 dx = dfdx(n), dy = dfdy(n); rough = sqrt(sqrt(sat(pow(max(rough, 0.045), 4) + min(0.18, (dot(dx, dx) + dot(dy, dy)) * 0.35))));
    float3 emit = M.emissive.rgb; if (f & hasEmissive) emit *= T.emissive.sample(S, mapUV(M, 4, in.uv, in.uv1)).rgb; if (M.emissive.w > 0.5) emit *= F.lampPos.w;
    if (f & isUnlit) return float4(base.rgb + emit, 1) * (base.a * (1 - D.fx.y));

    float3 albedo = base.rgb * (1 - metal), f0 = mix(float3(0.04), base.rgb, metal); float a = rough * rough, nv = max(dot(n, v), 1e-3); Lit L; float2 px = in.position.xy;
    for (uint l = 0; l < 3; l++) { float3 c = F.lightColor[l].rgb; if (dot(gn, F.lightDir[l].xyz) <= -0.05 || dot(c, c) == 0) continue; addLight(L, F.lightDir[l].xyz, c * shadowAt(T.shadow, F, l, in.world, gn, px, 1), n, v, albedo, f0, a); }
    if (F.lampPos.w > 0) { float3 q = F.lampPos.xyz - in.world; float d2 = dot(q, q), R = F.center.w; float3 l = q / sqrt(d2); float cone = smoothstep(0.86, 0.985, dot(-l, F.lampDir.xyz)); float s = F.lampPos.w * R * R;
        addLight(L, l, F.lampColor.rgb * s * (cone * 2.4 / max(d2, 0.02 * R * R) + 0.012 / max(d2, 0.0012 * R * R) * smoothstep(0.35 * R, 0.0, sqrt(d2))), n, v, albedo, f0, max(a, 0.1)); }
    if (F.flashPos.w > 0) { float3 q = F.flashPos.xyz - in.world; float d2 = dot(q, q), R = F.center.w; addLight(L, q / sqrt(d2), float3(1, 0.72, 0.38) * F.flashPos.w * R * R * 3 / max(d2, 0.01 * R * R), n, v, albedo, f0, max(a, 0.15)); }

    float ao = min(occ, T.ao.sample(ls, px * F.viewport.zw).r);
    float3 ambient = T.diffuse.sample(ls, n).rgb * F.light.y; float amb = ao;
    if (F.light.z > 0.5) { float s = shadowAt(T.shadow, F, 3, in.world, gn, px, 1); amb = mix(4 * max(dot(n, F.lightDir[3].xyz), 0.0) * s * (F.lightDir[3].y < 0 ? 0.75 : 1.06), ao, 0.35) * mix(occ, 1.0, 0.35); }
    float2 ab = T.table.sample(ls, float2(nv, rough)).rg; float3 E = f0 * ab.x + ab.y, single = E, avg = f0 + (1 - f0) / 21; float ess = ab.x + ab.y; float3 multi = single * avg / (1 - avg * (1 - ess)) * (1 - ess);
    float3 refl = T.env.sample(ls, reflect(-v, n), level(rough * 7)).rgb * F.light.y; float so = clamp(pow(nv + ao, exp2(-16 * rough - 1)) - 1 + ao, 0.0, 1.0); so = mix(so, so * so, 0.35);
    float3 c = L.diffuse + L.specular * smoothstep(0.0, 0.35, ao) + ambient * amb * albedo * (1 - E - multi) + (refl * single + ambient * multi) * so + emit;
    float fr = pow(1 - nv, 2.2); c += pow(F.accent.rgb, 2.2) * D.fx.z * (0.05 + 0.55 * fr);
    if (D.fx.y > 0) { float k = 0.03 + 0.42 * fr; return float4(float3(0.42, 0.44, 0.47) * k, k); }
    return float4(c, 1) * base.a;
}
fragment float4 meshFragment(Varying in [[stage_in]], bool front [[front_facing]], constant FrameU &F [[buffer(2)]], constant DrawU &D [[buffer(3)]], constant MaterialU &M [[buffer(4)]], Maps T, sampler S [[sampler(0)]]) { return shade(in, front, F, D, M, T, S); }
fragment float4 meshFragmentOpaque(Varying in [[stage_in]], bool front [[front_facing]], constant FrameU &F [[buffer(2)]], constant DrawU &D [[buffer(3)]], constant MaterialU &M [[buffer(4)]], Maps T, sampler S [[sampler(0)]]) { float4 c = shade(in, front, F, D, M, T, S); return float4(c.rgb / max(c.a, 1e-4), 1); }

// the floor only darkens: shadows of the three lights plus the soft contact shade under the feet
struct FloorV { float4 position [[position]]; float3 world; };
vertex FloorV floorVertex(uint i [[vertex_id]], constant FrameU &F [[buffer(2)]]) { float2 c = float2(i & 1, i >> 1) * 2 - 1; FloorV o; o.world = float3(F.center.x + c.x * F.floorPlane.z, F.floorPlane.x, F.center.z + c.y * F.floorPlane.z); o.position = F.viewProj * float4(o.world, 1); return o; }
fragment PrepassOut floorPrepass(FloorV in [[stage_in]]) { PrepassOut o; o.normal = float4(0, 1, 0, 0); o.id = 0; return o; }
fragment float4 floorFragment(FloorV in [[stage_in]], constant FrameU &F [[buffer(2)]], texture2d<float> ao [[texture(8)]], depth2d_array<float> shadow [[texture(9)]]) {
    constexpr sampler ls(filter::linear); float2 px = in.position.xy; float3 up = float3(0, 1, 0); float k[3]; for (uint l = 0; l < 3; l++) k[l] = shadowAt(shadow, F, l, in.world, up, px, 1.4);
    float c = pow(ao.sample(ls, px * F.viewport.zw).r, 1.5); if (F.light.z > 0.5) { float d = shadowAt(shadow, F, 3, in.world, up, px, 3); float y = F.lightDir[3].y; c = y > 0 ? 1 - (1 - d) * min(y * 4, 4.0) * 0.62 : 1; }
    float a = 1 - (1 - 0.40 * (1 - k[0])) * (1 - 0.16 * (1 - k[1])) * (1 - 0.16 * (1 - k[2])) * c;
    float r = length(in.world.xz - F.center.xz) / F.floorPlane.z; a *= F.floorPlane.y * (1 - smoothstep(0.42, 0.96, r));
    float3 lamp = 0; if (F.lampPos.w > 0) { float3 q = F.lampPos.xyz - in.world; float d2 = dot(q, q); float cone = smoothstep(0.86, 0.985, dot(-normalize(q), F.lampDir.xyz)); lamp = F.lampColor.rgb * cone * F.lampPos.w * F.center.w * F.center.w / d2 * 0.05 * (1 - smoothstep(0.42, 0.96, r)); }
    return float4(float3(0.039, 0.035, 0.031) * 0.05 * a + lamp, a);
}

// light you see by itself: the lamp's beam and the flash at the muzzle
struct GlowV { float4 position [[position]]; float2 uv; float3 world, normal; };
vertex GlowV beamVertex(uint i [[vertex_id]], constant FrameU &F [[buffer(2)]]) {
    uint seg = i / 6, c = i % 6; float s = float(seg + (c == 1 || c == 2 || c == 4)) / 48, h = (c == 2 || c == 4 || c == 5) ? 1 : 0; float3 d = F.lampDir.xyz, t, b; frameOf(d, t, b); float a = s * 2 * PI, R = F.center.w;
    float3 o = t * cos(a) + b * sin(a); GlowV g; g.world = F.lampPos.xyz + d * (h * F.lampDir.w) + o * mix(0.019 * R, 0.31 * R, h) * (F.lampDir.w / R); g.normal = o; g.uv = float2(s, h); g.position = F.viewProj * float4(g.world, 1); return g;
}
fragment float4 beamFragment(GlowV in [[stage_in]], constant FrameU &F [[buffer(2)]]) { float3 v = normalize(F.camera.xyz - in.world); float e = pow(abs(dot(normalize(in.normal), v)), 2.2); return float4(F.lampColor.rgb * F.lampPos.w * e * pow(1 - in.uv.y, 1.8) * 0.055, 0); }
vertex GlowV flashVertex(uint i [[vertex_id]], constant FrameU &F [[buffer(2)]]) {
    float2 c = float2(i & 1, i >> 1) * 2 - 1; float3 r = F.invView[0].xyz, u = F.invView[1].xyz; GlowV g; g.uv = c; g.world = F.flashPos.xyz + F.flashDir.xyz * F.flashDir.w * 0.5 + (r * c.x + u * c.y) * F.flashDir.w; g.normal = 0; g.position = F.viewProj * float4(g.world, 1); return g;
}
fragment float4 flashFragment(GlowV in [[stage_in]], constant FrameU &F [[buffer(2)]]) {
    float r = length(in.uv), a = atan2(in.uv.y, in.uv.x), star = 0.55 + 0.45 * pow(abs(cos(a * 2.5 + F.light.w)), 3); float k = pow(sat(1 - r / star), 2.2) * 9 + exp(-r * r * 26) * 26; return float4(float3(1, 0.62, 0.25) * k * F.flashPos.w, 0);
}
