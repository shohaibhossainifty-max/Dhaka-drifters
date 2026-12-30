extends RefCounted
## Ordinary pedestrians on the footpaths. They stroll, turn the head to passing riders, sometimes cross the road,
## and when a rickshaw hits them they fall, get up unhurt and scold. Hitting people never gives a reward.
## Each one exists as numbers all the time; only those near the player move and are drawn (a fixed pool per figure).

const POOL := 26               # drawn at once per figure, 8 figures
const NEAR := 150.0            # metres from the player
const SAYS := ["Oi mia! Watch the road!", "Are you blind?!", "Slow down, bhai!", "Is this your father's road?!", "Ore baba! My back!", "Learn to ride first!", "I will tell the police!", "Aste chalan!"]
enum {WALK, WATCH, CROSS, FLY, LIE, UP, SCOLD}
const FALL := 7.0; const SHOUT := 8.0
var list: Array = []           # {k, s, lat, home, way, state, t, yaw, pace, cu, sc, pos, vel, tip, dir}
var active: Array = []
var crossing: Array = []       # those on the road, as obstacles for cars and computer racers
var hits := 0                  # by the player
var falls := 0
var voices: Array = []         # {at, who} to be sounded by main.gd: "hit" or "scold"
var _nodes: Array = []
var _labels: Array = []
var _track: RefCounted
var _rng := RandomNumberGenerator.new()
var _scan := 0.0
var net: Node                   # set in online races
var _sent := 0

func build(main: Node3D, track: RefCounted, kinds: Array) -> void:
	_track = track; _rng.seed = 31
	for k in kinds.size():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = kinds[k]; mm.instance_count = POOL; mm.visible_instance_count = 0
		var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.custom_aabb = AABB(Vector3(-900, -10, -1200), Vector3(1800, 40, 2400)); n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; main.add_child(n); _nodes.append(n)
	for i in 4: var l := Label3D.new(); l.font_size = 40; l.outline_size = 14; l.pixel_size = 0.0055; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.visible = false; l.modulate = Color("ffe08a"); main.add_child(l); _labels.append({n = l, t = 0.0, q = null})
	var s := 6.0
	while s < track.length - 4.0:
		for sd: float in [-1.0, 1.0]:
			if track.limit(s, sd) < 7.0 or sd > 0 and _rng.randf() < 0.35: continue
			for g in (3 if _rng.randf() < 0.13 else 1): _add(s + g * 0.9, sd * _rng.randf_range(5.95, 7.15), kinds.size())
		s += _rng.randf_range(5.0, 10.5)

func _add(s: float, lat: float, n: int) -> void:
	list.append({k = _rng.randi() % n, s = s, s0 = s, home0 = lat, i = list.size(), by = null, lat = lat, home = lat, way = 1.0 if _rng.randf() < 0.5 else -1.0, state = WALK, t = _rng.randf_range(2, 20), yaw = 0.0, pace = _rng.randf_range(0.85, 1.35), cu = Color(5, _rng.randf(), _rng.randf(), _rng.randf()), sc = _rng.randf_range(0.93, 1.05), pos = track_pos(s, lat), vel = Vector3.ZERO, tip = 0.0, dir = Vector3.FORWARD, on = true, kind = "man"})

func track_pos(s: float, lat: float) -> Vector3: return _track.place(s, lat)

func reset() -> void:
	for q: Dictionary in list: q.s = q.s0; q.home = q.home0; q.lat = q.home; q.way = 1.0 if (q.i * 7 + 3) % 11 < 6 else -1.0; q.by = null; q.state = WALK; q.t = _rng.randf_range(2, 20); q.tip = 0.0; q.pos = track_pos(q.s, q.lat)
	for l: Dictionary in _labels: l.t = 0.0; l.n.visible = false
	crossing.clear(); active.clear(); voices.clear(); _scan = 0.0; hits = 0; falls = 0

func gap(a: float, b: float) -> float: return fposmod(a - b + _track.length * 0.5, _track.length) - _track.length * 0.5

func tick(dt: float, racers: Array, cars: RefCounted) -> void:
	var eye: Node3D = racers[0]; _scan -= dt
	if _scan <= 0: _scan = 0.4; active = list.filter(func(q: Dictionary) -> bool: return q.state >= CROSS or absf(gap(q.s, eye.s)) < NEAR or net != null and net.hosting and racers.any(func(r: Node3D) -> bool: return absf(gap(q.s, r.s)) < NEAR))
	if net: _far(dt)
	crossing.clear(); var fill := PackedInt32Array(); fill.resize(_nodes.size())
	for q: Dictionary in active:
		q.t -= dt
		match q.state:
			WALK: _walk(q, dt, racers, cars)
			WATCH:
				if q.t <= 0: q.state = WALK; q.t = _rng.randf_range(8, 25)
			CROSS: _cross(q, dt, cars)
			FLY: _fly(q, dt)
			LIE: if q.t <= 0: q.state = UP; q.t = 0.9
			UP:
				q.tip = clampf(q.t / 0.9, 0.0, 1.0)
				if q.t <= 0: q.tip = 0.0; q.state = SCOLD; q.t = 2.4; var to: Vector3 = q.by.position - q.pos; q.yaw = atan2(to.x, to.z); _say(q)
			SCOLD:
				var to: Vector3 = q.by.position - q.pos; q.yaw = lerp_angle(q.yaw, atan2(to.x, to.z), minf(1.0, dt * 6.0))
				if q.t <= 0: q.state = CROSS if absf(q.lat) < 5.7 else WALK; q.t = _rng.randf_range(8, 25); q.goal = q.home
		if q.state <= CROSS or q.state == SCOLD: _touch(q, racers)
		if q.state != WALK and q.state != WATCH and absf(q.lat) < 5.6: crossing.append(q)
		var n: int = fill[q.k]
		if n < POOL and (net == null or absf(gap(q.s, eye.s)) < NEAR): _draw(q, _nodes[q.k].multimesh, n); fill[q.k] = n + 1
	for k in _nodes.size(): _nodes[k].multimesh.visible_instance_count = fill[k]
	for l: Dictionary in _labels:
		if l.t > 0: l.t -= dt; l.n.visible = l.t > 0 and l.q.pos.distance_squared_to(eye.position) < 1600; l.n.position = l.q.pos + Vector3(0, 2.15 + 0.08 * sin(l.t * 9.0), 0)

func _walk(q: Dictionary, dt: float, racers: Array, cars: RefCounted) -> void:
	q.s = fposmod(q.s + q.way * q.pace * dt, _track.length); var ahead: float = q.s + q.way * 3.0
	if _track.limit(ahead, signf(q.home)) < 7.0: q.way = -q.way              # the footpath ends here
	q.lat = move_toward(q.lat, q.home, dt * 0.8); q.pos = track_pos(q.s, q.lat); var f: Vector3 = _track.dir(q.s) * q.way; q.yaw = lerp_angle(q.yaw, atan2(f.x, f.z), minf(1.0, dt * 4.0))
	if q.t > 0 or net != null and not net.hosting: return
	var g: float = gap(racers[0].s, q.s); var open := true
	for r: Node3D in racers: var g2: float = gap(r.s, q.s); open = open and (g2 < -55.0 or g2 > 25.0); if absf(g2) < absf(g): g = g2
	if _rng.randf() < 0.45 and absf(g) < 45: q.state = WATCH; q.t = _rng.randf_range(2.0, 4.5); var d: Vector3 = -_track.side(q.s) * signf(q.home); q.yaw = atan2(d.x, d.z)
	elif _rng.randf() < 0.5 and _clear(q, cars) and open and q.s > 60 and q.s < _track.length - 40: q.state = CROSS; q.goal = 4.75 * -signf(q.home) if _track.limit(q.s, -signf(q.home)) < 7.0 else -q.home; q.turn = _track.limit(q.s, -signf(q.home)) < 7.0
	else: q.t = _rng.randf_range(4, 14); return
	if net: net.person(q.i, q)

# ---------------------------------------------------------------- online
func _far(dt: float) -> void:                                   # those nobody sees walk on as numbers, so every PC has them at the same place
	var a := {}; for q: Dictionary in active: a[q.i] = true
	for q: Dictionary in list:
		if a.has(q.i): continue
		if q.state == WATCH: q.t -= dt; if q.t <= 0: q.state = WALK; q.t = 8.0
		if q.state != WALK: continue
		q.s = fposmod(q.s + q.way * q.pace * dt, _track.length); if _track.limit(q.s + q.way * 3.0, signf(q.home)) < 7.0: q.way = -q.way

func report(n: int) -> PackedFloat32Array:                      # the host tells some of them in turn
	var o := PackedFloat32Array()
	for k in n: _sent = (_sent + 1) % list.size(); var q: Dictionary = list[_sent]; if q.state <= WATCH: o.append_array([q.i, q.s, q.home, q.way])
	return o

func correct(a: PackedFloat32Array, age: float) -> void:
	for k in a.size() / 4:
		var i := int(a[k * 4]); if i < 0 or i >= list.size() or not is_finite(a[k * 4 + 1]) or not is_finite(a[k * 4 + 2]): continue
		var q: Dictionary = list[i]; if q.state > WATCH: continue
		q.way = signf(a[k * 4 + 3]); q.home = clampf(a[k * 4 + 2], -8, 8); q.s = fposmod(a[k * 4 + 1] + (q.way * q.pace * age if q.state == WALK else 0.0), _track.length)

func told(i: int, st: int, s: float, lat: float, way: float, t: float, yaw: float, goal: float) -> void:
	var q: Dictionary = list[i]; if q.state > CROSS or not st in [WATCH, CROSS] or not is_finite(s + lat + t + yaw + goal): return
	q.state = st; q.s = fposmod(s, _track.length); q.lat = clampf(lat, -8, 8); q.way = signf(way); q.t = t; q.goal = clampf(goal, -8, 8); q.pos = track_pos(q.s, q.lat); _scan = 0.0; if st == WATCH: q.yaw = yaw

func hit_there(i: int, r: Node3D, pos: Vector3, dir: Vector3, vel: Vector3, yaw: float) -> void:
	var q: Dictionary = list[i]; q.by = r; q.state = FLY; q.t = 0.0; q.tip = 0.0; q.pos = pos; q.dir = dir if dir.length() > 0.1 else Vector3.FORWARD; q.vel = vel; q.yaw = yaw; var h: Vector2 = _track.locate(pos, int(q.s / _track.ds)); q.s = h.x; q.lat = h.y; falls += 1; _scan = 0.0; voices.append({at = pos, what = "hit", who = r})

func forget(r: Node3D, other: Node3D) -> void: for q: Dictionary in list: if q.by != null and q.by == r: q.by = other

func _clear(q: Dictionary, cars: RefCounted) -> bool:           # looks both ways before he goes
	for c: Dictionary in cars.list: if absf(gap(c.s, q.s)) < 34.0: return false
	return true

func _cross(q: Dictionary, dt: float, _cars: RefCounted) -> void:
	var step: float = move_toward(q.lat, q.goal, q.pace * 1.35 * dt) - q.lat; q.lat += step; q.pos = track_pos(q.s, q.lat); var d: Vector3 = _track.side(q.s) * signf(q.goal - q.lat + 0.0001); q.yaw = lerp_angle(q.yaw, atan2(d.x, d.z), minf(1.0, dt * 5.0))
	if absf(q.lat - q.goal) < 0.02:
		if absf(q.goal) < 5.5: q.goal = q.home                    # no footpath over there: turns round and walks back
		else: q.home = q.goal; q.state = WALK; q.t = _rng.randf_range(8, 25)

func _touch(q: Dictionary, racers: Array) -> void:
	for r: Node3D in racers:
		if r.crash > 0 or r.remote or absf(gap(r.s, q.s)) > 2.4 or r.safe > 0: continue
		var d: Vector3 = q.pos - r.position; d.y = 0; var f: Vector3 = r.forward(); var x: float = d.dot(f); var y: float = d.dot(Vector3(f.z, 0, -f.x))
		if absf(x) > 1.45 or absf(y) > 0.92: continue
		var v: float = r.vel.length()
		if v < 2.0: q.pos += Vector3(f.z, 0, -f.x) * signf(y) * 0.03; continue
		q.by = r; q.state = FLY; q.t = 0.0; q.tip = 0.0; q.dir = (r.vel / v * 0.8 + Vector3(f.z, 0, -f.x) * signf(y) * 0.6).normalized(); q.vel = q.dir * minf(v * 0.5, 9.0) + Vector3(0, minf(1.6 + v * 0.09, 3.6), 0); q.yaw = atan2(-q.dir.x, -q.dir.z); falls += 1; if r.is_player: hits += 1
		if net: net.felled(q.i, q, r)
		voices.append({at = q.pos, what = "hit", who = r}); r.vel *= 0.80; r.speed *= 0.80; r.boost = 0.0; r.hurt = 1.5; r.balance -= clampf(v * 0.011, 0.05, 0.30); r.jerk(-signf(y), 3.0); r.events.append("bump")
		if r.balance <= 0.001: r.balance = 1.0; r.why = "pedestrian"; r.fall(signf(y), v * 0.6)
		return

func _fly(q: Dictionary, dt: float) -> void:
	q.tip = minf(1.0, q.tip + dt * 2.6); q.vel.y -= 11.0 * dt; q.pos += q.vel * dt; var h: Vector2 = _track.locate(q.pos, int(q.s / _track.ds)); q.s = h.x; var bd: Vector2 = _track.bounds(h.x, h.y); var in_: float = clampf(h.y, bd.x + 0.35, bd.y - 0.35); q.lat = in_; var y: float = _track.height(q.s, in_)
	if in_ != h.y: q.pos += _track.side(q.s) * (in_ - h.y); q.vel.x *= 0.5; q.vel.z *= 0.5
	if q.pos.y <= y: q.pos.y = y; q.vel.y = maxf(0.0, -q.vel.y * 0.18) if q.vel.y < -1.5 else 0.0; var k := exp(-5.0 * dt); q.vel.x *= k; q.vel.z *= k
	if q.tip >= 1.0 and q.pos.y <= y + 0.02 and Vector2(q.vel.x, q.vel.z).length() < 0.4: q.state = LIE; q.t = _rng.randf_range(1.0, 1.8)

func _say(q: Dictionary) -> void:
	voices.append({at = q.pos, what = "scold", who = q.by}); var l: Dictionary = _labels[0]
	for e: Dictionary in _labels: if e.t < l.t: l = e
	l.q = q; l.t = 2.4; l.n.text = SAYS[_rng.randi() % SAYS.size()]

func _draw(q: Dictionary, mm: MultiMesh, i: int) -> void:
	var b := Basis(Vector3.UP, q.yaw); var cu: Color = q.cu; var up := 0.0
	match q.state:
		WATCH: cu.r = 0.0
		FLY, LIE, UP: cu.r = FALL; var e: float = q.tip * q.tip * (3.0 - 2.0 * q.tip); cu.g = e * 0.87; b = Basis(Vector3.UP.cross(q.dir).normalized(), e * 1.50) * b; up = 0.13 * e
		SCOLD: cu.r = SHOUT
	mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * q.sc), q.pos + Vector3(0, up, 0))); mm.set_instance_custom_data(i, cu)
