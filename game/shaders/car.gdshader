shader_type spatial;
// tex: windows, lamps, trim. data: red = where and how bright the paint is, green = roughness, blue = metal
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D data : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 paint : source_color = vec3(0.8);
uniform float flake = 0.0;
void fragment() {
	vec3 d = texture(data, UV).rgb;
	ALBEDO = texture(tex, UV).rgb + paint * d.r * 1.15;
	ROUGHNESS = d.g; METALLIC = max(d.b, flake * d.r); SPECULAR = 0.5;
	CLEARCOAT = d.r * 0.6; CLEARCOAT_ROUGHNESS = 0.08;
}
