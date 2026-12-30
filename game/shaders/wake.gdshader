shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D waves : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float b = 1.0 - UV.x; float y = abs(UV.y - 0.5) * 2.0; float e = 0.20 + b * 0.62;                 // b = 0 at the bow, 1 far behind
	float n = texture(waves, wp.xz * 0.22 + vec2(TIME * 0.03, 0.0)).r * 0.6 + texture(waves, wp.xz * 0.71 - vec2(0.0, TIME * 0.05)).r * 0.4;
	float fade = pow(max(1.0 - b, 0.0), 1.6) * smoothstep(0.10, 0.30, b);
	float arm = smoothstep(0.05 + 0.13 * b, 0.0, abs(y - e)) * fade; float churn = smoothstep(0.26, 0.0, y) * smoothstep(0.42, 0.52, b) * pow(max(1.0 - b, 0.0), 1.2) * 1.5;
	ALBEDO = vec3(0.70, 0.79, 0.77); ALPHA = clamp((arm * 0.8 + churn) * smoothstep(0.40, 0.68, n + (arm + churn) * 0.12), 0.0, 0.5); ROUGHNESS = 0.5;
}
