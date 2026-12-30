shader_type spatial;
// Scanned surfaces laid out in world metres, two mixed by noise, with stains. "painted" keeps the original picture and only wears it.
uniform sampler2D a_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D a_rgh : filter_linear_mipmap, repeat_enable;
uniform sampler2D b_rgh : filter_linear_mipmap, repeat_enable;
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float size_a = 3.0; uniform float size_b = 3.0; uniform float amount = 0.0; uniform vec4 tint : source_color = vec4(1.0); uniform float grime = 0.3; uniform float painted = 0.0; uniform bool walls = false; uniform float dry = 0.45;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 n = normalize(wn); vec3 an = abs(n); vec2 p; vec3 tx; vec3 ty;
	if (an.y > 0.6) { p = wp.xz; tx = vec3(1.0, 0.0, 0.0); ty = vec3(0.0, 0.0, -1.0); } else if (an.x > an.z) { p = vec2(wp.z, -wp.y); tx = vec3(0.0, 0.0, 1.0); ty = vec3(0.0, 1.0, 0.0); } else { p = vec2(wp.x, -wp.y); tx = vec3(1.0, 0.0, 0.0); ty = vec3(0.0, 1.0, 0.0); }
	float big = texture(noise, wp.xz * 0.011 + wp.y * 0.007).r; float mid = texture(noise, p * 0.071).r; float fine = texture(noise, p * 0.31).r;
	float k = amount > 0.0 ? smoothstep(0.62 - amount * 0.45, 0.78 - amount * 0.45, big * 0.6 + mid * 0.4) : 0.0;
	vec2 ua = p / size_a; vec2 ub = p / size_b;
	vec3 c = texture(a_col, ua).rgb; vec3 m = texture(a_nor, ua).rgb; float r = texture(a_rgh, ua).r;
	if (dry > 0.5) { c = mix(textureLod(a_col, ua, 6.0).rgb, c, 0.42); m = mix(textureLod(a_nor, ua, 5.0).rgb, m, 0.5); }                      // fewer bright specks in the asphalt, they look like grain
	if (amount > 0.0) { c = mix(c, texture(b_col, ub).rgb, k); m = mix(m, texture(b_nor, ub).rgb, k); r = mix(r, texture(b_rgh, ub).r, k); }
	if (painted > 0.5) {
		vec3 av = textureLod(a_col, ua, 9.0).rgb; float d = dot(c, vec3(0.33)) / max(dot(av, vec3(0.33)), 0.01); c = texture(picture, UV).rgb * mix(1.0, d, walls ? 0.45 : 0.75);
	}
	c *= tint.rgb;
	float g = smoothstep(0.42, 0.75, mid * 0.6 + fine * 0.4);                             // stains
	if (walls || an.y < 0.4) { float s = texture(noise, vec2((p.x) * 0.23, p.y * 0.012)).r; g = max(g * 0.7, smoothstep(0.50, 0.74, s)); }   // rain runs down walls
	c = mix(c, c * vec3(0.52, 0.49, 0.44), g * grime); c *= dry > 0.5 ? 0.96 + 0.08 * big : 0.86 + 0.28 * big;
	float rough = clamp(r, dry, 1.0); float spec = dry > 0.5 ? 0.12 : 0.3; float flat_ = 1.0;
	if (walls) {                                                                          // window glass in the painted fronts mirrors the sky
		vec3 o = texture(picture, UV).rgb; float l = dot(o, vec3(0.33)); float glass = smoothstep(0.075, 0.03, l) * smoothstep(-0.02, 0.01, o.b - o.r + 0.012);
		rough = mix(rough, 0.10, glass); spec = mix(spec, 0.75, glass); flat_ = 1.0 - glass; METALLIC = glass * 0.25; c = mix(c, vec3(0.05, 0.07, 0.09), glass * 0.6);
	}
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = spec;
	vec2 q = (m.xy * 2.0 - 1.0) * (walls ? 0.35 : dry > 0.5 ? 0.35 : 0.8) * flat_; NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + tx * q.x + ty * q.y), 0.0)).xyz);
}
