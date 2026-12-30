extends RefCounted
## The live picture behind the menu: the player's rickshaw in front of the start gate, a slow camera, lamps and dust.

const Look := preload("res://scripts/ui_theme.gd")
const SPOT := 10.0                 # metres after the start line
var angle := 0.55
var shift := -1.0                  # moves the rickshaw to the right of the buttons
var want_shift := -1.0
var near := 5.6
var want_near := 5.6
var _time := 0.0
var _lamps: Node3D
var _dust: GPUParticles3D

func place(main: Node3D, hero: Node3D, track: RefCounted) -> void:
	hero.position = track.place(SPOT, 0.0); hero.idx = int(SPOT / track.ds); hero.s = SPOT; hero.lat = 0.0; var d: Vector3 = track.dir(SPOT); hero.yaw = atan2(d.x, d.z); hero._pose(0.0); hero.reset_physics_interpolation()
	_lamps = Node3D.new(); hero.add_child(_lamps)               # dies with the rickshaw
	var h := SpotLight3D.new(); h.position = Vector3(0, 1.02, 1.05); h.rotation = Vector3(0.12, PI, 0); h.light_color = Color(1.0, 0.86, 0.58); h.light_energy = 5.0; h.spot_range = 13.0; h.spot_angle = 26.0; _lamps.add_child(h)
	for x: float in [-0.5, 0.5]: var r := OmniLight3D.new(); r.position = Vector3(x, 0.55, -1.25); r.light_color = Color(1.0, 0.10, 0.05); r.light_energy = 0.35; r.omni_range = 1.5; _lamps.add_child(r)
	if _dust == null:
		_dust = GPUParticles3D.new(); _dust.amount = 70; _dust.lifetime = 7.0; _dust.preprocess = 7.0; _dust.visibility_aabb = AABB(Vector3(-9, -1, -9), Vector3(18, 6, 18)); var p := ParticleProcessMaterial.new(); p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(6, 0.9, 6); p.direction = Vector3(1, 0.1, 0.3); p.spread = 25; p.initial_velocity_min = 0.1; p.initial_velocity_max = 0.4; p.gravity = Vector3(0, 0.01, 0); p.scale_min = 0.4; p.scale_max = 1.3
		var g := Gradient.new(); g.set_color(0, Color(1, 0.9, 0.7, 0)); g.set_color(1, Color(1, 0.9, 0.7, 0)); g.add_point(0.4, Color(1, 0.9, 0.7, 0.42)); var gt := GradientTexture1D.new(); gt.gradient = g; p.color_ramp = gt; _dust.process_material = p
		var q := QuadMesh.new(); q.size = Vector2(0.028, 0.028); var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; m.distance_fade_min_distance = 1.5; m.distance_fade_max_distance = 3.5; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_texture = Look.dot(16, Color.WHITE); q.material = m; _dust.draw_pass_1 = q; main.add_child(_dust)
	_dust.position = hero.position + Vector3(0, 1.1, 0); _dust.emitting = true; _dust.visible = true

func leave() -> void:
	if _dust: _dust.emitting = false; _dust.visible = false

func step(dt: float, cam: Camera3D, hero: Node3D, moving: bool) -> void:
	_time += dt
	if moving: angle += dt * Look.ORBIT
	var k: float = 1.0 - exp(-dt * 4.5); shift = lerpf(shift, want_shift, k); near = lerpf(near, want_near, k)
	var a: float = hero.yaw + angle; var o: Vector3 = hero.global_position + Vector3(0, 0.95, 0); cam.fov = 46.0; cam.h_offset = shift
	cam.global_position = o + Vector3(sin(a), 0, cos(a)) * near + Vector3(0, 0.35 + 0.30 * sin(_time * 0.21), 0); cam.look_at(o + Vector3(0, 0.05, 0))
