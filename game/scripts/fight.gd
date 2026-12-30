extends RefCounted
## Hitting, balance and slipstream. Works only on the numbers of the racers; the arm itself moves in racer.gd.
## lat: + = right. swing_side: + = hits to the right.

static var allowed := true      # switched off by the host of an online race
const PUNCH := 0.30            # balance lost by a punch of the player
const STICK := 0.50            # ... with the bamboo stick
const RIVAL := 0.85            # hits of the computer racers count this much
const REACH := 2.25            # metres to the side, middle to middle (rickshaws touch at 1.42)
const REACH_STICK := 3.0
const ALONG := 2.1             # metres in front or behind
const WIND_UP := 0.12          # seconds before the hit lands: player
const WIND_UP_RIVAL := 0.38    # rivals lift the arm early, so you can get away
const AFTER := 0.32
const SHOVE := 5.0             # m/s sideways
const HEAL := 0.05             # balance per second, 2.5 s after the last hit
const DRAFT_TIME := 0.9        # seconds behind somebody until the slipstream pulls
const TOW_TIME := 1.6

static func along(a: Node3D, b: Node3D) -> float: var l: float = a.track.length; return fposmod(b.s - a.s + l * 0.5, l) - l * 0.5

static func reach(r: Node3D) -> float: return REACH_STICK if r.stick > 0 else REACH

## Nearest racer beside r that can be hit, or null
static func target(r: Node3D, racers: Array, extra := 0.0) -> Node3D:
	var best: Node3D = null; var d := INF
	for q: Node3D in racers:
		if q == r or q.crash > 0 or q.safe > 0 or q.finished: continue
		var x: float = absf(q.lat - r.lat); var y: float = absf(along(r, q))
		if y < ALONG + extra and x < reach(r) + extra and x + y * 0.5 < d: d = x + y * 0.5; best = q
	return best

static func swing(r: Node3D, racers: Array) -> void:
	if not allowed or r.swing >= 0 or r.cool > 0 or r.crash > 0 or r.finished: return
	var q := target(r, racers, 1.2); r.swing = 0.0; r.struck = false; r.swing_side = signf(q.lat - r.lat + 0.001) if q else (-signf(r.steer) if absf(r.steer) > 0.2 else 1.0); r.events.append("swing")

static func step(dt: float, racers: Array, cars: RefCounted) -> void:
	for r: Node3D in racers:
		r.cool = maxf(0, r.cool - dt); r.hurt = maxf(0, r.hurt - dt); r.grudge_time = maxf(0, r.grudge_time - dt); r.tow = maxf(0, r.tow - dt); r.slip = maxf(0, r.slip - dt)
		if r.hurt <= 0: r.balance = minf(1.0, r.balance + HEAL * dt)
		if r.crash > 0: r.swing = -1.0; r.draft = 0.0; continue
		if r.swing >= 0:
			r.swing += dt; var up: float = r.wind_up()
			if r.swing >= up and not r.struck:
				r.struck = true
				if not r.remote: _strike(r, racers)
			if r.swing > up + AFTER: r.swing = -1.0; r.cool = 0.12 if r.is_player else randf_range(0.9, 1.8)
		if r.remote: continue
		# slipstream: close behind a racer or a car, in the same line
		var tail := false
		if r.speed > 11:
			for q: Node3D in racers:
				if q != r and q.crash <= 0 and absf(q.lat - r.lat) < 0.9: var g := along(r, q); tail = tail or g > 1.8 and g < 11.0
			tail = tail or cars.ahead(r.s, r.lat, 14.0)
		r.draft = clampf(r.draft + (dt / DRAFT_TIME if tail else -dt * 1.5), 0, 1)
		if r.draft >= 1.0:
			if r.tow <= 0: r.events.append("tow")
			r.tow = TOW_TIME

static func _strike(r: Node3D, racers: Array) -> void:
	var q := target(r, racers)
	if q == null or signf(q.lat - r.lat + 0.001) != r.swing_side: return
	var stick: bool = r.stick > 0
	if stick: r.stick -= 1
	if q.remote: q.jerk(r.swing_side, 11.0 if stick else 8.0); q.events.append("stick" if stick else "punch"); r.sent.append([q.slot, r.swing_side, stick])      # his PC decides the rest
	else: take(r, q, r.swing_side, stick)

## q is hit by r, from r towards side
static func take(r: Node3D, q: Node3D, way: float, stick: bool) -> void:
	var side: Vector3 = r.track.side(q.s) * way; q.hit_side = way; q.hit_by = r.slot
	q.balance -= (STICK if stick else PUNCH) * (1.0 if r.is_player else RIVAL); q.hurt = 2.5; q.grudge = r; q.grudge_time = 12.0; q.vel = q.vel * 0.92 + side * SHOVE; q.events.append("stick" if stick else "punch"); q.jerk(way, 11.0 if stick else 8.0)
	if q.balance <= 0.001:
		q.balance = 1.0; q.by = r; q.why = "fight"; q.fall(-way)
		if not r.remote: r.downs += 1; r.stamina = minf(1.0, r.stamina + 0.4); r.events.append("down")
