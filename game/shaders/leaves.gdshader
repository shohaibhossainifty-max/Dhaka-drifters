shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp(VERTEX.y * 0.12, 0.0, 1.2);
	VERTEX.x += sin(TIME * 1.3 + wp.x * 0.4 + wp.z * 0.3) * 0.09 * k;
	VERTEX.z += cos(TIME * 1.7 + wp.z * 0.5) * 0.06 * k + sin(TIME * 4.0 + wp.x * 3.0) * 0.012 * k;
}
void fragment() {
	vec4 c = texture(tex, UV);
	float g = dot(c.rgb, vec3(0.3, 0.6, 0.1)); vec3 k = mix(vec3(g), c.rgb, 0.86) * 0.62;
	ALBEDO = k; ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.8; SPECULAR = 0.2; BACKLIGHT = k * vec3(1.05, 1.0, 0.45) * 0.75;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
