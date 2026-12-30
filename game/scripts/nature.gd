extends RefCounted
## Plants, benches, phone towers, birds, ducks and the crowd. Positions come from nature/places.json (scripts/place_nature.py).

const CELL := 60.0
## how far small things are drawn, and the size of their groups
const RANGE := {"Grass": [52.0, 26.0], "Reed": [120.0, 40.0], "Lily": [130.0, 45.0], "Hyacinth": [260.0, 60.0], "Heron": [170.0, 60.0], "Bollard": [150.0, 60.0], "Dog": [120.0, 60.0], "Rod": [90.0, 60.0], "Hoarding": [700.0, 1.0], "Pole": [420.0, 90.0], "Bunting": [420.0, 1.0], "Jetty": [600.0, 1.0], "Fence": [230.0, 60.0], "Shop": [210.0, 60.0], "Tower": [2600.0, 60.0]}
const CLIPS := ["idle", "cheer", "clap", "wave", "film", "walk", "sit"]
static var _meshes := {}
var groups: Array = []            # crowds that can be heard: {at, count}
var people: PackedVector3Array
var _track: RefCounted
var kinds: Array[Mesh] = []
var free_water: Array = []        # open places on the lake away from the boats
var water: PackedVector3Array

## own car models: colours to choose from (name, colour, metal flake)
const PAINT := {"White": [Color("e9e9e6"), 0.0], "Pearl": [Color("d9d3c4"), 0.1], "Silver": [Color("a9adb0"), 0.45], "Grey": [Color("5a5f64"), 0.4], "Black": [Color("121316"), 0.1], "Wine": [Color("4d0f18"), 0.25], "Blue": [Color("16294d"), 0.3]}
const CARS := {"XCorolla": ["White", "Silver", "Wine", "Black"], "Axio": ["Grey", "White", "Blue"], "Allion": ["White", "Black", "Silver"], "Premio": ["Black", "Pearl", "Wine"], "Probox": ["White", "Silver"], "Hiace": ["White", "Silver"]}

static func _cars() -> void:
	var sc: Node = (load("res://cars/Cars.glb") as PackedScene).instantiate(); var k := 0
	var std := {}
	for q: Array in [["C_dark", Color(0.012, 0.012, 0.013), 0.9, 0.0], ["C_tyre", Color(0.10, 0.10, 0.105), 0.85, 0.0], ["C_wheels", Color.WHITE, 0.35, 0.3], ["C_mirror", Color(0.7, 0.75, 0.8), 0.06, 1.0]]:
		var m := StandardMaterial3D.new(); m.albedo_color = q[1]; m.roughness = q[2]; m.metallic = q[3]; std[q[0]] = m
	var sh := StandardMaterial3D.new(); sh.albedo_texture = load("res://cars/shadow.png"); sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sh.render_priority = -1; std.C_shadow = sh
	std.C_wheels.albedo_texture = load("res://cars/wheels.png")
	for car: String in CARS:
		for part: String in ["wheelR", "wheelL"]:
			var w: Mesh = (sc.find_child(car + "_" + part, true, false) as MeshInstance3D).mesh; _meshes[car + "_" + part] = w
			for i in w.get_surface_count(): w.surface_set_material(i, std[w.surface_get_material(i).resource_name])
		for c: String in CARS[car]:
			var s := ShaderMaterial.new(); s.shader = load("res://shaders/car.gdshader"); s.set_shader_parameter("tex", load("res://cars/%s.png" % car)); s.set_shader_parameter("data", load("res://cars/%s_d.png" % car)); s.set_shader_parameter("paint", PAINT[c][0]); s.set_shader_parameter("flake", PAINT[c][1])
			var pn := k if car != "Hiace" else 24 + k % 8; var p := StandardMaterial3D.new(); p.albedo_texture = load("res://cars/plates.png"); p.roughness = 0.5; p.uv1_offset = Vector3((pn % 4) * 0.25, (pn / 4) * 0.125, 0); k += 1
			for part: String in ["near", "far", "body"]:
				var me: Mesh = (sc.find_child(car + "_" + part, true, false) as MeshInstance3D).mesh.duplicate(); _meshes["%s_%s_%s" % [car, c, part]] = me
				for i in me.get_surface_count(): var nm: String = me.surface_get_material(i).resource_name; me.surface_set_material(i, p if nm == "C_plates" else std[nm] if std.has(nm) else s)
	sc.free()

## CNG, small truck and city buses: one picture for each, so one drawing step per vehicle
static func _vehicles() -> void:
	var sc: Node = (load("res://vehicles/Vehicles.glb") as PackedScene).instantiate(); var made := {}
	var sh := StandardMaterial3D.new(); sh.albedo_texture = load("res://cars/shadow.png"); sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sh.render_priority = -1; made.C_shadow = sh
	for f: String in ["vehicles", "bus_red", "bus_blue"]: var s := ShaderMaterial.new(); s.shader = load("res://shaders/car.gdshader"); s.set_shader_parameter("tex", load("res://vehicles/%s.png" % f)); s.set_shader_parameter("data", load("res://vehicles/%s_d.png" % f)); s.set_shader_parameter("paint", Color.BLACK); made["V_" + f] = s
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count(): mi.mesh.surface_set_material(i, made[mi.mesh.surface_get_material(i).resource_name])
		_meshes[String(mi.name)] = mi.mesh
	sc.free()

static func mesh(nm: String) -> Mesh:
	if _meshes.is_empty():
		var made := {}
		for f: String in ["Nature", "Props"]:
			var sc: Node = (load("res://nature/%s.glb" % f) as PackedScene).instantiate()
			for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
				for i in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(i) as BaseMaterial3D; var k := m.resource_name
					if not made.has(k): made[k] = _material(k, m)
					mi.mesh.surface_set_material(i, made[k])
				_meshes[String(mi.name)] = mi.mesh
			sc.free()
		_cars(); _vehicles()
	return _meshes[nm]

static func _material(k: String, m: BaseMaterial3D) -> Material:
	if k in ["N_bark", "N_palmbark"]: var b := StandardMaterial3D.new(); var f: String = "bark_brown_02" if k == "N_bark" else "palm_tree_bark"; b.albedo_texture = load("res://textures/%s_diff.jpg" % f); b.normal_enabled = true; b.normal_texture = load("res://textures/%s_nor_gl.jpg" % f); b.albedo_color = Color(0.85, 0.8, 0.75); b.roughness = 0.95; return b
	if k == "N_stone": return preload("res://scripts/world.gd").surf("concrete_wall_008", 2.0, "", 1.0, 0.0, Color(1.1, 1.08, 1.04), 0.5)
	if k.begins_with("N_") and ResourceLoader.exists("res://nature/%s.png" % k.substr(2)): var s := ShaderMaterial.new(); s.shader = load("res://shaders/plant.gdshader"); s.set_shader_parameter("tex", load("res://nature/%s.png" % k.substr(2))); s.set_shader_parameter("wind", 0.0 if k == "N_hyacinth" else 1.0); return s
	if k in ["P_boards", "P_rick"]: m.albedo_texture = load("res://nature/boards.png" if k == "P_boards" else "res://models/Rickshaw_LOD0_Rickshaw_BaseColor.png"); m.albedo_color = Color.WHITE
	if k == "B_sign": m.albedo_texture = load("res://nature/lakebus_sign.png"); m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = false; return m

## The same group twice: with shadow close by, without shadow further away
func _multi2(main: Node3D, me: Mesh, xf: Array, cu: Array, near: float, far: float, margin := 0.0) -> void:
	var a := _multi(main, me, xf, cu, 0, minf(near, far), true, margin)
	if far > near: var b := MultiMeshInstance3D.new(); b.multimesh = a.multimesh; b.position = a.position; b.visibility_range_begin = near; b.visibility_range_end = far; b.extra_cull_margin = margin; b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; main.add_child(b)

func _multi(main: Node3D, me: Mesh, xf: Array, cu: Array, v0: float, v1: float, shadow: bool, margin := 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = cu.size() > 0; mm.mesh = me; mm.instance_count = xf.size(); var c := Vector3.ZERO
	for t: Transform3D in xf: c += t.origin / xf.size()
	for i in xf.size(): mm.set_instance_transform(i, Transform3D(xf[i].basis, xf[i].origin - c)); if cu.size(): mm.set_instance_custom_data(i, cu[i])
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.position = c; n.visibility_range_begin = v0; n.visibility_range_end = v1; n.extra_cull_margin = margin; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; main.add_child(n); return n

func build(main: Node3D, track: RefCounted) -> void:
	_track = track; RenderingServer.global_shader_parameter_add("rider", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -99, 0))
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nature/places.json"))
	for kind: String in j.plants:
		var cells := {}; var how: Array = RANGE.get(kind.get_slice("_", 0), [150.0, CELL])
		var cell: float = CELL if not mesh_missing(kind + "_far") else how[1]
		for v: Array in j.plants[kind]:
			var p := Vector3(v[0], v[2], -v[1]); var c := Vector2i(floori(p.x / cell), floori(p.z / cell))
			if not cells.has(c): cells[c] = []
			cells[c].append(Transform3D(Basis(Vector3.UP, v[3]).scaled(Vector3.ONE * v[4]), p))
		var small: bool = kind.begins_with("Bed") or kind.begins_with("Shrub"); var solo: bool = not small and mesh_missing(kind + "_far")
		for c: Vector2i in cells:
			if solo:
				if kind.get_slice("_", 0) in ["Hyacinth", "Lily", "Grass", "Reed", "Rod", "Heron"]: _multi(main, mesh(kind + "_near"), cells[c], [], 0, how[0], false)
				else: _multi2(main, mesh(kind + "_near"), cells[c], [], 75.0 + cell * 0.5, how[0])
			else:
				var cut: float = 60.0 if small else 38.0 if CARS.has(kind.get_slice("_", 0)) else 72.0
				_multi(main, mesh(kind + "_near"), cells[c], [], 0, cut, true); _multi(main, mesh(kind + "_far"), cells[c], [], cut, 170.0 if small else 260.0 if cut == 38.0 else 900.0, cut == 38.0)
	_crowd(main, j.people); _birds(main); _wires(main, j.plants.get("Pole", []))

func mesh_missing(nm: String) -> bool: mesh("Bench_near"); return not _meshes.has(nm)

func _crowd(main: Node3D, list: Array) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 4
	for k in 8:
		var sc: Node = (load("res://crowd/Person_%d.glb" % k) as PackedScene).instantiate(); var mi: MeshInstance3D = sc.find_children("*", "MeshInstance3D", true, false)[0]; var raw := FileAccess.get_file_as_bytes("res://crowd/person_%d.vat" % k)
		var s := ShaderMaterial.new(); s.shader = load("res://shaders/people.gdshader"); s.set_shader_parameter("tex", load("res://crowd/Person_%d.png" % k)); s.set_shader_parameter("clips", ImageTexture.create_from_image(Image.create_from_data(raw.size() / (6 * 72), 72, false, Image.FORMAT_RGBH, raw)))
		mi.mesh.surface_set_material(0, s); kinds.append(mi.mesh); sc.free()
	var cells := {}; var noisy: Array[Vector3] = []
	for q: Array in list:
		var cu := Color(CLIPS.find(q[1]), rng.randf(), rng.randf(), rng.randf()); var k := int(q[0])
		if q[1] == "walk": continue                               # walkers.gd
		var p := Vector3(q[2], q[4], -q[3]); var c := Vector3i(floori(p.x / 45.0), floori(p.z / 45.0), k); people.append(p)
		if q[1] in ["cheer", "clap", "wave", "film"]: noisy.append(p)          # places where people meet: voices are heard here
		var on: Vector2 = _track.locate(p, -1); var bd: Vector2 = _track.bounds(on.x, on.y)
		if on.y > bd.x - 0.3 and on.y < bd.y + 0.6: continue
		if q[1] in ["cheer", "clap", "wave"] or q[1] == "film" and rng.randf() < 0.7: cu.r = 0.0
		if not cells.has(c): cells[c] = [[], []]
		cells[c][0].append(Transform3D(Basis(Vector3.UP, q[5]).scaled(Vector3.ONE * q[6]), p)); cells[c][1].append(cu)
	for c: Vector3i in cells: _multi2(main, kinds[c.z], cells[c][0], cells[c][1], 62.0, 230.0, 2.0)
	while noisy.size() >= 5:                                   # voices only where at least five people make noise together
		var best := -1; var most := 0
		for i in noisy.size():
			var m := 0
			for b: Vector3 in noisy: m += int(noisy[i].distance_squared_to(b) < 196)
			if m > most: most = m; best = i
		if most < 5: break
		var mid := Vector3.ZERO; var at: Vector3 = noisy[best]
		for b: Vector3 in noisy: if at.distance_squared_to(b) < 196: mid += b / most
		groups.append({at = mid, count = most}); noisy.assign(noisy.filter(func(b: Vector3) -> bool: return at.distance_squared_to(b) >= 484))

func count_near(p: Vector3, r: float) -> int:
	var m := 0
	for q: Vector3 in people: m += int(p.distance_squared_to(q) < r * r)
	return m

func _birds(main: Node3D) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 9; var r: Array = JSON.parse_string(FileAccess.get_file_as_string("res://boat_route.json")); var free := []
	for i in r.size():
		for k in 2: if r[i][2 + k] > 18.0 and i > 0 and i < r.size() - 1: var a := Vector3(r[i + 1][0] - r[i - 1][0], 0, r[i + 1][1] - r[i - 1][1]).normalized(); free.append(Vector3(r[i][0], -2.6, r[i][1]) + Vector3(a.z, 0, -a.x) * (1 if k == 0 else -1) * rng.randf_range(15.5, minf(30.0, r[i][2 + k] - 3.0)))
	free_water = free.duplicate()
	for i in range(free_water.size() - 1, 0, -1): var q := rng.randi() % (i + 1); var h: Vector3 = free_water[i]; free_water[i] = free_water[q]; free_water[q] = h
	for c: Vector3 in free: water.append(c)
	var fly := [[], []]
	for f in 14:
		var c: Array = r[int((f + 0.5) / 14.0 * r.size())]; var w := rng.randf_range(0.13, 0.20) * (1 if f % 2 else -1); var rad := rng.randf_range(18, 34); var h := rng.randf_range(9, 22)
		for i in 8: fly[0].append(Transform3D(Basis(), Vector3(c[0] + rng.randf_range(-3, 3), -2.6, c[1] + rng.randf_range(-3, 3)))); fly[1].append(Color(rad + rng.randf_range(-3, 3), f * 0.13 + i * 0.022, w, h + rng.randf_range(-1.2, 1.2)))
	_flock(main, "Egret_near", fly, 1.0, 420)
	for k in 2:
		var d := [[], []]
		for i in 24:
			if free.is_empty(): break
			var c: Vector3 = free[rng.randi() % free.size()]; var w := rng.randf_range(0.10, 0.18) * (1 if i % 2 else -1)
			for m in rng.randi_range(3, 6): d[0].append(Transform3D(Basis(), c)); d[1].append(Color(rng.randf_range(1.6, 3.4), m * 0.13 + rng.randf_range(0, 0.04), w, 0.0))
		_flock(main, "Duck_%s_near" % ("A" if k == 0 else "B"), d, 0.0, 160)

## Sagging cables from pole to pole, like the bundles over every Dhaka street
func _wires(main: Node3D, poles: Array) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := 0
	for i in range(1, poles.size()):
		var a := Vector3(poles[i - 1][0], poles[i - 1][2], -poles[i - 1][1]); var b := Vector3(poles[i][0], poles[i][2], -poles[i][1]); var d := a.distance_to(b)
		if d > 60 or d < 8: continue
		var sd := (b - a).normalized().cross(Vector3.UP); n += 1
		for w: Array in [[-0.8, 8.8, 0.9], [-0.4, 8.8, 1.0], [0.4, 8.8, 0.95], [0.8, 8.8, 1.05], [-0.1, 6.3, 1.5], [0.05, 6.15, 1.9], [0.12, 5.9, 1.3]]:
			for k in 8:
				var q := []
				for t: float in [k / 8.0, (k + 1) / 8.0]: q.append(a.lerp(b, t) + sd * w[0] + Vector3(0, w[1] - w[2] * 4.0 * t * (1.0 - t), 0))
				for u: Vector3 in [Vector3(0, 0.02, 0), sd * 0.02]:
					for v: Vector3 in [q[0] - u, q[1] - u, q[1] + u, q[0] - u, q[1] + u, q[0] + u]: st.set_normal(Vector3.UP); st.add_vertex(v)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.03, 0.03, 0.035); m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = 0.9; st.set_material(m); var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; main.add_child(mi)

func _flock(main: Node3D, nm: String, d: Array, flap: float, far: float) -> void:
	var me: Mesh = mesh(nm).duplicate()
	for i in me.get_surface_count(): var s := ShaderMaterial.new(); s.shader = load("res://shaders/bird.gdshader"); s.set_shader_parameter("flap", flap); s.set_shader_parameter("col", (me.surface_get_material(i) as BaseMaterial3D).albedo_color); me.surface_set_material(i, s)
	var cells := {}
	for i in d[0].size():
		var c := Vector2i(floori(d[0][i].origin.x / 90), floori(d[0][i].origin.z / 90))
		if not cells.has(c): cells[c] = [[], []]
		cells[c][0].append(d[0][i]); cells[c][1].append(d[1][i])
	for c: Vector2i in cells: _multi(main, me, cells[c][0], cells[c][1], 0, far, false, 45.0)

func tick(dt: float, rider: Vector3) -> void:
	RenderingServer.global_shader_parameter_set("rider", rider)
