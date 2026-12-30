shader_type canvas_item;
// Colour grading, the last step of the picture. No noise and no sharpening (the user wants no grain), white stays below the old limit.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 1.0;
uniform float contrast = 0.30;      // 0 = straight, 1 = full S curve
uniform float vibrance = 0.42;      // pale colours gain more than strong ones
const vec3 LUM = vec3(0.2126, 0.7152, 0.0722);
void fragment() {
	vec3 o = textureLod(screen, SCREEN_UV, 0.0).rgb, k = o;
	// grey things (road, concrete, clouds) lose their purple tint
	float hi = max(k.r, max(k.g, k.b)), lo = min(k.r, min(k.g, k.b)), sat = (hi - lo) / max(hi, 0.001);
	float grey = 1.0 - smoothstep(0.10, 0.32, sat); k.g += max(0.0, (k.r + k.b) * 0.5 - k.g) * 0.75 * grey;
	// deeper darks and clearer lights, on the brightness only so that colours do not shift
	float l = dot(k, LUM), x = clamp((l - 0.022) / 0.978, 0.0, 1.0), c = mix(x, x * x * (3.0 - 2.0 * x), contrast); c = mix(c, x, smoothstep(0.62, 0.95, x) * 0.75); k *= c / max(l, 0.001);
	// cool shade, warm sunlight
	k *= mix(vec3(0.97, 1.0, 1.04), vec3(1.018, 1.003, 0.972), smoothstep(0.12, 0.62, c));
	// vibrance: weaker for skin and brick, stronger for sky, water and leaves
	l = dot(k, LUM); float warm = smoothstep(0.0, 0.25, k.r - k.b) * step(k.g, k.r);
	k = mix(vec3(l), k, 1.0 + vibrance * (1.0 - smoothstep(0.15, 0.85, sat)) * (1.0 - 0.6 * warm) * smoothstep(0.03, 0.14, sat));
	vec2 v = SCREEN_UV - 0.5; k *= 1.0 - dot(v, v) * 0.24;
	COLOR = vec4(mix(o, clamp(k, 0.0, 1.0), strength), 1.0);
}
