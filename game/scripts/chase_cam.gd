extends RefCounted
## Chase camera on springs. Acceleration (not speed) pulls it back and widens the view, braking lets it catch up fast,
## bends sweep it to the outside. All springs use an exact formula, so the motion is the same at any frame rate.

const DIST := 4.9            # metres behind at steady speed
const DIST_MIN := 4.1
const DIST_MAX := 8.0
const HEIGHT := 2.45
const FOV := 68.0
const FOV_MIN := 63.0
const FOV_MAX := 94.0
const DIST_PER_ACC := 0.20   # metres per m/s2
const FOV_PER_ACC := 1.05    # degrees per m/s2
const PULL_BACK := 3.2       # spring stiffness (1/s): slow when falling behind
const CATCH_UP := 7.5        # fast when catching up
const SIDE_PER_ACC := 0.15   # sideways sweep in bends, metres per m/s2
const SIDE_MAX := 1.3
const SWEEP := 3.6
const CENTRE := 5.0
const SHAKE_FROM := 19.0     # m/s, above normal pedalling speed: only sprint and boost shake
const SHAKE_SIZE := 0.030    # metres at top speed

var dist := DIST
var dist_v := 0.0
var fov := FOV
var fov_v := 0.0
var side := 0.0              # + = to the right
var side_v := 0.0
var heading := 0.0
var acc := 0.0               # smoothed forward acceleration
var side_acc := 0.0          # smoothed sideways acceleration, + = turning left
var last_speed := 0.0
var last_yaw := 0.0
var time := 0.0
var calm := false            # setting "camera motion" off: no shake, steady view angle
var view := 0.0              # setting "field of view", degrees added
var wall_push := 0.0         # how far the last frame had to be moved off a wall

func reset(yaw: float, speed: float) -> void:
	dist = DIST; dist_v = 0; fov = FOV; fov_v = 0; side = 0; side_v = 0; acc = 0; side_acc = 0; heading = yaw; last_yaw = yaw; last_speed = speed

## Once per physics step: measure the acceleration
func feed(dt: float, speed: float, yaw: float, crashed: bool) -> void:
	var a: float = clampf((speed - last_speed) / dt, -14, 14); var b: float = clampf(speed * wrapf(yaw - last_yaw, -PI, PI) / dt, -10, 10)
	last_speed = speed; last_yaw = yaw
	if crashed: a = 0; b = 0
	var k: float = 1.0 - exp(-dt / 0.10)
	acc += (a - acc) * k; side_acc += (b - side_acc) * k

## Critically damped spring, exact for any dt. Returns (value, velocity)
static func spring(x: float, v: float, to: float, w: float, dt: float) -> Vector2:
	var o: float = x - to; var j: float = v + w * o; var e: float = exp(-w * dt)
	return Vector2(to + (o + j * dt) * e, (v - w * j * dt) * e)

## Once per drawn frame
func step(dt: float, at: Vector3, vel: Vector3, yaw: float, speed: float, track: RefCounted, idx: int) -> Dictionary:
	time += dt
	var want: float = clampf(DIST + acc * DIST_PER_ACC, DIST_MIN, DIST_MAX)
	var r := spring(dist, dist_v, want, PULL_BACK if want > dist else CATCH_UP, dt); dist = clampf(r.x, DIST_MIN, DIST_MAX); dist_v = r.y
	want = clampf(FOV + acc * FOV_PER_ACC + 13.0 * clampf((speed - 15.0) / 13.0, 0, 1), FOV_MIN, FOV_MAX)
	r = spring(fov, fov_v, want, PULL_BACK if want > fov else CATCH_UP, dt); fov = clampf(r.x, FOV_MIN, FOV_MAX); fov_v = r.y
	want = clampf(side_acc * SIDE_PER_ACC, -SIDE_MAX, SIDE_MAX)
	r = spring(side, side_v, want, SWEEP if absf(want) > absf(side) else CENTRE, dt); side = r.x; side_v = r.y
	# follow the direction of travel; when slow, stopped or reversing follow the rickshaw's nose, so the view never swings round
	var go: float = lerp_angle(yaw, atan2(vel.x, vel.z), smoothstep(2.0, 6.0, speed))
	heading = lerp_angle(heading, go, 1.0 - exp(-dt * 6.0))
	var f := Vector3(sin(heading), 0, cos(heading)); var right := Vector3(-f.z, 0, f.x)
	var p: Vector3 = at - f * dist + right * side + Vector3(0, HEIGHT, 0)
	# stay inside the road corridor (walls, railings, arches) and above the ground
	var q: Vector2 = track.locate(p, idx); var bd: Vector2 = track.bounds(q.x, q.y); var over: float = maxf(0.0, q.y - bd.y + 0.35) - maxf(0.0, bd.x + 0.35 - q.y); var sg := signf(over); over = absf(over)
	wall_push = maxf(0, over)
	if over > 0: p -= track.side(q.x) * sg * over; q.y -= sg * over
	p.y = maxf(p.y, track.height(q.x, q.y) + 1.5)
	var look: Vector3 = at + f * 5.0 - right * side * 0.6 + Vector3(0, 1.25, 0)
	var s: float = SHAKE_SIZE * (0.0 if calm else clampf((speed - SHAKE_FROM) / 6.0, 0, 1))
	p += right * s * (sin(time * 47.0) + sin(time * 31.3 + 1.0)) * 0.5 + Vector3(0, s * (sin(time * 53.0 + 2.0) + sin(time * 37.7)) * 0.5, 0)
	return {pos = p, look = look, fov = (FOV if calm else fov) + view}
