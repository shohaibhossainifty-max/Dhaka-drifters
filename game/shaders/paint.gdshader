shader_type spatial;
// Same painted texture for every rickshaw, with the colours turned round the colour wheel
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic;
uniform float hue = 0.0;
uniform float metal = 1.0;
uniform float rough = 1.0;
uniform float bump_on = 0.0;
render_mode cull_disabled;
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 k = vec3(0.57735); float a = hue * TAU;
	c = c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
	float g = dot(c, vec3(0.3, 0.59, 0.11)); float on = step(0.001, abs(hue));
	c = mix(vec3(g), c, 1.0 - 0.30 * on) * (1.0 - 0.18 * on);
	ALBEDO = clamp(c, 0.0, 1.0);
	vec3 o = texture(orm, UV).rgb; ROUGHNESS = o.g * rough; METALLIC = o.b * metal;
	CLEARCOAT = 0.35 * (1.0 - o.b); CLEARCOAT_ROUGHNESS = 0.22;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(bump, UV).rgb, bump_on);
}
