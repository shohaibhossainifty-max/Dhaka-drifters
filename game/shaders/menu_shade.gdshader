shader_type canvas_item;
// Darker on the left behind the buttons, soft vignette, slanted accent stripes
uniform vec4 accent : source_color = vec4(0.83, 0.13, 0.16, 1.0);
void fragment() {
	vec2 u = UV; float l = 1.0 - smoothstep(0.0, 0.56, u.x + u.y * 0.05); float v = smoothstep(0.45, 1.05, length((u - 0.5) * vec2(1.0, 0.9)));
	float a = clamp(l * 0.80 + v * 0.40 + smoothstep(0.86, 1.0, u.y) * 0.45, 0.0, 0.92); vec3 c = vec3(0.015, 0.02, 0.03);
	float x = u.x * 1.7778 + u.y * 0.16; float s = step(0.018, x) * step(x, 0.026) + step(0.034, x) * step(x, 0.037);
	COLOR = vec4(mix(c, accent.rgb, s), max(a, s * 0.95) * COLOR.a);
}
