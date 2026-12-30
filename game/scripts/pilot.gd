extends RefCounted
## Computer racer: looks ahead, takes the inside of bends, steers round others and obstacles, and fights in its own way.
## fight: how often it hits (0 = never). hunt: rides over to others. block: rides in front of those behind.
## tail: sits in the slipstream. save: keeps its sprint for the end of the lap.

const STYLE := {
	"Signature": {fight = 1.0, hunt = 1.0, block = 0.0, tail = 0.0, save = false, about = "hits everybody"},
	"Afzal": {fight = 0.35, hunt = 0.0, block = 0.0, tail = 0.0, save = true, about = "saves his sprint for the end"},
	"Aryan": {fight = 0.0, hunt = 0.0, block = 0.0, tail = 1.0, save = false, about = "never hits first"},
	"Farhan": {fight = 0.7, hunt = 0.3, block = 1.0, tail = 0.0, save = false, about = "blocks your way"},
	"Rakib": {fight = 0.5, hunt = 0.0, block = 0.0, tail = 0.5, save = false, about = ""},
	"Ifty": {fight = 0.4, hunt = 0.0, block = 0.0, tail = 0.0, save = false, about = ""}}
const Fight := preload("res://scripts/fight.gd")

## Catch-up help: more speed the further a computer racer is behind the leader, never more than HELP_MAX.
## Those ahead of the player ease off a little (at most EASE_MAX), so the race stays together. Only speed changes, never the place.
const HELP_FROM := 20.0; const HELP_FULL := 260.0; const HELP_MAX := 0.15; const EASE_MAX := 0.085
static func rubber(r: Node3D, player: Node3D, lead: float) -> float:
	var help: float = HELP_MAX * clampf((lead - r.progress - HELP_FROM) / (HELP_FULL - HELP_FROM), 0.0, 1.0); var front: float = r.progress - player.progress
	return help if front <= 0.0 else help * 0.35 - minf(front / 380.0, EASE_MAX)

static func think(r: Node3D, racers: Array, obstacles: Array, cars: RefCounted) -> Dictionary:
	var t: RefCounted = r.track; var me: Dictionary = STYLE[r.title]
	var look: float = 7.0 + r.speed * 0.56
	var bend: float = (t.bend_at(r.s + look) + t.bend_at(r.s + look + 12)) * 0.5
	var want: float = clampf(r.lane + bend * 75.0, -3.8, 3.8)
	var angry: bool = r.grudge_time > 0
	for q: Node3D in racers:
		if q == r or q.crash > 0: continue
		var gap: float = q.progress - r.progress; var foe: bool = me.hunt > 0 or angry and r.grudge == q
		if foe and absf(gap) < 5.0 and r.cool <= 0.4 and absf(q.lat - r.lat) < 5.0: want = q.lat + 1.75 * (1.0 if r.lat >= q.lat else -1.0)       # alongside, within reach
		elif me.block > 0 and gap < -2.0 and gap > -9.0 and q.speed > r.speed - 1.0: want = lerpf(want, q.lat, 0.7)
		elif me.tail > 0 and gap > 4.5 and gap < 13.0 and r.tow < 0.8: want = q.lat
		elif gap > 0.5 and gap < 10 and absf(q.lat - want) < 1.7 and q.speed < r.speed + 1.0: want = q.lat + (1.95 if (q.lat < 0) else -1.95)
	var way: Vector2 = cars.way_round(r, want, obstacles, 1.0 - 0.25 * clampf(r.rubber / HELP_MAX, 0.0, 1.0)); want = clampf(way.x, -4.3, 4.3)
	var aim: Vector3 = t.place(r.s + look, want) - r.position
	var err: float = wrapf(atan2(aim.x, aim.z) - r.yaw, -PI, PI)
	var foe_near := Fight.target(r, racers); var hit: bool = foe_near != null and r.cool <= 0 and r.swing < 0 and randf() < (0.06 if angry and r.grudge == foe_near else 0.045 * me.fight)
	var dash: bool = r.stamina > 0.55 or (r.sprinting and r.stamina > 0.1)
	if me.save: dash = dash and r.progress > t.length * 0.72
	return {steer = clampf(err * 2.7, -1, 1), throttle = 1.0, brake = 1.0 if absf(err) > 0.75 and r.speed > 9 else 1.0 if way.y > 34.0 and r.speed > 9 else 0.8 if way.y > 17.0 and r.speed > 11.5 else 0.0, drift = false, hit = hit, sprint = dash and way.y < 6.0 and absf(bend) < 0.012 and (r.rubber > -0.04 or me.save)}
