shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 1.0; uniform vec4 tint : source_color = vec4(1.0);
varying float seed; varying float deep; varying float high;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; seed = fract(sin(dot(o.xz, vec2(12.99, 78.23))) * 437.5);
	high = clamp(VERTEX.y * 0.10, 0.0, 1.0); deep = VERTEX.y > 1.8 ? smoothstep(0.2, 2.6, length(VERTEX.xz)) : 1.0;      // leaves near the trunk get less light
	float k = clamp(VERTEX.y * 0.11, 0.0, 1.1) * wind; vec3 w = o + VERTEX;
	VERTEX.x += (sin(TIME * 1.1 + o.x * 0.07) * 0.08 + sin(TIME * 2.6 + w.x * 0.9 + w.y) * 0.035) * k; VERTEX.z += (cos(TIME * 1.4 + o.z * 0.06) * 0.06 + sin(TIME * 3.1 + w.z * 1.1) * 0.03) * k;
}
void fragment() {
	vec4 c = texture(tex, UV); float lod = max(length(fwidth(UV)) * 700.0, 1.0);
	ALPHA = clamp(c.a * (1.0 + 0.12 * log2(lod)), 0.0, 1.0); ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 k = c.rgb * tint.rgb * COLOR.rgb * mix(vec3(0.80, 0.86, 0.80), vec3(1.08, 1.02, 0.86), seed); k *= mix(vec3(0.62, 0.70, 0.66), vec3(1.0), deep) * mix(0.95, 1.30, high); ALBEDO = k; ROUGHNESS = 0.62; SPECULAR = 0.30; BACKLIGHT = k * vec3(1.05, 1.0, 0.42) * 0.85 * deep; AO = mix(0.65, 1.0, deep);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
