extends RefCounted
## Potholes: new places, shapes and sizes for every race. Never on or near the bridges, always with room to pass.
## s, lat = middle; half = half width and half length in metres. kind as in pothole.gdshader.

const World := preload("res://scripts/world.gd")
const BRIDGES := [[545.0, 815.0], [2150.0, 2415.0]]            # with their ramps
const DEEP := [0.17, 0.15, 0.19, 0.11, 0.07]
const EDGE := 0.95                                               # cracks and dust reach this far out
static var _shader: Shader
static var _gravel: Texture2D

static func on_bridge(s: float) -> bool: return BRIDGES.any(func(b: Array) -> bool: return s > b[0] and s < b[1])

## Fills "things" with a new set
static func scatter(main: Node3D, track: RefCounted, things: Array, rng: RandomNumberGenerator) -> void:
	for i in range(things.size() - 1, -1, -1): if things[i].kind == "hole": things[i].node.queue_free(); things.remove_at(i)
	var s: float = rng.randf_range(80, 120)
	while s < track.length - 70:
		var q: float = rng.randf(); var half: Vector2; var kind: int = [0, 0, 1, 2, 4][rng.randi() % 5]
		if q < 0.22: half = Vector2.ONE * rng.randf_range(0.42, 0.62)                                                # small and round
		elif q < 0.50: var w := rng.randf_range(0.75, 1.15); half = Vector2(w, w * rng.randf_range(0.8, 1.5))         # big bowl
		elif q < 0.74: half = Vector2(rng.randf_range(0.50, 0.80), rng.randf_range(1.9, 3.8))                         # long, along the road
		elif q < 0.88: half = Vector2(rng.randf_range(1.20, 1.85), rng.randf_range(0.45, 0.65))                       # across the road
		else: half = Vector2.ONE * rng.randf_range(0.62, 0.74); kind = 3                                             # sunken manhole
		var side: float = -1.0 if rng.randf() < 0.55 else 1.0; var lat: float = side * rng.randf_range(half.x + 0.35, 4.75 - half.x * 0.5)
		if rng.randf() < 0.22 and half.x < 1.2 and kind != 3: lat = side * (5.05 - half.x * 0.6)                       # breaks off at the edge of the road
		if not on_bridge(s - half.y) and not on_bridge(s + half.y) and things.all(func(t: Dictionary) -> bool: return absf(t.s - s) > 4.0 + half.y + t.get("long", 0.0) or absf(t.lat - lat) > half.x + 1.5): things.append(_hole(main, track, s, lat, half, kind, rng))
		s += half.y + (rng.randf_range(9, 16) if rng.randf() < 0.18 else rng.randf_range(26, 72))

static func _hole(main: Node3D, track: RefCounted, s: float, lat: float, half: Vector2, kind: int, rng: RandomNumberGenerator) -> Dictionary:
	if _shader == null: _shader = load("res://shaders/pothole.gdshader"); _gravel = load("res://textures/dirt_floor_diff.jpg")
	var at: Vector3 = track.place(s, lat); var nx := 6; var ny: int = clampi(int((half.y + EDGE) * 3.0), 5, 16); var v := PackedVector3Array(); var uv := PackedVector2Array(); var nn := PackedVector3Array(); var tt := PackedFloat32Array(); var ix := PackedInt32Array()
	var x0: float = maxf(-half.x - EDGE, -track.half_width + 0.04 - lat); var x1: float = minf(half.x + EDGE, track.half_width - 0.04 - lat)
	for j in ny + 1:
		var y: float = lerpf(-half.y - EDGE, half.y + EDGE, float(j) / ny); var sd: Vector3 = track.side(s + y)
		for i in nx + 1: var x: float = lerpf(x0, x1, float(i) / nx); v.append(track.place(s + y, lat + x) - at + Vector3(0, 0.024, 0)); uv.append(Vector2(x, y)); nn.append(Vector3.UP); tt.append_array([sd.x, sd.y, sd.z, 1.0])
	for j in ny:
		for i in nx: var a: int = j * (nx + 1) + i; ix.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_TANGENT] = tt; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_INDEX] = ix; var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var bend: float = rng.randf_range(0.1, 0.3) if half.y > 1.7 else 0.0; var seed_ := rng.randf_range(0.0, 60.0); var m := ShaderMaterial.new(); m.shader = _shader; var sun: Vector3 = World.SUN.normalized()
	for e: Array in [["noise", World._noise], ["gravel", _gravel], ["half_size", half], ["seed", seed_], ["deep", DEEP[kind]], ["bend", bend], ["kind", kind], ["sun", Vector3(sun.dot(track.side(s)), sun.dot(track.dir(s)), sun.y)]]: m.set_shader_parameter(e[0], e[1])
	mesh.surface_set_material(0, m); var n := MeshInstance3D.new(); n.mesh = mesh; n.position = at; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.visibility_range_end = 170.0; main.add_child(n)
	return {node = n, kind = "hole", s = s, lat = lat, on = true, back = 0.0, fly = Vector3.ZERO, good = false, wide = half.x, long = half.y, look = kind, bend = bend, seed = seed_}

## Is the middle of a rickshaw at (ds, dl) from the hole over it?
static func over(t: Dictionary, ds: float, dl: float) -> bool:
	var w: float = t.wide; var h: float = maxf(t.long - w, 0.0); var x: float = dl - sin(ds * 1.3 + t.seed) * t.bend; var y: float = ds - clampf(ds, -h, h)
	if t.long < w: x -= clampf(x, -(w - t.long), w - t.long); w = t.long
	return Vector2(x, y).length() < w * 0.86 + 0.30
