shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// A broken place in the asphalt with real-looking depth: the eye ray is followed down into a height field, so walls hide the far floor.
// UV = metres from the middle, x across the road, y along it. Outside the edge only cracks and dust are drawn.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 half_size = vec2(0.8, 0.8);   // half width, half length of the hole
uniform float seed = 0.0; uniform float deep = 0.16; uniform float bend = 0.0;
uniform int kind = 0;                      // 0 gravel, 1 brown earth, 2 muddy water, 3 sunken manhole, 4 worn-off top layer
uniform vec3 sun = vec3(0.4, 0.4, 0.8);    // towards the sun: across, along, up
varying vec2 at;
void vertex() { at = UV; }
float edge(vec2 p) {                       // metres outside the edge, negative inside
	float w = half_size.x; float h = max(half_size.y - w, 0.0); vec2 q = p; q.x -= sin(q.y * 1.3 + seed) * bend;
	q.y -= clamp(q.y, -h, h); if (half_size.y < w) { q.x -= clamp(q.x, -(w - half_size.y), w - half_size.y); w = half_size.y; }
	float n = textureLod(noise, p * 0.13 + seed * 0.37, 1.0).r - 0.5; float f = textureLod(noise, p * 0.55 + seed * 0.11, 0.0).r - 0.5;
	return length(q) - w * 0.86 + n * w * 0.95 + f * 0.16;
}
float floor_at(vec2 p) {                   // depth below the road
	float e = edge(p); float n = textureLod(noise, p * 0.8 + seed, 1.5).r;
	float d = smoothstep(0.02, kind == 4 ? -0.14 : -0.26, e) * 0.72 + smoothstep(-0.15, -0.60, e) * 0.28; return deep * d * (0.80 + 0.35 * n);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5); }
float crack(vec2 p) {                      // distance to the border between broken plates
	p += (textureLod(noise, p * 0.4, 0.0).rg - 0.5) * 0.35; vec2 c = floor(p); vec2 f = fract(p); float a = 9.0; float b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 o = vec2(float(x), float(y)); vec2 r = o + vec2(hash(c + o), hash(c + o + 17.0)) - f; float d = dot(r, r); if (d < a) { b = a; a = d; } else if (d < b) b = d; }
	return sqrt(b) - sqrt(a);
}
void fragment() {
	vec3 t = normalize(TANGENT); vec3 b = normalize(BINORMAL); vec3 up = normalize(NORMAL); vec3 v = -normalize(VIEW);
	vec3 ray = vec3(dot(v, t), dot(v, b), dot(v, up)); ray /= max(-ray.z, 0.10);        // metres sideways for each metre down
	vec2 p = at; float z = 0.0; float e0 = edge(at); float step_ = deep * 1.15 / 14.0;
	if (e0 < 0.03) {
		for (int i = 0; i < 14; i++) { if (floor_at(at + ray.xy * (z + step_)) < z + step_) break; z += step_; }
		float lo = z; float hi = z + step_; for (int i = 0; i < 6; i++) { float mid = (lo + hi) * 0.5; if (floor_at(at + ray.xy * mid) < mid) hi = mid; else lo = mid; }   // exact place, otherwise the walls show stripes
		z = lo; p = at + ray.xy * z;
	}
	float e = edge(p); float h = floor_at(p); vec2 ex = vec2(0.03, 0.0); vec3 n = normalize(vec3(floor_at(p + ex.xy) - h, floor_at(p + ex.yx) - h, 0.03));
	vec3 g = textureGrad(gravel, p * 0.9 + seed, dFdx(at) * 0.9, dFdy(at) * 0.9).rgb; float gl = dot(g, vec3(0.33)); float spots = textureLod(noise, p * 3.1 + seed, 0.0).r; vec3 c;
	vec3 stone = mix(vec3(0.16, 0.14, 0.12), vec3(0.52, 0.47, 0.40), smoothstep(0.35, 0.65, spots)) * (0.55 + gl);
	vec3 earth = mix(vec3(0.20, 0.13, 0.08), vec3(0.42, 0.29, 0.18), spots) * (0.6 + gl);
	c = kind == 1 ? earth : kind == 4 ? mix(stone, earth, 0.35) : mix(stone, earth, 0.2);
	float tar = smoothstep(deep * 0.42, deep * 0.12, h); c = mix(c, vec3(0.025, 0.024, 0.026) + 0.05 * spots, tar);   // the cut layer of asphalt is black
	float shade_ = 0.0; for (int i = 1; i <= 5; i++) { float k = float(i) * 0.05; shade_ = max(shade_, smoothstep(0.0, 0.035, h - k * sun.z / max(length(sun.xy), 0.2) * 1.0 - floor_at(p + normalize(sun.xy) * k))); }
	c *= mix(1.0, 0.42, shade_) * mix(1.0, 0.62, smoothstep(0.0, deep, h)); float rough = 0.95; float spec = 0.2; float a = 1.0; if (h > deep * 0.5) c *= 1.35; vec3 nn = normalize(t * n.x + b * n.y + up * n.z * 1.2);
	if (kind == 2 && h > deep * 0.60) { float w = smoothstep(deep * 0.60, deep * 0.66, h); c = mix(c, vec3(0.30, 0.235, 0.155), w); rough = mix(rough, 0.07, w); spec = mix(spec, 0.5, w); nn = normalize(mix(nn, up, w)); }
	if (kind == 3) { float r = length(p); float w = smoothstep(0.37, 0.355, r); vec2 q = abs(fract(p * 11.0) - 0.5); float bump = smoothstep(0.30, 0.22, max(q.x, q.y)); float ring = smoothstep(0.02, 0.0, abs(r - 0.325)); c = mix(c, vec3(0.20, 0.185, 0.17) * (0.55 + 0.6 * bump) + ring * 0.12 + spots * 0.05, w); rough = mix(rough, 0.55, w); nn = normalize(mix(nn, up, w)); }
	if (e0 > 0.0) {                                                                      // around the hole: broken plates, cracks, dust
		float fade = smoothstep(1.05, 0.05, e0 * (kind == 4 ? 1.6 : 1.0)); float wide = mix(0.02, 0.085, fade); float k = smoothstep(wide, wide * 0.35, crack(at * 2.7 + seed)) * step(0.12, fade);
		float dust = smoothstep(0.55, 0.0, e0) * (0.35 + 0.5 * textureLod(noise, at * 0.7 + seed, 0.0).r); float rim = smoothstep(0.05, 0.0, e0);
		c = mix(mix(vec3(0.44, 0.38, 0.30) * (0.7 + 0.5 * gl), vec3(0.03, 0.03, 0.032), k), vec3(0.05, 0.048, 0.046), rim); a = max(max(dust * 0.62, k * 0.92 * fade), rim); nn = up;
	}
	ALBEDO = c; ALPHA = a; ROUGHNESS = rough; SPECULAR = spec; NORMAL = nn;
}
