extends RefCounted
## Things that move by themselves: traffic on the second road, swan boats, moored boats, the fountain and jumping fish.

const Nature := preload("res://scripts/nature.gd")
const World := preload("res://scripts/world.gd")
const LEVEL := -2.6
var lanes: Array = []       # {c: Curve3D, len, list: [{n, at, len, v}]}
var all: Array = []         # every vehicle with its place on the lap, for road_cars.gd
var swans: Array = []
var fish: Array = []
var moored: Array[Vector3] = []
var fountain: GPUParticles3D
var _main: Node3D
var _rng := RandomNumberGenerator.new()
var _time := 0.0

func build(main: Node3D, nature: RefCounted) -> void:
	_main = main; _rng.seed = 21
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nature/places.json"))
	for run: Dictionary in j.traffic: _lane(run, 1); _lane(run, -1)
	for m: Array in j.moored:
		var b: Node3D = (load("res://models/Water_Taxi.glb") as PackedScene).instantiate(); main.add_child(b); b.position = Vector3(m[0], m[2], -m[1]); b.rotation.y = m[3]; moored.append(b.position)
	_swans(nature); _fountain(); _fish()

func _show(nm: String, far: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = Nature.mesh(nm); mi.visibility_range_end = far; _main.add_child(mi)
	if Nature.CARS.has(nm.get_slice("_", 0)): mi.visibility_range_end = 38.0; var lo := MeshInstance3D.new(); lo.mesh = Nature.mesh(nm.replace("_near", "_far")); lo.visibility_range_begin = 38.0; lo.visibility_range_end = far; mi.add_child(lo)
	return mi

func _lane(run: Dictionary, way: int) -> void:
	var c := Curve3D.new(); var p: Array = run.pts.map(func(q: Array) -> Vector3: return Vector3(q[0], q[2] + 0.02, -q[1])); var off: float = clampf(run.w * 0.25, 1.2, 1.7)
	if way < 0: p.reverse()
	for i in p.size(): var d: Vector3 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]); d.y = 0; d = d.normalized(); c.add_point(p[i] + Vector3(d.z, 0, -d.x) * off)   # drive on the left
	var ln := c.get_baked_length(); var L := {c = c, len = ln, list = []}; var at := ln - 6.0
	var kinds: Array = [["CNG", 2.7, 6.2], ["Allion_White", 4.7, 7.2], ["CNG", 2.7, 6.0], ["Bus_Red", 9.6, 5.6], ["XCorolla_Silver", 4.5, 7.4], ["Axio_White", 4.5, 7.1], ["CNG", 2.7, 6.3], ["Hiace_White", 4.8, 6.8], ["CNG", 2.7, 6.4], ["Bus_Blue", 9.6, 5.4], ["Pickup", 4.5, 6.0], ["Premio_Black", 4.7, 7.0], ["Probox_Silver", 4.3, 6.9]]
	while at > 12:
		var k: Array = kinds[_rng.randi() % kinds.size()]
		if run.w < 6.0 and k[0].begins_with("Bus"): k = kinds[0]
		L.list.append({n = _show(k[0] + "_near", 320.0), at = at, len = k[1], v = k[2] * _rng.randf_range(1.6, 1.9), now = k[2] * 1.6}); at -= _rng.randf_range(48, 85) + k[1]
	lanes.append(L); L.map = []; var hint := -1                    # where on the lap each metre of this lane is
	for k in int(ln / 2.0) + 2: var f: Vector2 = _main.track.locate(c.sample_baked(minf(ln, k * 2.0)), hint); hint = int(f.x / _main.track.ds) % _main.track.n; L.map.append(f)
	for q: Dictionary in L.list: q.wide = 1.4 if q.len < 3 else 2.4 if q.len > 8 else 1.72; q.way = 1.0 if way > 0 else -1.0; q.s = L.map[0].x; q.lat = L.map[0].y; q.top = INF; q.was = 0.0; q.horn = 0.0; all.append(q)

func _swans(nature: RefCounted) -> void:
	var taken: Array[Vector3] = []
	for c: Vector3 in nature.free_water:
		if taken.size() >= 14: break
		if taken.any(func(q: Vector3) -> bool: return q.distance_to(c) < 62): continue
		taken.append(c); var b := _show("Swan_Pink_near" if taken.size() % 3 == 0 else "Swan_White_near", 380.0); var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = nature.kinds[_rng.randi() % 8]; mm.instance_count = 2
		for i in 2: mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-0.32, 0.16, -0.32 + 0.64 * i))); mm.set_instance_custom_data(i, Color(6 if i else 4, _rng.randf(), _rng.randf(), _rng.randf()))
		mm.set_instance_custom_data(0, Color(6, _rng.randf(), _rng.randf(), _rng.randf())); var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.visibility_range_end = 160; b.add_child(mi)
		swans.append({n = b, c = c, r = _rng.randf_range(3.2, 5.0), a = _rng.randf() * TAU, w = 0.16 * (1 if taken.size() % 2 else -1)})

func _fountain() -> void:                                    # the lake fountain in front of the amphitheatre
	var at := Vector3(62, LEVEL, -905); var best := INF
	for q: Array in JSON.parse_string(FileAccess.get_file_as_string("res://boat_route.json")):
		var p := Vector3(q[0], LEVEL, q[1])
		if p.distance_to(Vector3(99, LEVEL, -950)) < best and minf(q[2], q[3]) > 24: best = p.distance_to(Vector3(99, LEVEL, -950)); at = p
	for e: Array in [[0.0, 17.5, 1, 420, 3.0], [3.6, 12.0, 14, 2600, -1.5], [6.2, 7.5, 20, 2000, -2.6]]:          # ring radius, speed, jets, drops, lean: tall middle jet and two rings
		var pts := PackedVector3Array(); var nor := PackedVector3Array()
		for k: int in e[2]: var a: float = TAU * k / e[2]; var o := Vector3(cos(a), 0, sin(a)); pts.append(o * e[0]); nor.append((Vector3.UP * e[1] + (o * e[4] if e[0] > 0 else Vector3.ZERO)).normalized())
		var ip := Image.create(pts.size(), 1, false, Image.FORMAT_RGBF); var iq := Image.create(pts.size(), 1, false, Image.FORMAT_RGBF)
		for k in pts.size(): ip.set_pixel(k, 0, Color(pts[k].x, pts[k].y, pts[k].z)); iq.set_pixel(k, 0, Color(nor[k].x, nor[k].y, nor[k].z))
		var g := GPUParticles3D.new(); g.amount = e[3]; g.lifetime = 2.0 * e[1] / 9.8; g.preprocess = 4.0; g.fixed_fps = 0; g.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 22, 24)); g.visibility_range_end = 520; g.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		var m := ParticleProcessMaterial.new(); m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_DIRECTED_POINTS; m.emission_point_count = pts.size(); m.emission_point_texture = ImageTexture.create_from_image(ip); m.emission_normal_texture = ImageTexture.create_from_image(iq); m.direction = Vector3(0, 0, 1); m.spread = 1.6; m.initial_velocity_min = e[1] * 0.96; m.initial_velocity_max = e[1]; m.gravity = Vector3(0, -9.8, 0); m.scale_min = 0.6; m.scale_max = 1.5; g.process_material = m
		var q := QuadMesh.new(); q.size = Vector2(0.17, 0.85); var s := StandardMaterial3D.new(); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.albedo_color = Color(0.94, 0.98, 1.0, 0.34); s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; s.cull_mode = BaseMaterial3D.CULL_DISABLED
		var t := GradientTexture2D.new(); t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(0.5, 0.0); var gr := Gradient.new(); gr.set_color(0, Color.WHITE); gr.set_color(1, Color(1, 1, 1, 0)); t.gradient = gr; s.albedo_texture = t; q.material = s; g.draw_pass_1 = q
		_main.add_child(g); g.position = at + Vector3(0, 0.1, 0); fountain = g

func _fish() -> void:
	var me := PrismMesh.new(); me.size = Vector3(0.14, 0.5, 0.06); var m := StandardMaterial3D.new(); m.albedo_color = Color(0.62, 0.66, 0.62); m.metallic = 0.5; m.roughness = 0.3; me.material = m
	for i in 6: var n := MeshInstance3D.new(); n.mesh = me; n.visible = false; _main.add_child(n); fish.append({n = n, t = -_rng.randf() * 4.0, p = Vector3.ZERO, d = Vector3.RIGHT})

## Online: the vehicles of the host count. a: place on the lane and speed of every one
var led := false                 # the host decides who starts again at the back
var eyes: Array = []             # all riders: nobody may see that
func correct(a: PackedFloat32Array, age: float) -> void:
	for i in all.size():
		var q: Dictionary = all[i]; var off: float = a[i * 2] + a[i * 2 + 1] * age - q.at
		if not is_finite(off): continue
		q.at += off if absf(off) > 8.0 else off * 0.5; q.now = clampf(a[i * 2 + 1], 0.0, 25.0)
		if absf(off) > 8.0: q.jump = true
	for L: Dictionary in lanes: L.list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.at > y.at)

func _unseen(p: Vector3, rider: Vector3) -> bool: return p.distance_to(rider) > 170 and eyes.all(func(r: Node3D) -> bool: return p.distance_to(r.position) > 170)

func tick(dt: float, rider: Vector3, water: PackedVector3Array) -> void:
	_time += dt
	for L: Dictionary in lanes:
		for i in L.list.size():
			var q: Dictionary = L.list[i]; var room: float = (L.len - 3.0 - q.at - q.len * 0.5) if i == 0 else (L.list[i - 1].at - L.list[i - 1].len * 0.5 - q.at - q.len * 0.5 - 2.6)
			q.now = move_toward(q.now, minf(minf(q.v, q.top), maxf(0.0, room * 0.8)), dt * (9.0 if q.top < q.now else 3.5)); q.at += q.now * dt; var mp: Vector2 = L.map[clampi(int(q.at / 2.0), 0, L.map.size() - 1)]; q.s = mp.x + fposmod(q.at, 2.0) * q.way; q.lat = mp.y
			var a: Vector3 = L.c.sample_baked(maxf(0, q.at - q.len * 0.3)); var b: Vector3 = L.c.sample_baked(minf(L.len, q.at + q.len * 0.3)); var d := b - a
			q.n.position = (a + b) / 2; q.n.rotation = Vector3(atan2(d.y, Vector2(d.x, d.z).length()), atan2(-d.x, -d.z), 0)
			if q.has("jump"): q.erase("jump"); q.n.reset_physics_interpolation()
		var f: Dictionary = L.list[0]                           # the first in the queue starts again at the back when nobody can see it
		if not led and f.now < 0.3 and L.list[-1].at > L.list[-1].len * 0.5 + f.len + 5.0 and _unseen(L.c.sample_baked(L.len), rider) and _unseen(L.c.sample_baked(0), rider): L.list.push_back(L.list.pop_front()); f.at = f.len * 0.5 + 0.5; f.now = f.v; f.n.position = L.c.sample_baked(f.at); f.n.reset_physics_interpolation()
	for w: Dictionary in swans: w.a += w.w * dt * 0.8; w.n.position = w.c + Vector3(cos(w.a) * w.r, sin(_time * 1.4 + w.r) * 0.03, sin(w.a) * w.r); w.n.rotation = Vector3(sin(_time * 1.1 + w.r) * 0.02, -w.a - (PI / 2 if w.w > 0 else -PI / 2), 0)
	for f: Dictionary in fish:
		f.t += dt
		if f.t > 0.85: f.t = -_rng.randf_range(0.6, 4.0); f.n.visible = false; f.p = Vector3.ZERO
		if f.t >= 0 and f.p == Vector3.ZERO and water.size():
			var best := INF
			for k in 24: var c: Vector3 = water[_rng.randi() % water.size()]; var ds := absf(c.distance_to(rider) - 42.0); if ds < best: best = ds; f.p = c
			f.d = Vector3(_rng.randf() - 0.5, 0, _rng.randf() - 0.5).normalized(); f.n.position = f.p; f.n.reset_physics_interpolation()
		if f.t >= 0: f.n.visible = true; var k: float = f.t / 0.85; f.n.position = f.p + f.d * k * 1.3 + Vector3(0, sin(k * PI) * 0.9 - 0.2, 0); f.n.basis = Basis(Vector3.UP.cross(f.d).normalized(), k * PI)
