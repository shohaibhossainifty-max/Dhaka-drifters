extends RefCounted
## The rider after a crash: thrown off, slides, gets up, runs back, lifts the rickshaw and climbs on again.
## The whole body is moved here from limb directions (no physics engine): every step blends towards the next posture.
## Directions are in the body's own space: x = left, y = up, z = forward.

enum {OFF, FLY, LIE, UP, RUN, READY, LIFT, MOUNT}
const RUN_SPEED := 5.8         # player holding the pedal key
const WALK_SPEED := 2.6        # player without any key: walks back by himself, so nobody can get stuck
const RIVAL_SPEED := 5.2
const SPRINT_SPEED := 7.6      # player with the sprint key
const NEAR := 2.5              # so close to the rickshaw he can lift it
const PATIENCE := 5.0          # seconds without any key: he goes back by himself
const RAD := 0.30              # half the width of a man
static var cars: RefCounted    # road_cars.gd: everything he cannot walk through
static var mates: Array = []
const LIFT_TIME := 0.85
const MOUNT_TIME := 0.38
const GRAVITY := 10.5
const LIMBS := [["spine_01", "neck_01"], ["neck_01", "head"], ["upperarm_l", "lowerarm_l"], ["lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r"], ["lowerarm_r", "hand_r"], ["thigh_l", "calf_l"], ["calf_l", "foot_l"], ["foot_l", "ball_l"], ["thigh_r", "calf_r"], ["calf_r", "foot_r"], ["foot_r", "ball_r"]]
const SOLID := {"head": 0.15, "hand_l": 0.05, "hand_r": 0.05, "ball_l": 0.025, "ball_r": 0.025, "foot_l": 0.075, "foot_r": 0.075, "calf_l": 0.075, "calf_r": 0.075, "pelvis": 0.13, "spine_03": 0.14, "neck_01": 0.08, "lowerarm_l": 0.055, "lowerarm_r": 0.055, "upperarm_l": 0.09, "upperarm_r": 0.09}

var state := OFF
var t := 0.0
var pos := Vector3.ZERO        # pelvis
var last := Vector3.ZERO
var vel := Vector3.ZERO
var ground := Vector3.ZERO     # point on the road under him
var s := 0.0
var lat := 0.0
var yaw := 0.0
var lift := 0.0                # 0 = lies on its side, 1 = stands
var thrown := 0.0              # metres, for the tests
var r: Node3D
var idle := 0.0
var alone := false             # walks back and lifts by himself
var free := false              # moved with the keys
var close := false             # near enough to lift
var _stuck := 0.0
var _hint := 0
var _from := Vector3.ZERO
var _basis := Basis()
var _dirs: PackedVector3Array
var _phase := 0.0
var _flight := 1.0
var _pitch := 1.0
var _dir := Vector3.FORWARD
var _seat := Transform3D()
var _ids := {}

func _init(racer: Node3D) -> void:
	r = racer
	for nm: String in SOLID: _ids[nm] = r.skeleton.find_bone(nm)
	for e: Array in LIMBS: for nm: String in e: _ids[nm] = r.skeleton.find_bone(nm)

func on() -> bool: return state != OFF
func done() -> bool: return state == OFF and lift >= 1.0

func _joint(nm: String) -> Vector3: return r.skeleton.global_transform * r.skeleton.get_bone_global_pose(_ids[nm]).origin

## force = speed of the impact in m/s: decides how far and how high he flies
func start(force: float) -> void:
	_basis = r.rig.global_basis.orthonormalized(); _dirs = PackedVector3Array()
	for e: Array in LIMBS: _dirs.append(_basis.inverse() * (_joint(e[1]) - _joint(e[0])).normalized())
	pos = _joint("pelvis"); last = pos; _from = pos; _dir = r.forward(); var v: float = clampf(force * 0.55, 2.6, 10.5); vel = _dir * v + r.track.side(r.s) * r.crash_side * -0.9 + Vector3(0, clampf(1.7 + force * 0.13, 2.4, 5.0), 0)
	_flight = 2.0 * vel.y / GRAVITY + 0.12; _pitch = PI * 0.5 if force < 19.0 else PI * 2.5; yaw = atan2(_dir.x, _dir.z); side_ = r.crash_side; state = FLY; t = 0.0; lift = 0.0; thrown = 0.0; idle = 0.0; alone = false; free = false; close = false; _stuck = 0.0; s = r.s; lat = r.lat; _hint = r.idx; r.rig.top_level = true

func stop() -> void:
	state = OFF; r.rig.top_level = false; r.rig.transform = Transform3D.IDENTITY; r.skeleton.reset_bone_poses(); r.rig.reset_physics_interpolation()

## Hit by a moving vehicle while on foot
func knock(way: Vector3, v: float) -> void:
	_dir = way; vel = way * minf(v * 0.55, 7.0) + Vector3(0, 2.6, 0); _from = pos; _flight = 2.0 * vel.y / GRAVITY + 0.12; _pitch = PI * 0.5; yaw = atan2(way.x, way.z); state = FLY; t = 0.0; r.events.append("bump")

## Vehicles and rickshaws are solid: he is moved out to their side
func _solid() -> void:
	if cars == null or state == LIFT or state == MOUNT: return
	var q: Vector2 = r.track.locate(pos, _hint); var o: Array = cars.push_out(q.x, q.y, RAD, cars.boxes(q.x, mates, r).filter(func(b: Array) -> bool: return state != FLY or b[0] != r.s), maxf(0.0, pos.y - r.track.height(q.x, q.y) - 0.9))
	if not o[3]: return
	var p: Vector3 = r.track.centre(o[0]) + r.track.side(o[0]) * float(o[1]); var y := pos.y; pos = Vector3(p.x, y, p.z); _stuck += 1 / 60.0
	if state == FLY: vel.x *= 0.55; vel.z *= 0.55
	elif absf(o[2]) > 4.0: knock(r.track.dir(o[0]) * signf(o[2]), absf(o[2]))

## Beside the rickshaw, on the side it fell to
func _beside() -> Vector3:
	var f: Vector3 = r.forward(); var out := Vector3.ZERO
	for sd: float in [side_, -side_]:                                # the other side if a car stands there
		var p: Vector3 = r.position + Vector3(f.z, 0, -f.x) * sd * lerpf(2.05, 1.15, lift); var q: Vector2 = r.track.locate(p, r.idx); var bd: Vector2 = r.track.bounds(q.x, r.lat); var l: float = clampf(q.y, bd.x + 0.3, bd.y - 0.3); p = r.track.place(q.x, l)
		if out == Vector3.ZERO: out = p
		if cars == null or state >= READY: return p
		if not cars.push_out(q.x, l, RAD, cars.boxes(q.x, mates, r), 0.0)[3]: side_ = sd; return p
	return out
var side_ := 1.0

func tick(dt: float, inp: Dictionary) -> void:
	if state == OFF: return
	t += dt; last = pos; var want: PackedVector3Array; var turn := Basis(Vector3.UP, yaw); var quick := 14.0; var fixed := true
	match state:
		FLY:
			vel.y -= GRAVITY * dt; pos += vel * dt; fixed = false; var k := clampf(t / _flight, 0.0, 1.0); turn = Basis(Vector3.UP.cross(_dir).normalized(), _pitch * k) * turn; want = _splayed(t * 9.0, 1.0 - k * 0.5); quick = 10.0
			if t > _flight * 0.6: _floor_check(dt)
			if vel.y == 0.0 and Vector2(vel.x, vel.z).length() < 0.5 and k >= 1.0: state = LIE; t = 0.0; thrown = Vector2(pos.x - _from.x, pos.z - _from.z).length()
		LIE:
			turn = Basis(Vector3.UP.cross(_dir).normalized(), PI * 0.5) * turn; want = _splayed(0.0, 0.5)
			if t > 0.35: state = UP; t = 0.0
		UP:
			want = _crouch() if t < 0.32 else _stand(); quick = 9.0
			if t > 0.6: state = RUN; t = 0.0; r.events.append("foot")
		RUN: want = _run(dt, inp); turn = Basis(Vector3.UP, yaw)
		READY:
			want = _crouch(); _face(dt)
			if not r.is_player or free or inp.get("hit", false) or t > 0.55: state = LIFT; t = 0.0; r.events.append("lift")
			turn = Basis(Vector3.UP, yaw)
		LIFT:
			lift = clampf(t / LIFT_TIME, 0.0, 1.0); want = _push(lift); _face(dt); turn = Basis(Vector3.UP, yaw); var p := _beside(); pos.x = lerpf(pos.x, p.x, minf(1.0, dt * 12.0)); pos.z = lerpf(pos.z, p.z, minf(1.0, dt * 12.0))
			if t >= LIFT_TIME: lift = 1.0; state = MOUNT; t = 0.0; _from = pos
		MOUNT:
			var k := smoothstep(0.0, 1.0, minf(1.0, t / MOUNT_TIME)); var f: Vector3 = r.forward(); var seat: Vector3 = r.position + Vector3(0, 1.02, 0) + f * -0.10; fixed = false; pos = _from.lerp(seat, k) + Vector3(0, 0.35 * sin(PI * k), 0); yaw = lerp_angle(yaw, r.yaw, minf(1.0, dt * 12.0)); turn = Basis(Vector3.UP, yaw); want = _seated()
			if t >= MOUNT_TIME: stop(); return
	_solid()
	var q: Vector2 = r.track.locate(pos, _hint); var bd: Vector2 = r.track.bounds(q.x, q.y); var c: float = clampf(q.y, bd.x + 0.35, bd.y - 0.35)      # never into the lake or a wall
	if c != q.y: pos += r.track.side(q.x) * (c - q.y); q.y = c
	s = q.x; lat = q.y; _hint = int(s / r.track.ds) % r.track.n; ground = r.track.place(s, lat)
	var e := 1.0 - exp(-quick * dt); _basis = turn if state == FLY else Basis(_basis.get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), e))
	for i in _dirs.size(): _dirs[i] = _dirs[i].lerp(want[i].normalized(), e).normalized()
	_apply(fixed, dt)

## The rider of another PC: place and state come over the net, the movement of the body is made here
func follow(dt: float, d: Dictionary, age: float, raw: float) -> void:
	if d.foot == OFF or d.crash <= 0:
		if on(): stop()
		lift = 0.0; return
	if state == OFF: start(d.impact); pos = d.man
	if d.foot != state:
		if d.foot == FLY: _dir = Vector3(sin(d.face), 0, cos(d.face)); _flight = 2.0 * maxf(d.go.y, 2.0) / GRAVITY + 0.12; _pitch = PI * 0.5
		state = d.foot; t = 0.0
	t += dt; last = pos; lift = d.lift; vel = d.go if raw < 0.4 else Vector3.ZERO; var still: bool = state in [LIE, UP, READY, LIFT, MOUNT]
	var to: Vector3 = d.man if still else d.man + vel * age; var step := Vector3.ZERO if still else vel * dt; pos = to if pos.distance_to(to) > 5.0 else pos + step + (to - pos - step) * (1.0 - exp(-12.0 * dt)); yaw = lerp_angle(yaw, d.face, 1.0 - exp(-12.0 * dt))
	var turn := Basis(Vector3.UP, yaw); var over := Vector3.UP.cross(_dir).normalized(); var want: PackedVector3Array; var quick := 14.0
	match state:
		FLY: var k := clampf(t / _flight, 0.0, 1.0); turn = Basis(over, _pitch * k) * turn; want = _splayed(t * 9.0, 1.0 - k * 0.5); quick = 10.0
		LIE: turn = Basis(over, PI * 0.5) * turn; want = _splayed(0.0, 0.5)
		UP: want = _crouch() if t < 0.32 else _stand(); quick = 9.0
		RUN:
			var v := Vector2(vel.x, vel.z).length(); want = _stand()
			if v > 0.5: _phase = fposmod(_phase + v * dt * TAU / lerpf(1.35, 2.5, clampf((v - 1.5) / 4.0, 0, 1)), TAU); want = _stride(_phase, clampf((v - 1.0) / 4.5, 0.25, 1.0))
		READY: want = _crouch()
		LIFT: want = _push(lift)
		_: want = _seated()
	var q: Vector2 = r.track.locate(pos, r.idx if pos.distance_to(r.position) < 25.0 else _hint); s = q.x; lat = q.y; _hint = int(s / r.track.ds) % r.track.n; ground = r.track.place(s, lat)
	var e := 1.0 - exp(-quick * dt); _basis = turn if state == FLY else Basis(_basis.get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), e))
	for i in _dirs.size(): _dirs[i] = _dirs[i].lerp(want[i].normalized(), e).normalized()
	_apply(state != FLY and state != MOUNT, dt)

func _floor_check(dt: float) -> void:
	var low := _lowest(); var y: float = ground.y - low
	if pos.y <= y + 0.01: pos.y = y; vel.y = 0.0; var h := Vector2(vel.x, vel.z).move_toward(Vector2.ZERO, 11.0 * dt); vel.x = h.x; vel.z = h.y

## Lowest part of the body below the pelvis (negative)
func _lowest() -> float:
	var p := _joint("pelvis").y; var low := INF
	for nm: String in SOLID: low = minf(low, _joint(nm).y - float(SOLID[nm]) - p)
	return low

func _apply(fixed: bool, dt: float) -> void:
	var sk: Skeleton3D = r.skeleton; sk.reset_bone_poses(); r.rig.global_basis = _basis
	for i in LIMBS.size():
		var b: int = _ids[LIMBS[i][0]]; var g := sk.get_bone_global_pose(b); var cur: Vector3 = (sk.get_bone_global_pose(_ids[LIMBS[i][1]]).origin - g.origin).normalized(); var to: Vector3 = _dirs[i]
		if cur.dot(to) < -0.999: cur = (cur + Vector3(0.05, 0, 0)).normalized()
		g.basis = Basis(Quaternion(cur, to)) * g.basis; sk.set_bone_global_pose(b, g)
	if fixed: var y: float = ground.y - _lowest(); pos.y = lerpf(pos.y, y, 1.0 - exp(-20.0 * dt)); pos.y = maxf(pos.y, y - 0.01)
	else: pos.y = maxf(pos.y, ground.y - _lowest())                  # no hand or foot below the road, also in flight
	r.rig.global_position += pos - _joint("pelvis")

func _face(dt: float) -> void: var d: Vector3 = r.position - pos; yaw = lerp_angle(yaw, atan2(d.x, d.z), minf(1.0, dt * 10.0))

func _run(dt: float, inp: Dictionary) -> PackedVector3Array:
	var gap := Vector2(r.position.x - pos.x, r.position.z - pos.z).length(); close = gap < NEAR
	if inp.has("walk") and not alone:                               # the player walks where he wants, seen from the camera
		free = true; var go: Vector3 = inp.walk; var big := minf(1.0, go.length()); idle = 0.0 if big > 0.1 else idle + dt
		if idle > PATIENCE or close and inp.get("hit", false): alone = true; _stuck = 0.0
		elif big < 0.1: vel = Vector3.ZERO; return _stand()
		else:
			var v: float = (SPRINT_SPEED if inp.get("sprint", false) else RUN_SPEED) * big; yaw = lerp_angle(yaw, atan2(go.x, go.z), minf(1.0, dt * 12.0)); vel = go.normalized() * v; pos += vel * dt; _phase = fposmod(_phase + v * dt * TAU / 2.5, TAU); return _stride(_phase, 1.0)
	elif alone and inp.has("walk") and not close and inp.walk.length() > 0.1: alone = false; idle = 0.0
	var goal: Vector3 = _beside(); var to: Vector3 = goal - pos; to.y = 0; var d := to.length(); var fast := RIVAL_SPEED
	if cars and d > 0.3:                                             # round whatever stands in the way
		var a: Vector2 = r.track.locate(pos, _hint); var b: Vector2 = r.track.locate(goal, r.idx); var e: Vector2 = cars.detour(a.x, a.y, b, RAD, cars.boxes(a.x, mates, r))
		if e != b: to = r.track.place(e.x, e.y) - pos; to.y = 0
	if _stuck > 0.6 and gap < NEAR + 0.3: d = 0.0                     # a car stands where he should stand
	if r.is_player: fast = RUN_SPEED if free or inp.get("throttle", 0.0) > 0.2 else WALK_SPEED
	fast = minf(fast, 1.2 + d * 3.0)
	if d < 0.25: state = READY; t = 0.0; r.events.append("reach"); return _stand()
	var way := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	if r.is_player and not free and d > 2.5: way = way.rotated(Vector3.UP, clampf(inp.get("steer", 0.0), -1, 1) * 0.7)
	yaw = lerp_angle(yaw, atan2(way.x, way.z), minf(1.0, dt * 9.0)); vel = way * fast; pos += vel * dt; _phase = fposmod(_phase + fast * dt * TAU / lerpf(1.35, 2.5, clampf((fast - 1.5) / 4.0, 0, 1)), TAU)
	return _stride(_phase, clampf((fast - 1.0) / 4.5, 0.25, 1.0))

static func _swing(a: float) -> Vector3: return Vector3(0, -cos(a), sin(a))          # a leg or arm, + = forward

func _stride(a: float, big: float) -> PackedVector3Array:
	var o := _stand(); o[0] = Vector3(0.03 * sin(a), 1, 0.05 + 0.17 * big)
	for i in 2:
		var p := a + PI * i; var x := 1.0 if i == 0 else -1.0; var th := 0.12 + (0.38 + 0.36 * big) * sin(p); var knee := 0.12 + (0.55 + 0.95 * big) * maxf(0.0, cos(p + 0.35)); var arm := -(0.3 + 0.55 * big) * sin(p)
		o[6 + i * 3] = _swing(th) + Vector3(x * 0.05, 0, 0); o[7 + i * 3] = _swing(th - knee); o[8 + i * 3] = _swing(th - knee + 1.35)
		o[2 + i * 2] = _swing(arm) + Vector3(x * 0.22, 0, 0); o[3 + i * 2] = _swing(arm + 0.35 + 1.05 * big) + Vector3(-x * 0.10, 0, 0)
	return o

func _stand() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0, 1, 0.03), Vector3(0, 1, 0.25), Vector3(0.22, -1, 0), Vector3(0.08, -1, 0.25), Vector3(-0.22, -1, 0), Vector3(-0.08, -1, 0.25), Vector3(0.08, -1, 0.02), Vector3(0.02, -1, -0.06), Vector3(0.05, -0.35, 1), Vector3(-0.08, -1, 0.02), Vector3(-0.02, -1, -0.06), Vector3(-0.05, -0.35, 1)])

func _crouch() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0, 1, 0.75), Vector3(0, 1, 0.5), Vector3(0.25, -0.9, 0.6), Vector3(0.0, -0.6, 0.9), Vector3(-0.25, -0.9, 0.6), Vector3(0.0, -0.6, 0.9), Vector3(0.22, -0.62, 0.85), Vector3(0.0, -1, -0.55), Vector3(0.05, -0.35, 1), Vector3(-0.22, -0.72, 0.65), Vector3(0.0, -0.9, -0.75), Vector3(-0.05, -0.5, 1)])

func _push(k: float) -> PackedVector3Array:                  # both hands under the frame, up from the knees
	var c := _crouch(); var e := PackedVector3Array([Vector3(0, 1, 0.42), Vector3(0, 1, 0.1), Vector3(0.2, 0.05, 1), Vector3(0.02, 0.35, 1), Vector3(-0.2, 0.05, 1), Vector3(-0.02, 0.35, 1), Vector3(0.1, -1, 0.55), Vector3(0.02, -1, -0.15), Vector3(0.05, -0.35, 1), Vector3(-0.1, -1, -0.35), Vector3(-0.02, -0.9, -0.6), Vector3(-0.05, -0.6, 1)])
	for i in c.size(): c[i] = c[i].normalized().lerp(e[i].normalized(), smoothstep(0.0, 0.9, k))
	return c

func _seated() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0, 1, 0.35), Vector3(0, 1, 0.1), Vector3(0.25, -0.7, 0.8), Vector3(0.0, -0.35, 1), Vector3(-0.25, -0.7, 0.8), Vector3(0.0, -0.35, 1), Vector3(0.15, -0.45, 1), Vector3(0, -1, -0.1), Vector3(0, -0.3, 1), Vector3(-0.15, -0.8, 0.8), Vector3(0, -1, -0.2), Vector3(0, -0.3, 1)])

func _splayed(a: float, wild: float) -> PackedVector3Array:   # arms and legs fly about, each in its own rhythm
	var w := func(i: float) -> float: return sin(a * (0.7 + i * 0.13) + i * 2.1) * wild
	return PackedVector3Array([Vector3(0.15 * w.call(1), 1, -0.12 + 0.25 * w.call(2)), Vector3(0.1, 1, 0.3 * w.call(3)), Vector3(0.9, 0.45 + 0.6 * w.call(4), 0.25 + 0.5 * w.call(5)), Vector3(0.6, 0.7, 0.2 + 0.6 * w.call(6)), Vector3(-0.95, 0.2 + 0.6 * w.call(7), 0.2 + 0.5 * w.call(8)), Vector3(-0.7, 0.45 + 0.5 * w.call(9), 0.3), Vector3(0.32, -1, 0.15 + 0.7 * w.call(10)), Vector3(0.12, -1, -0.45 - 0.35 * absf(w.call(11))), Vector3(0.1, -0.9, 0.5), Vector3(-0.28, -1, 0.05 + 0.7 * w.call(12)), Vector3(-0.1, -1, -0.2 - 0.4 * absf(w.call(13))), Vector3(-0.1, -0.9, 0.5)])
