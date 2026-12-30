extends RefCounted
## Traffic in both directions on the race road. The left half drives with the race, the right half comes towards it.
## Every car exists as numbers all the time; only those near the player steer, brake and are drawn. s, lat as in track.gd.

const Nature := preload("res://scripts/nature.gd")
const KINDS := [["XCorolla_White", 4.45, 10.5], ["CNG", 2.7, 8.5], ["Bus_Red", 9.6, 8.4], ["Allion_Black", 4.65, 11.0], ["Probox_White", 4.3, 9.5], ["CNG", 2.7, 9.0], ["Premio_Pearl", 4.7, 10.6], ["Bus_Blue", 9.6, 8.0], ["Hiace_White", 4.8, 9.2], ["Axio_Grey", 4.5, 10.8], ["Pickup", 4.5, 8.8], ["XCorolla_Wine", 4.45, 10.0], ["CNG", 2.7, 8.7], ["Allion_Silver", 4.65, 10.4], ["Bus_Red", 9.6, 8.2], ["Axio_Blue", 4.5, 10.9]]   # mesh, length, m/s
const AXLES := {"XCorolla": [1.36, -1.24, 0.315], "Axio": [1.37, -1.23, 0.315], "Allion": [1.41, -1.29, 0.315], "Premio": [1.42, -1.28, 0.315], "Probox": [1.33, -1.22, 0.315], "Hiace": [1.32, -1.25, 0.335]}   # front, back, wheel radius
const LANE := 2.6
const FIRST := 150.0          # no car this close to the start line at the start
const EVERY := [165.0, 150.0]   # metres between two cars, with the race and against it
const FASTER := [1.35, 1.65]   # with the race, against it: times the speed in KINDS
const KEEP := 45.0            # smallest distance between two cars of one direction, so there is always a way past
const ACTIVE := 330.0         # further from the player a car only counts metres
var list: Array = []          # {n, s, lat, way, lane, len, wide, v, now}
var lines: Array = [[], []]   # the same cars by direction, each in driving order
var people: Array = []        # pedestrians on the road, from walkers.gd
var others: Array = []        # vehicles on the second road, from life.gd
var honks: Array = []         # cars that sound their horn in this step
var _near := {}               # racer -> cars within 80 m
var _track: RefCounted

func build(main: Node3D, track: RefCounted) -> void:
	_track = track; var i := 0
	for d in 2:
		var s := FIRST + d * 40.0; var line: Array = lines[d]
		while s < track.length - (150.0 if d == 0 else 90.0): var c := _car(main, KINDS[(i * 5 + d * 3) % KINDS.size()], i); c.way = 1.0 if d == 0 else -1.0; c.v *= FASTER[d]; c.lane = -LANE * c.way; c.s0 = s; line.append(c); list.append(c); s += EVERY[d] + 14.0 * sin(i * 2.4); i += 1
	lines[1].reverse(); reset()

func _car(main: Node3D, k: Array, i: int) -> Dictionary:
	var mi := MeshInstance3D.new(); var model: String = k[0].get_slice("_", 0); var wheels: Array = []; main.add_child(mi); var wide := 1.72
	if AXLES.has(model):
		mi.mesh = Nature.mesh(k[0] + "_body"); mi.visibility_range_end = 45.0; var far := MeshInstance3D.new(); far.mesh = Nature.mesh(k[0] + "_far"); far.visibility_range_begin = 45.0; far.visibility_range_end = 380.0; mi.add_child(far)
		for sd: float in [1.0, -1.0]:
			for y: float in [AXLES[model][0], AXLES[model][1]]: var w := MeshInstance3D.new(); w.mesh = Nature.mesh(model + ("_wheelR" if sd > 0 else "_wheelL")); w.position = Vector3(sd * 0.7325, AXLES[model][2], -y); w.visibility_range_end = 45.0; mi.add_child(w); wheels.append(w)
	else:
		var m: Mesh = Nature.mesh(k[0] + "_near"); wide = 1.40 if model == "CNG" else clampf(m.get_aabb().size.x, 1.6, 2.5); mi.mesh = m; mi.visibility_range_end = 60.0; var lo: Mesh = Nature.mesh(k[0] + "_far") if Nature._meshes.has(k[0] + "_far") else null
		if lo: var far := MeshInstance3D.new(); far.mesh = lo; far.visibility_range_begin = 60.0; far.visibility_range_end = 380.0; mi.add_child(far)
		else: mi.visibility_range_end = 380.0
	return {wheels = wheels, roll = 0.0, n = mi, s0 = 0.0, s = 0.0, lat = 0.0, way = 1.0, lane = 0.0, len = k[1], wide = wide, v = k[2], now = 0.0, yaw = 0.0, aside = 0.0, was = 0.0, deaf = i % 5 == 3, horn = 0.0, live = true}

func reset() -> void:
	for c: Dictionary in list: c.s = c.s0; c.lat = c.lane; c.now = 0.0; c.yaw = 0.0; c.aside = 0.0; c.was = 0.0; c.horn = 0.0; c.live = true; c.n.visible = true; _place(c); c.n.reset_physics_interpolation()
	_near.clear()

## Traffic on or off (online races: a switch of the host)
var _kept: Array = []
func use(yes: bool) -> void:
	if _kept.is_empty(): _kept = [list, lines, others]
	list = _kept[0] if yes else []; lines = _kept[1] if yes else [[], []]; others = _kept[2] if yes else []
	for l: Array in [_kept[0], _kept[2]]: for c: Dictionary in l: c.n.visible = yes

## Online: the cars of the host count. a: s and speed of every car, age: seconds since then
func correct(a: PackedFloat32Array, age: float) -> void:
	for i in list.size():
		var c: Dictionary = list[i]; var off: float = gap(a[i * 2] + a[i * 2 + 1] * age * c.way, c.s)
		if not is_finite(off): continue
		c.s = fposmod(c.s + (off if absf(off) > 12.0 else off * 0.25), _track.length); c.now = lerpf(c.now, clampf(a[i * 2 + 1], 0.0, 25.0), 0.3)
		if absf(off) > 12.0: _place(c); c.n.reset_physics_interpolation()

func _place(c: Dictionary) -> void:
	var a: Vector3 = _track.place(c.s - c.len * 0.3 * c.way, c.lat); var b: Vector3 = _track.place(c.s + c.len * 0.3 * c.way, c.lat); var d := b - a
	c.n.position = (a + b) * 0.5; c.n.rotation = Vector3(atan2(d.y, Vector2(d.x, d.z).length()), atan2(-d.x, -d.z) - c.yaw, 0)

## Distance from b to a along the lap, + = a is further
func gap(a: float, b: float) -> float: return fposmod(a - b + _track.length * 0.5, _track.length) - _track.length * 0.5

func look(racers: Array) -> void:                             # who is near whom, once per step
	for r: Node3D in racers:
		var l: Array = []
		for c: Dictionary in list: if absf(gap(c.s, r.s)) < 80.0: l.append(c)
		if r.lat > 4.0: 
			for c: Dictionary in others: if absf(gap(c.s, r.s)) < 40.0: l.append(c)
		_near[r] = l

func tick(dt: float, racers: Array, things: Array) -> void:
	honks.clear(); var eye: float = racers[0].s; look(racers); var near_things: Array = things.filter(func(t: Dictionary) -> bool: return t.on and t.kind != "hole" and absf(t.lat) < 6.0 and absf(gap(t.s, eye)) < ACTIVE)
	for c: Dictionary in others: c.top = INF
	for d in 2:
		var line: Array = lines[d]
		for i in line.size():
			var c: Dictionary = line[i]; var top: float = c.v; var want: float = c.lane; var way: float = c.way; var live: bool = absf(gap(c.s, eye)) < ACTIVE
			if live != c.live: c.live = live; c.n.visible = live; if live: _place(c); c.n.reset_physics_interpolation()
			var ahead: float = fposmod((line[(i + 1) % line.size()].s - c.s) * way, _track.length); top = minf(top, maxf(0.0, (ahead - KEEP) * 0.5))
			for r: Node3D in racers:                               # never drive into the back of a rickshaw, or over one that lies on the road
				var g: float = gap(r.s, c.s) * way - c.len * 0.5 - 1.6
				if g < -1.0 or g > 42.0 or absf(r.lat - c.lat) > c.wide * 0.5 + 1.0: continue
				top = minf(top, maxf(0.0, r.speed * way) + maxf(0.0, g - 2.0) * (0.6 if way > 0 else 0.35))
				if way < 0 and r == racers[0] and c.horn <= 0 and r.speed > 5: c.horn = 5.0; honks.append(c)
			for q: Dictionary in people:                           # and for people on the road
				var g: float = gap(q.s, c.s) * way - c.len * 0.5 - 1.2
				if g > -1.0 and g < 32.0 and absf(q.lat - c.lat) < c.wide * 0.5 + 0.9: top = minf(top, maxf(0.0, g - 1.5) * 0.8)
			c.horn = maxf(0.0, c.horn - dt)
			if not live: c.now = move_toward(c.now, top, dt * 9.0); c.s = fposmod(c.s + c.now * dt * way, _track.length); c.lat = c.lane; continue
			c.aside = maxf(0.0, c.aside - dt); var own: float = signf(c.lane); var edge: float = 5.05 - c.wide * 0.5
			if c.aside > 0: want = own * edge                      # heard the bell: over to the edge
			for t: Dictionary in near_things:                      # round cones and crates, but always in its own half
				var g: float = gap(t.s, c.s) * way
				if g < -5.0 or g > 30.0 or absf(t.lat - want) > c.wide * 0.5 + 0.75: continue
				var best: float = want; var cost := INF
				for x: float in [t.lat + c.wide * 0.5 + 0.8, t.lat - c.wide * 0.5 - 0.8]: if x * own > c.wide * 0.5 - 0.1 and x * own < edge + 0.05 and absf(x - c.lat) < cost: cost = absf(x - c.lat); best = x
				want = best
			c.now = move_toward(c.now, top, dt * (9.0 if top < c.now else 3.0))
			var old: float = c.lat; c.lat = move_toward(c.lat, want, dt * minf(2.6 if c.aside > 0 else 1.5, c.now * 0.2)); c.yaw = lerpf(c.yaw, atan2(c.lat - old, maxf(0.02, c.now * dt)) * way if c.now > 1.0 else 0.0, minf(1.0, dt * 5.0))
			c.s = fposmod(c.s + c.now * dt * way, _track.length); c.roll = fposmod(c.roll + c.now * dt / 0.315, TAU); _place(c)
			for w: MeshInstance3D in c.wheels: w.rotation.x = -c.roll
	for q: Dictionary in people:                                   # somebody on foot on the second road
		if q.lat > 5.0:
			for c: Dictionary in others:
				var g: float = gap(q.s, c.s) * c.way - c.len * 0.5 - 1.2
				if g > -1.0 and g < 26.0 and absf(q.lat - c.lat) < c.wide * 0.5 + 0.9: c.top = minf(c.top, maxf(0.0, g - 1.5) * 0.8)
	for r: Node3D in racers:                                       # vehicles on the second road brake for riders too
		if r.lat < 5.0: continue
		for c: Dictionary in _near[r]:
			if not c.has("top"): continue
			var g: float = gap(r.s, c.s) * c.way - c.len * 0.5 - 1.6
			if g > -1.0 and g < 26.0 and absf(r.lat - c.lat) < c.wide * 0.5 + 1.0:
				c.top = minf(c.top, maxf(0.0, r.speed * c.way) + maxf(0.0, g - 2.0) * 0.5)
				if c.way < 0 and r == racers[0] and c.horn <= 0 and r.speed > 5: c.horn = 5.0; honks.append(c)

## The bell: cars up to 45 m ahead move over for 4 seconds. One in five does not listen. Returns [moving over, not listening]
func bell(r: Node3D) -> Array:
	var n := [0, 0]
	for c: Dictionary in lines[0]:
		var g: float = gap(c.s, r.s)
		if g < 0 or g > 45.0 or r.lat > 6.0: continue
		if c.deaf: n[1] += 1
		else: c.aside = 4.0; n[0] += 1
	return n

## A car close in front in the same line, driving the same way
func ahead(s: float, lat: float, far: float) -> bool:
	for c: Dictionary in lines[0]:
		var g: float = gap(c.s, s)
		if g > c.len * 0.5 and g < far + c.len * 0.5 and absf(c.lat - lat) < 1.0: return true
	return false

## True in the moment a rickshaw has passed a car fast and very close, without touching it
func near_miss(r: Node3D) -> bool:
	var yes := false
	for c: Dictionary in _near.get(r, []):
		var g: float = gap(r.s, c.s)
		if c.was < 0 and c.was > -6 and g >= 0 and r.crash <= 0 and r.safe <= 0 and r.speed - c.now * c.way > 4.0 and r.touched <= 0: yes = yes or absf(r.lat - c.lat) - c.wide * 0.5 - 0.68 < 0.75
		c.was = g
	return yes

## A rickshaw against every car: hard from the front or behind = tips over, a touch = pushed aside
func hit(r: Node3D) -> void:
	if r.crash > 0: return
	for c: Dictionary in _near.get(r, []):
		var ds: float = gap(r.s, c.s); var dl: float = r.lat - c.lat
		var over_s: float = c.len * 0.5 + 1.15 - absf(ds); var over_l: float = c.wide * 0.5 + 0.68 - absf(dl)
		if over_s <= 0 or over_l <= 0: continue
		if r.safe > 0: r.safe = maxf(r.safe, 0.12); continue        # still protected: stays so until he is clear of the car
		r.touched = 1.0
		var f: Vector3 = _track.dir(r.s); var side: Vector3 = _track.side(r.s); var sg: float = signf(dl) if dl != 0 else 1.0; var to: float = signf(ds)
		var bang: float = (r.vel.dot(f) - c.now * c.way) * -to
		if over_s < over_l + maxf(0.0, bang) * 0.02:
			r.position += f * to * over_s
			if bang > 0: r.vel += f * to * minf(bang * 1.15, maxf(0.0, r.vel.dot(f) * -to) * 1.25 + 2.0)
			if bang > 7.0: r.why = "car %s closing %.0f at lat %.1f" % ["behind" if c.way > 0 else "oncoming", bang, r.lat]; r.fall(sg, bang)
			elif bang > 1.5: r.events.append("bump")
		else:
			bang = -r.vel.dot(side) * sg; r.position += side * sg * over_l
			if bang > 0: r.vel += side * sg * bang * 1.2
			if bang > 1.5: r.events.append("bump")

## For the computer racers: the best side offset between all cars and things ahead. Returns (offset, how blocked it still is)
func way_round(r: Node3D, want: float, things: Array, bold: float) -> Vector2:
	var block: Array = []                                       # [side offset, half width, cost, seconds until there]
	for c: Dictionary in _near.get(r, []):
		if absf(c.lat) > 6.5: continue
		var g: float = gap(c.s, r.s); var close: float = r.speed - c.now * c.way; var free: float = g - c.len * 0.5 - 1.2
		if g < -c.len * 0.5 - 1.3 or free > maxf(9.0, close * 3.0): continue
		block.append([c.lat, c.wide * 0.5 + 0.68 + 0.42 * bold, 60.0 - 45.0 * clampf(free / maxf(9.0, close * 3.0), 0.0, 1.0), maxf(0.0, free) / maxf(1.0, close)])
	for t: Dictionary in things:
		if not t.on or absf(t.lat) > 6.0: continue
		var g: float = gap(t.s, r.s)
		var far: float = t.get("long", 0.0); g -= far
		if g > -2.0 * far and g < 50.0: g = maxf(g, 0.0); block.append([t.lat, t.get("wide", 0.55) + 0.95, (34.0 if t.kind != "cone" else 14.0) * (1.0 - 0.7 * g / 50.0), maxf(0.0, g - 1.0) / maxf(1.0, r.speed)])
	if block.is_empty(): return Vector2(want, 0.0)
	var best := want; var low := INF; var jam := 0.0
	for k in range(-1, 13):
		var x: float = clampf(want, -4.3, 4.3) if k < 0 else -4.3 + k * 0.716; var cost: float = absf(x - want) * 1.0 + absf(x - r.lat) * 0.8; var hard := 0.0
		for b: Array in block:
			if absf(x - b[0]) < b[1]: hard += b[2]
			else:                                                  # free there, but can he be past the edge before they meet?
				var edge: float = b[0] + b[1] * signf(x - b[0]); var way: float = (edge - r.lat) * signf(x - b[0])
				if way > 0 and way / 2.7 + 0.25 > b[3]: hard += b[2] * clampf(way / 1.2, 0.3, 1.0)
		if cost + hard < low: low = cost + hard; best = x; jam = hard
	return Vector2(best, jam)

# ---------------------------------------------------------------- solid for people on foot
## Everything big near s as boxes: [s, lat, half length, half width, speed along the lap, height]
func boxes(s: float, mates: Array, me: Node3D) -> Array:
	var out: Array = []
	for l: Array in [list, others]:
		for c: Dictionary in l: if absf(gap(c.s, s)) < 16.0: out.append([c.s, c.lat, c.len * 0.5, c.wide * 0.5, c.now * c.way, 3.1 if c.len > 8 else 1.6])
	for r: Node3D in mates: if absf(gap(r.s, s)) < 8.0: out.append([r.s, r.lat, 1.15, 0.80 if r == me or r.crash > 0 else 0.6, 0.0, 1.0])
	return out

## Moves a point out of the boxes, to the nearest side that is still on the road. Returns [s, lat, speed of the vehicle that touched it, touched]
func push_out(s: float, lat: float, rad: float, bx: Array, high: float) -> Array:
	var hit := 0.0; var yes := false
	for k in 3:
		var again := false
		for b: Array in bx:
			var ds: float = gap(s, b[0]); var dl: float = lat - b[1]; var hx: float = b[2] + rad; var hy: float = b[3] + rad
			if absf(ds) >= hx or absf(dl) >= hy or high > b[5]: continue
			var bd: Vector2 = _track.bounds(s, lat); var best := INF; var to := Vector2(s, lat)
			for e: Array in [[hx - ds, Vector2(b[0] + hx + 0.01, lat)], [hx + ds, Vector2(b[0] - hx - 0.01, lat)], [hy - dl, Vector2(s, b[1] + hy + 0.01)], [hy + dl, Vector2(s, b[1] - hy - 0.01)]]:
				if e[0] < best and e[1].y > bd.x + 0.3 and e[1].y < bd.y - 0.3: best = e[0]; to = e[1]
			s = fposmod(to.x, _track.length); lat = to.y; yes = true; again = true; if absf(b[4]) > absf(hit): hit = b[4]
		if not again: break
	return [s, lat, hit, yes]

static func _crosses(a: Vector2, b: Vector2, hx: float, hy: float) -> bool:   # line against a box round the origin
	var d := b - a; var t0 := 0.0; var t1 := 1.0
	for e: Array in [[a.x, d.x, hx], [a.y, d.y, hy]]:
		if absf(e[1]) < 0.0001:
			if absf(e[0]) >= e[2]: return false
			continue
		var u: float = (-e[2] - e[0]) / e[1]; var w: float = (e[2] - e[0]) / e[1]; t0 = maxf(t0, minf(u, w)); t1 = minf(t1, maxf(u, w))
	return t0 < t1

## The next point to walk to on the way round whatever stands between here and the goal
func detour(s: float, lat: float, goal: Vector2, rad: float, bx: Array) -> Vector2:
	var near := INF; var out := goal
	for b: Array in bx:
		var p := Vector2(gap(s, b[0]), lat - b[1]); var g := Vector2(gap(goal.x, b[0]), goal.y - b[1]); var hx: float = b[2] + rad; var hy: float = b[3] + rad
		if absf(g.x) < hx and absf(g.y) < hy or not _crosses(p, g, hx, hy) or p.length() > near: continue
		var best := INF; var bd: Vector2 = _track.bounds(s, lat)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var c := Vector2(sx * (hx + 0.12), sy * (hy + 0.12)); if c.y + b[1] < bd.x + 0.3 or c.y + b[1] > bd.y - 0.3 or _crosses(p, c, hx, hy): continue
				var way: float = p.distance_to(c) + c.distance_to(g) + (2.0 * minf(hx, hy) if _crosses(c, g, hx, hy) else 0.0)
				if way < best and p.distance_to(c) > 0.1: best = way; near = p.length(); out = Vector2(b[0] + c.x, b[1] + c.y)
	return out
