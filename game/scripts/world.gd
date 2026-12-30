extends RefCounted
## Light, sky, water, leaves, crowd and boats. Changes the imported materials once at the start.

const SUN := Vector3(-0.88, 0.40, 0.32)

static func build(main: Node3D) -> void:
	var sun := DirectionalLight3D.new(); sun.name = "Sun"; main.add_child(sun); sun.look_at_from_position(SUN * 10, Vector3.ZERO)
	sun.light_color = Color(1.0, 0.86, 0.69); sun.light_energy = 1.55; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 170; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_split_1 = 0.17; sun.directional_shadow_blend_splits = true; sun.directional_shadow_fade_start = 0.85; sun.shadow_blur = 1.4; sun.light_angular_distance = 0.0; sun.shadow_bias = 0.04; sun.shadow_normal_bias = 1.0
	var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/sky.gdshader"); sm.set_shader_parameter("sun_dir", SUN); sky.sky_material = sm; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.70; e.tonemap_mode = Environment.TONE_MAPPER_ACES; e.tonemap_white = 6.5; e.tonemap_exposure = 0.98
	e.ssr_enabled = true; e.ssr_max_steps = 40; e.ssr_fade_in = 0.1; e.ssr_fade_out = 1.6; e.ssr_depth_tolerance = 0.6
	e.ssil_enabled = true; e.ssil_radius = 5.0; e.ssil_intensity = 1.1; 
	e.ssao_enabled = true; e.ssao_radius = 1.6; e.ssao_intensity = 2.1; e.ssao_light_affect = 0.12; e.glow_enabled = true; e.glow_intensity = 0.35; e.glow_bloom = 0.03
	e.fog_enabled = true; e.fog_light_color = Color(0.70, 0.75, 0.80); e.fog_density = 0.00062; e.fog_sun_scatter = 0.03; e.fog_sky_affect = 0.0; e.fog_aerial_perspective = 0.35; e.adjustment_enabled = true; e.adjustment_saturation = 1.10; e.adjustment_contrast = 1.03
	var we := WorldEnvironment.new(); we.environment = e; main.add_child(we)
	var done := {}
	for mi: MeshInstance3D in main.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if nm.begins_with("Power_Lines"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or done.has(m): 
				continue
			done[m] = true
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m == null: continue
			var r: Material = _swap(m)
			if r: mi.set_surface_override_material(i, r)

static var _made := {}
static func _swap(m: Material) -> Material:
	var k := m.resource_name
	if _made.has(k): return _made[k]
	var out: ShaderMaterial = null
	if SURF.has(k) or k.begins_with("M_Facade") or k == "M_Shops": out = _surf(m, k)
	elif k in ["M_Leaves", "M_Flowers", "M_Palm"]: out = _tex(m, "leaves")
	elif k.begins_with("M_Crowd"): out = _tex(m, "crowd")
	elif k == "M_Water":
		out = ShaderMaterial.new(); out.shader = load("res://shaders/water.gdshader")
		var nt := NoiseTexture2D.new(); nt.seamless = true; nt.as_normal_map = true; nt.bump_strength = 5.0; nt.width = 512; nt.height = 512; nt.generate_mipmaps = true; var fn := FastNoiseLite.new(); fn.frequency = 0.018; fn.fractal_octaves = 4; nt.noise = fn; out.set_shader_parameter("waves", nt)
		if _noise == null: surf("asphalt_04", 1.0, "", 1.0, 0.0, Color.WHITE, 0.0)
		var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nature/water.json")); var im := Image.create_from_data(int(w.w), int(w.h), false, Image.FORMAT_R8, FileAccess.get_file_as_bytes("res://nature/shore.bin"))
		out.set_shader_parameter("shore", ImageTexture.create_from_image(im)); out.set_shader_parameter("area", Vector4(w.x0 - w.step * 0.5, w.y0 - w.step * 0.5, w.w * w.step, w.h * w.step)); out.set_shader_parameter("blotch", _noise); out.set_shader_parameter("mud", load("res://textures/dirt_floor_diff.jpg"))
	_made[k] = out
	return out

## name: [first scan, metres, second scan, metres, amount of second, tint, keep the painted picture, grime]
const SURF := {
	"M_Asphalt": ["asphalt_04", 5.0, "asphalt_02", 3.6, 0.0, Color(1.10, 1.04, 0.96), 0.0, 0.06], "M_Soil": ["grass_path_2", 4.5, "leafy_grass", 3.2, 0.62, Color(0.62, 0.72, 0.44), 0.0, 0.35], "M_Grass": ["leafy_grass", 3.0, "grass_path_2", 4.5, 0.22, Color(0.50, 0.70, 0.36), 0.0, 0.30],
	"M_Paver": ["concrete_pavement_02", 2.4, "", 1.0, 0.0, Color(1.12, 1.06, 1.0), 0.0, 0.35], "M_Brick": ["red_brick", 1.6, "", 1.0, 0.0, Color(0.90, 0.80, 0.75), 0.0, 0.45], "M_Concrete": ["concrete_wall_008", 3.0, "", 1.0, 0.0, Color(1.05, 1.03, 1.0), 0.0, 0.5], "M_RoofTop": ["brushed_concrete", 3.0, "damaged_plaster", 5.0, 0.3, Color(1.15, 1.10, 1.02), 0.0, 0.6],
	"M_Kerb": ["brushed_concrete", 1.3, "", 1.0, 0.0, Color(0.88, 0.86, 0.82), 1.0, 0.75], "M_KerbY": ["brushed_concrete", 1.3, "", 1.0, 0.0, Color(0.90, 0.88, 0.84), 1.0, 0.65], "M_ArchWhite": ["brushed_concrete", 3.0, "", 1.0, 0.0, Color(1.0, 0.99, 0.97), 1.0, 0.25], "M_TinRoof": ["brushed_concrete", 2.5, "", 1.0, 0.0, Color(0.95, 0.93, 0.9), 1.0, 0.7]}
static var _noise: NoiseTexture2D
static func surf(a: String, sa: float, b: String, sb: float, amount: float, tint: Color, grime: float) -> ShaderMaterial:
	if _noise == null: _noise = NoiseTexture2D.new(); _noise.seamless = true; _noise.generate_mipmaps = true; _noise.width = 512; _noise.height = 512; var f := FastNoiseLite.new(); f.frequency = 0.012; f.fractal_octaves = 5; _noise.noise = f
	var o := ShaderMaterial.new(); o.shader = load("res://shaders/surface.gdshader"); var t := "res://textures/%s_%s.jpg"
	for e: Array in [["a", a], ["b", b if b != "" else a]]: o.set_shader_parameter(e[0] + "_col", load(t % [e[1], "diff"])); o.set_shader_parameter(e[0] + "_nor", load(t % [e[1], "nor_gl"])); o.set_shader_parameter(e[0] + "_rgh", load(t % [e[1], "rough"]))
	o.set_shader_parameter("size_a", sa); o.set_shader_parameter("size_b", sb); o.set_shader_parameter("amount", amount); o.set_shader_parameter("tint", tint); o.set_shader_parameter("grime", grime); o.set_shader_parameter("noise", _noise); return o
static func _surf(m: Material, k: String) -> ShaderMaterial:
	var e: Array = SURF[k] if SURF.has(k) else ["damaged_plaster", 4.5, "", 1.0, 0.0, Color(1.02, 1.01, 0.99), 1.0, 0.38]
	var o := surf(e[0], e[1], e[2], e[3], e[4], e[5], e[7]); var b := m as BaseMaterial3D
	if k == "M_Asphalt": o.set_shader_parameter("dry", 0.85)              # the user wants no water on the road: matt, no shine
	if e[6] > 0: o.set_shader_parameter("painted", 1.0); o.set_shader_parameter("walls", k.begins_with("M_Facade") or k == "M_Shops"); if b.albedo_texture: o.set_shader_parameter("picture", b.albedo_texture)
	return o

static func _tex(m: Material, sh: String) -> ShaderMaterial:
	var s := ShaderMaterial.new(); s.shader = load("res://shaders/%s.gdshader" % sh); s.set_shader_parameter("tex", (m as BaseMaterial3D).albedo_texture); return s

## Boats follow one closed loop up and down the middle of the lake: 6 water taxis and 3 lake buses
static func boats(main: Node3D) -> Array:
	var c := Curve3D.new(); var clear := [PackedFloat32Array(), PackedFloat32Array()]; var along := PackedFloat32Array(); var total := 0.0
	var j: Array = JSON.parse_string(FileAccess.get_file_as_string("res://boat_route.json"))
	for i in j.size():
		var p := Vector3(j[i][0], -2.6, j[i][1])
		if i: total += p.distance_to(c.get_point_position(i - 1))
		c.add_point(p); along.append(total); clear[0].append(j[i][2]); clear[1].append(j[i][3])
	var free := func(k: int, d: float) -> float: var i: int = clampi(along.bsearch(d), 1, along.size() - 1); return lerpf(clear[k][i - 1], clear[k][i], clampf((d - along[i - 1]) / (along[i] - along[i - 1]), 0, 1))
	var spot := func(d: float, lat: float) -> Vector3: var q := (c.sample_baked(clampf(d + 1, 0, total)) - c.sample_baked(clampf(d - 1, 0, total))).normalized(); return c.sample_baked(d) + Vector3(q.z, 0, -q.x) * lat
	var out := []
	var ring := _loop(spot, 0.0, total, func(d: float) -> float: return -minf(6, free.call(1, d)), func(d: float) -> float: return minf(6, free.call(0, d)))
	for i in 9: out.append(_boat(main, "Lake_Bus" if i % 3 == 0 else "Water_Taxi", ring, i / 9.0, 3.6))
	return out

static func _loop(spot: Callable, d0: float, d1: float, la: Callable, lb: Callable) -> Curve3D:
	var pts: Array[Vector3] = []; var r0: float = absf(lb.call(d0) - la.call(d0)) / 2; var r1: float = absf(lb.call(d1) - la.call(d1)) / 2; var n: int = int((d1 - d0 - r0 - r1) / 8.0)
	for i in n + 1: var d: float = lerpf(d0 + r0, d1 - r1, i / float(n)); pts.append(spot.call(d, la.call(d)))
	for i in range(1, 8): var t: float = PI * i / 8; pts.append(spot.call(d1 - r1 + sin(t) * r1, lerpf(la.call(d1), lb.call(d1), (1 - cos(t)) / 2)))
	for i in n + 1: var d: float = lerpf(d1 - r1, d0 + r0, i / float(n)); pts.append(spot.call(d, lb.call(d)))
	for i in range(1, 8): var t: float = PI * i / 8; pts.append(spot.call(d0 + r0 - sin(t) * r0, lerpf(lb.call(d0), la.call(d0), (1 - cos(t)) / 2)))
	var c := Curve3D.new(); pts.append(pts[0])
	for p in pts: c.add_point(p)
	return c

static func _boat(main: Node3D, model: String, curve: Curve3D, part: float, speed: float) -> Dictionary:
	var b: Node3D
	if model == "Lake_Bus": b = Node3D.new(); var mi := MeshInstance3D.new(); mi.mesh = preload("res://scripts/nature.gd").mesh("Lake_Bus_near"); b.add_child(mi)
	else: b = (load("res://models/%s.glb" % model) as PackedScene).instantiate()
	main.add_child(b)
	var w := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(46, 15); pm.subdivide_width = 1; w.mesh = pm; w.position = Vector3(-17.0, 0.05, 0); var wm := ShaderMaterial.new(); wm.shader = load("res://shaders/wake.gdshader"); if _noise == null: surf("asphalt_04", 1.0, "", 1.0, 0.0, Color.WHITE, 0.0)
	wm.set_shader_parameter("waves", _noise); w.material_override = wm; w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; b.add_child(w)
	return {node = b, curve = curve, at = curve.get_baked_length() * part, speed = speed, kind = model, wave = main.get_child_count() * 1.7, fresh = true}

static func move_boats(list: Array, dt: float) -> void:
	for b: Dictionary in list:
		var c: Curve3D = b.curve; var ln: float = c.get_baked_length(); var n: Node3D = b.node
		b.at = fposmod(b.at + b.speed * dt, ln); b.wave += dt
		var q := c.sample_baked(fposmod(b.at + 2.5, ln)) - c.sample_baked(fposmod(b.at - 2.5, ln)); var a: float = atan2(-q.z, q.x)
		n.position = c.sample_baked(b.at) + Vector3(0, sin(b.wave * 1.3) * 0.05, 0)
		n.rotation = Vector3(sin(b.wave) * 0.03, a if b.fresh else lerp_angle(n.rotation.y, a, 1.0 - exp(-dt * 1.5)), sin(b.wave * 0.8) * 0.014); b.fresh = false
