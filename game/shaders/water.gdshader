shader_type spatial;
// Green, shallow, murky lake. "shore" holds the distance to the bank (0 to 40 m), so the muddy bottom shows near the edge.
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D blotch : repeat_enable, filter_linear_mipmap;
uniform sampler2D mud : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D shore : repeat_disable, filter_linear;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }
vec2 rings(vec2 p, float size, float off) {                                     // fish coming up: circles that spread and fade
	vec2 c = floor(p / size); float a = rnd(c + off); float k = TIME * 0.16 + a * 7.0; float r = rnd(c + floor(k) * 1.7 + off);
	if (r < 0.55) { return vec2(0.0); }
	float t = fract(k); vec2 d = p - (c + 0.3 + 0.4 * vec2(rnd(c + r), rnd(c - r))) * size; float l = length(d); float x = l - t * size * 0.28;
	return d / max(l, 0.01) * sin(x * 13.0) * exp(-abs(x) * 5.0) * (1.0 - t) * 0.22;
}
void fragment() {
	vec2 p = wp.xz; float d = texture(shore, (vec2(p.x, -p.y) - area.xy) / area.zw).r * 40.0; float dist = length(VERTEX); float far = clamp(dist / 260.0, 0.0, 1.0);
	vec2 a = texture(waves, p * 0.060 + vec2(TIME * 0.016, TIME * 0.010)).rg * 2.0 - 1.0; vec2 b = texture(waves, p * 0.019 - vec2(TIME * 0.006, -TIME * 0.009)).rg * 2.0 - 1.0; vec2 c = texture(waves, p * 0.23 + vec2(-TIME * 0.04, TIME * 0.03)).rg * 2.0 - 1.0;
	vec2 s = (a * 0.13 + b * 0.10 + c * 0.06 * (1.0 - far)) * mix(0.45, 1.0, smoothstep(0.0, 9.0, d)) * (1.0 - far * 0.7);
	if (dist < 90.0) { s += (rings(p, 9.0, 0.0) + rings(p + 4.0, 13.0, 5.0)) * (1.0 - dist / 90.0); }
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(s.x, 1.0, s.y)), 0.0)).xyz);
	float n = texture(blotch, p * 0.012).r; float n2 = texture(blotch, p * 0.055 + s * 0.2).r;
	vec3 bottom = texture(mud, p * 0.16 + s * 0.35).rgb * vec3(0.20, 0.36, 0.13);
	vec3 deep = mix(vec3(0.006, 0.094, 0.044), vec3(0.014, 0.125, 0.052), n); vec3 near = vec3(0.045, 0.135, 0.040);
	vec3 col = mix(near, deep, smoothstep(1.0, 17.0, d + n * 6.0)); float see = exp(-max(d - 0.4, 0.0) * 0.34) * 0.80; col = mix(col, bottom, see);
	float algae = smoothstep(0.56, 0.66, n2 * 0.6 + n * 0.55 - smoothstep(3.0, 24.0, d) * 0.22); col = mix(col, vec3(0.060, 0.170, 0.022), algae * 0.55);
	float edge = smoothstep(1.3, 0.2, d) * smoothstep(0.42, 0.60, texture(blotch, p * 0.35 + vec2(TIME * 0.02)).r); col = mix(col, vec3(0.22, 0.30, 0.17), edge * 0.40);
	col *= vec3(1.25, 1.55, 1.35); ALBEDO = col; ROUGHNESS = mix(mix(0.07, 0.20, far), 0.45, algae * 0.6); SPECULAR = mix(0.30, 0.09, sqrt(far));
}
