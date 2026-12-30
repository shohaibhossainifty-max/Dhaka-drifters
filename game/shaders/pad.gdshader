shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void fragment() {
	float y = UV.y * 4.0 + abs(UV.x - 0.5) * 1.6 + TIME * 2.6; float a = smoothstep(0.42, 0.50, fract(y)) * smoothstep(1.0, 0.92, fract(y)); float e = smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x); float rim = 1.0 - smoothstep(0.02, 0.05, min(UV.x, 1.0 - UV.x));
	ALBEDO = mix(vec3(1.0, 0.33, 0.02), vec3(1.0, 0.80, 0.10), fract(y)) * 1.7; ALPHA = clamp(a * e + rim, 0.0, 1.0) * 0.92 * smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.92, UV.y);
}
