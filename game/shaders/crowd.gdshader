shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float excite = 1.0;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float ph = o.x * 3.7 + o.z * 2.3; float hop = abs(sin(TIME * (4.0 + fract(ph) * 1.6) + ph));
	float arm = smoothstep(1.25, 1.8, VERTEX.y);
	VERTEX.y += hop * 0.09 * excite * step(0.35, fract(ph * 0.37));
	VERTEX.x += sin(TIME * 5.0 + ph) * 0.07 * arm * excite;
}
void fragment() { ALBEDO = texture(tex, UV).rgb; ROUGHNESS = 0.85; }
