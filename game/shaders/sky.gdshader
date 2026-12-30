shader_type sky;
uniform vec3 sun_dir = vec3(-0.9, 0.36, 0.3);
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float s = 0.0, a = 0.5; for (int i = 0; i < 6; i++) { s += a * n(p); p = p * 2.03 + 17.1; a *= 0.5; } return s; }
void sky() {
	vec3 d = EYEDIR; float y = max(d.y, 0.0); vec3 sd = normalize(sun_dir); float m = max(dot(d, sd), 0.0);
	vec3 c = mix(mix(vec3(0.58, 0.74, 0.90), vec3(0.95, 0.80, 0.62), m * 0.5 + 0.5 * m * m), vec3(0.07, 0.29, 0.78), pow(y, 0.40));
	c = mix(c, vec3(1.0, 0.68, 0.36), pow(m, 5.0) * 0.36 * (1.0 - y * 0.6));
	if (d.y > 0.015) {
		vec2 p = d.xz / (d.y + 0.12) * 1.5; float a = fbm(p), k = smoothstep(0.50, 0.74, a) * smoothstep(0.015, 0.14, d.y);
		float lit = clamp((a - fbm(p + sd.xz * 0.16)) * 3.0 + 0.62, 0.0, 1.0);
		c = mix(c, mix(vec3(0.50, 0.57, 0.66), vec3(1.20, 1.07, 0.90), lit), k * 0.92);
	}
	c += vec3(1.0, 0.8, 0.5) * (pow(m, 1400.0) * 1.6 + pow(m, 60.0) * 0.08);
	COLOR = mix(c, vec3(0.42, 0.42, 0.38), smoothstep(0.0, -0.12, d.y));
}
