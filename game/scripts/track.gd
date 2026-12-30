extends RefCounted
## The race road as numbers: position, direction, height and side limits at any distance.
## Distance s runs in race direction from the start line. Side offset "lat" is + to the right (lake side).

var points: PackedVector3Array
var left: PackedFloat32Array
var right: PackedFloat32Array
var bend: PackedFloat32Array          # + = right-hand bend, 1/radius
var grid: Array[Vector3] = []
var n: int
var length: float
var ds: float
var half_width: float
var credit: String
var second: Array = []                # the road beside: null or [lat of its middle, half width, height, outer limit, open to the race road 0/1]
const STRIP := 6.3                    # outer edge of the planted strip

func _init() -> void:
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://track_path.json"))
	for p: Array in j.points: points.append(Vector3(p[0], p[1], p[2]))
	for v: float in j.left_limit: left.append(v)
	for v: float in j.right_limit: right.append(v)
	for q: Variant in j.second: second.append(q if q is Array else null)
	for p: Array in j.start_grid: grid.append(Vector3(p[0], p[1], p[2]))
	n = points.size(); length = j.length; ds = length / n; half_width = j.half_width; credit = j.credit
	for i in n:
		var a: Vector3 = _flat(points[posmod(i, n)] - points[posmod(i - 2, n)])
		var b: Vector3 = _flat(points[posmod(i + 2, n)] - points[i])
		bend.append(-a.signed_angle_to(b, Vector3.UP) / (2.0 * ds))

func _flat(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z).normalized()

func centre(s: float) -> Vector3:
	var f: float = fposmod(s, length) / ds
	var i: int = int(f) % n
	return points[i].lerp(points[(i + 1) % n], f - floorf(f))

func dir(s: float) -> Vector3: return _flat(centre(s + 2.0) - centre(s - 2.0))

func side(s: float) -> Vector3:
	var t: Vector3 = dir(s)
	return Vector3(-t.z, 0, t.x)

func limit(s: float, sgn: float) -> float:
	var i: int = int(fposmod(s, length) / ds) % n
	var a: PackedFloat32Array = right if sgn > 0 else left
	return minf(a[i], minf(a[(i + 1) % n], a[posmod(i - 1, n)]))

## Lowest and highest side offset for something at (s, lat). Between the crossings the planted strip keeps the two roads apart
func bounds(s: float, lat: float) -> Vector2:
	var f: float = fposmod(s, length) / ds; var i: int = int(f) % n; var a: Variant = second[i]; var b: Variant = second[(i + 1) % n]
	if a == null or b == null: return Vector2(-limit(s, -1), limit(s, 1))
	var far: float = lerpf(a[3], b[3], f - floorf(f))
	if a[4] or b[4]: return Vector2(-limit(s, -1), maxf(far, half_width + 0.1))
	return Vector2(STRIP, far) if lat > 5.8 else Vector2(-limit(s, -1), limit(s, 1))

## True on asphalt, on either road or on a crossing
func on_road(s: float, lat: float) -> bool:
	if absf(lat) < half_width + 0.1: return true
	var i: int = int(fposmod(s, length) / ds) % n; var q: Variant = second[i]
	return lat > 0 and q != null and (q[4] or absf(lat - q[0]) < q[1] + 0.1)

## Side offset of the nearest place where one can ride
func nearest_road(s: float, lat: float) -> float:
	var q: Variant = second[int(fposmod(s, length) / ds) % n]
	if q != null and lat > STRIP and q[3] > q[0] + 0.5: return clampf(lat, q[0] - 1.6, minf(q[0] + 1.6, q[3] - 1.0))
	return clampf(lat, -3.2, 3.2)

func bend_at(s: float) -> float: return bend[int(fposmod(s, length) / ds) % n]

## Height of the surface: road camber, then the kerb and footpath
func height(s: float, lat: float) -> float:
	var a: float = absf(lat)
	if lat > half_width:
		var i: int = int(fposmod(s, length) / ds) % n; var q: Variant = second[i]
		if q != null and (q[4] or lat > STRIP): var z: float = q[2] - points[i].y; var e: float = maxf(q[0] - q[1] + 0.6, half_width + 0.4); return centre(s).y + (z + 0.02) * clampf((lat - half_width) / (e - half_width), 0.0, 1.0)
	var h: float = 0.05 * (1.0 - a / half_width) if a < half_width else 0.15 * minf(1.0, (a - half_width) / 0.25)
	return centre(s).y + h

func place(s: float, lat: float) -> Vector3:
	var p: Vector3 = centre(s) + side(s) * lat
	p.y = height(s, lat)
	return p

## World position -> (s, lat), searching near the last known sample
func locate(p: Vector3, hint: int) -> Vector2:
	var best: float = INF
	var out := Vector2.ZERO
	var span: int = 10 if hint >= 0 else n / 2
	for o in range(-span, span + 1):
		var i: int = posmod(hint + o, n)
		var a: Vector3 = points[i]
		var b: Vector3 = points[(i + 1) % n]
		var d := Vector2(b.x - a.x, b.z - a.z)
		var q := Vector2(p.x - a.x, p.z - a.z)
		var t: float = clampf(q.dot(d) / d.length_squared(), 0, 1)
		var e: float = (q - d * t).length_squared()
		if e < best:
			best = e
			out.x = (i + t) * ds
	out.y = (Vector3(p.x, 0, p.z) - centre(out.x) * Vector3(1, 0, 1)).dot(side(out.x))
	return out
