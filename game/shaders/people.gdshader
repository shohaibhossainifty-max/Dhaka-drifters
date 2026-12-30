shader_type spatial;
render_mode cull_disabled;
// People: 9 clips of 8 frames, one row per frame. custom = clip, phase, colour, seed. They look at the player when he comes near: the head turns most, the body a little.
uniform sampler2D clips : filter_nearest, repeat_disable; uniform sampler2D tex : source_color, filter_linear_mipmap;
global uniform vec3 rider;
varying flat vec4 cu;
vec3 at(int v, float clip, float ph) { float f = fract(ph) * 8.0; int a = int(f); int b = (a + 1) % 8; int r = int(clip + 0.5) * 8; return mix(texelFetch(clips, ivec2(v, r + a), 0).xyz, texelFetch(clips, ivec2(v, r + b), 0).xyz, fract(f)); }
float rate(float c) { int i = int(c + 0.5); return i == 0 ? 0.22 : i == 1 ? 1.15 : i == 2 ? 0.95 : i == 3 ? 0.75 : i == 4 ? 0.18 : i == 5 ? 1.1 : i == 6 ? 0.14 : i == 7 ? 0.0 : 1.25; }
void vertex() {
	cu = INSTANCE_CUSTOM; int v = int(UV2.x * 4096.0); vec3 p = at(v, cu.x, TIME * rate(cu.x) * (0.9 + 0.2 * cu.w) + cu.y);
	vec3 d = rider - MODEL_MATRIX[3].xyz; float ds = length(d.xz);
	if (cu.x < 5.5) {
		vec3 l = transpose(mat3(MODEL_MATRIX)) * d; float most = cu.x > 4.5 ? 1.15 : 1.35; float a = clamp(atan(l.x, l.z), -most, most) * (1.0 - smoothstep(24.0, 45.0, ds)) * step(0.12, cu.w);
		float w = smoothstep(1.30, 1.52, p.y); a *= cu.x > 4.5 ? w : 0.35 + 0.65 * w; float cs = cos(a), sn = sin(a);
		p = vec3(p.x * cs + p.z * sn, p.y, -p.x * sn + p.z * cs); NORMAL = vec3(NORMAL.x * cs + NORMAL.z * sn, NORMAL.y, -NORMAL.x * sn + NORMAL.z * cs);
	}
	VERTEX = p;
}
vec3 hue(float h, float s, float v) { vec3 k = abs(fract(vec3(h) + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0; return v * mix(vec3(1.0), clamp(k, 0.0, 1.0), s); }
void fragment() {
	vec4 c = texture(tex, UV); float m = (c.a - 0.2) / 0.8; float top = smoothstep(0.78, 0.92, m); float low = smoothstep(0.4, 0.55, m) * (1.0 - top); float g = dot(c.rgb, vec3(0.33));
	vec3 k = c.rgb; float s2 = fract(cu.w * 7.3);
	if (cu.w > 0.25) k = mix(k, hue(cu.z, 0.25 + 0.55 * s2, 0.25 + 0.65 * fract(cu.z * 5.1)) * (0.45 + g * 0.9), top);
	k = mix(k, k * mix(vec3(0.35, 0.33, 0.32), vec3(1.0, 0.95, 0.85), s2), low * 0.8);
	ALBEDO = k; ROUGHNESS = 0.85; SPECULAR = 0.2; if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
}
