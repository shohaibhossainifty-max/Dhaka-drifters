shader_type canvas_item;
// Frosted dark glass with two cut corners
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.03, 0.05, 0.07, 0.74);
uniform vec4 edge : source_color = vec4(1.0, 0.78, 0.17, 0.9);
uniform vec2 size = vec2(100.0);
uniform float cut = 26.0;
void fragment() {
	vec2 p = UV * size; float a = p.x + p.y; float b = (size.x - p.x) + (size.y - p.y); float d = min(a, b) - cut;
	vec3 s = vec3(0.0); vec2 px = SCREEN_PIXEL_SIZE * 5.0;
	for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) s += textureLod(screen, SCREEN_UV + vec2(float(i), float(j)) * px, 3.0).rgb / 9.0;
	float line = step(p.y, 3.0) * step(p.x, size.x * 0.35) + step(0.0, d) * step(d, 4.0) * step(a, b);
	COLOR = vec4(mix(mix(s, tint.rgb, tint.a), edge.rgb, clamp(line, 0.0, 1.0) * edge.a), smoothstep(-1.0, 0.5, d) * COLOR.a);
}
