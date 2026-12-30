shader_type spatial;
render_mode cull_disabled;
uniform float flap = 1.0; uniform vec4 col : source_color = vec4(1.0);
// custom = radius, phase, speed, height
void vertex() {
	vec4 c = INSTANCE_CUSTOM; float t = TIME * c.z + c.y * 6.283; float r = c.x * (1.0 + 0.25 * sin(t * 0.37 + c.y * 9.0)); float gl = smoothstep(-0.2, 0.5, sin(TIME * 0.5 + c.y * 20.0));
	vec3 p = VERTEX; p.y += abs(p.x) * sin(TIME * 7.0 + c.y * 30.0) * 0.75 * flap * mix(0.12, 1.0, gl) + (flap < 0.5 ? sin(TIME * 1.7 + c.y * 20.0) * 0.02 : 0.0);
	float s = sign(c.z); float a = -t + (s > 0.0 ? 3.14159 : 0.0) ; vec2 f = vec2(cos(a), sin(a));
	p = vec3(p.x * f.x + p.z * f.y, p.y, -p.x * f.y + p.z * f.x); NORMAL = vec3(NORMAL.x * f.x + NORMAL.z * f.y, NORMAL.y, -NORMAL.x * f.y + NORMAL.z * f.x);
	VERTEX = p + vec3(cos(t) * r, c.w + flap * sin(t * 1.3 + c.y * 5.0) * 1.2, sin(t) * r);
}
void fragment() { ALBEDO = col.rgb; ROUGHNESS = 0.8; if (!FRONT_FACING) { NORMAL = -NORMAL; } }
