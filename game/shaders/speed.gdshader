shader_type canvas_item;
// Speed: the edges of the picture smear outwards and thin streaks fly past
uniform sampler2D screen : hint_screen_texture, filter_linear; uniform float amount = 0.0; uniform float clock = 0.0;
float h(float x) { return fract(sin(x * 91.7) * 4375.5); }
void fragment() {
	vec2 c = SCREEN_UV - vec2(0.5, 0.52); float r = length(c * vec2(1.25, 1.0)); float e = smoothstep(0.22, 0.72, r) * amount; vec3 k = vec3(0.0);
	for (int i = 0; i < 7; i++) { k += textureLod(screen, SCREEN_UV - c * float(i) * 0.011 * e, 0.0).rgb; }
	k /= 7.0; float a = atan(c.y, c.x) * 26.0; float id = floor(a); float t = fract(h(id) + clock * (1.4 + h(id + 3.0))); float w = smoothstep(0.5, 0.0, abs(fract(a) - 0.5) * (2.2 + 3.0 * h(id + 9.0)));
	float s = w * step(0.62, h(id + floor(h(id) + clock * (1.4 + h(id + 3.0))))) * smoothstep(0.16, 0.0, abs(r - 0.30 - t * 0.75)) * e;
	COLOR = vec4(k + vec3(1.0, 0.97, 0.88) * s * 0.30, 1.0);
}
