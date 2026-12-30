extends Control
## Map of the whole track in the corner, north up: lake, road, the part already done in gold and all racers.

const Look := preload("res://scripts/ui_theme.gd")
const BOX := Vector2(120, 152)
const RIVAL := Color("4cc3ff")
var me: Node3D
var racers: Array = []
var foe: Node3D
var part := 0.0                       # share of the lap that is done
var road: PackedVector2Array
var _start: Array = []
var _lake := PackedVector2Array()
var _k := 1.0
var _o := Vector2.ZERO
var _done: Control
var _dots: Control
var _shown := -1.0
var _wait := 0.0

func setup(track: RefCounted) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE; custom_minimum_size = BOX; var n := 260; var w := PackedVector2Array(); var r := Rect2(track.points[0].x, track.points[0].z, 0, 0)
	for i in n: var c: Vector3 = track.centre(track.length * i / n); w.append(Vector2(c.x, c.z)); r = r.expand(w[i])
	_k = minf((BOX.x - 24) / r.size.x, (BOX.y - 24) / r.size.y); _o = r.get_center()
	for p in w: road.append(_flat(p))
	road.append(road[0]); var c: Vector3 = track.centre(0.0); var sd: Vector3 = track.side(0.0); _start = [_at(c) - Vector2(sd.x, sd.z) * 5, _at(c) + Vector2(sd.x, sd.z) * 5]
	var j: Array = JSON.parse_string(FileAccess.get_file_as_string("res://boat_route.json")); var other := PackedVector2Array()
	for i in range(0, j.size(), 3):
		var d := (Vector2(j[mini(i + 1, j.size() - 1)][0], j[mini(i + 1, j.size() - 1)][1]) - Vector2(j[maxi(i - 1, 0)][0], j[maxi(i - 1, 0)][1])).normalized(); var p := Vector2(j[i][0], j[i][1]); var q := Vector2(d.y, -d.x)
		_lake.append(_flat(p + q * j[i][2])); other.append(_flat(p - q * j[i][3]))
	other.reverse(); _lake.append_array(other); _done = Control.new(); _dots = Control.new()
	for e: Array in [[_done, _draw_done], [_dots, _draw_dots]]: e[0].set_anchors_preset(PRESET_FULL_RECT); e[0].mouse_filter = MOUSE_FILTER_IGNORE; e[0].draw.connect(e[1]); add_child(e[0])

func _flat(p: Vector2) -> Vector2: return (p - _o) * _k + BOX * 0.5
func _at(p: Vector3) -> Vector2: return _flat(Vector2(p.x, p.z))

func refresh(dt: float) -> void:
	_wait -= dt
	if _wait <= 0: _wait = 0.033; _dots.queue_redraw()
	if absf(part - _shown) > 0.003: _shown = part; _done.queue_redraw()

func _draw() -> void:                                          # drawn once
	var b := StyleBoxFlat.new(); b.bg_color = Color(Look.INK, 0.38); b.set_corner_radius_all(10); b.border_color = Color(1, 1, 1, 0.14); b.set_border_width_all(1); b.anti_aliasing = true; draw_style_box(b, Rect2(Vector2.ZERO, BOX))
	if Geometry2D.triangulate_polygon(_lake).size() > 0: draw_colored_polygon(_lake, Color(0.09, 0.40, 0.40, 0.75))
	draw_polyline(road, Color(0, 0, 0, 0.5), 6.0, true); draw_polyline(road, Color(0.80, 0.84, 0.89), 3.0, true); draw_line(_start[0], _start[1], Look.RED, 2.5, true)
	draw_string(Look.font(), Vector2(BOX.x - 21, 16), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 11, Look.DIM); draw_line(Vector2(BOX.x - 13, 19), Vector2(BOX.x - 13, 25), Look.DIM, 1.5, true)

func _draw_done() -> void:
	var n := int(part * (road.size() - 1))
	if n > 1: _done.draw_polyline(road.slice(0, n + 1), Look.ACCENT, 3.0, true)

func _draw_dots() -> void:
	if me == null: return
	for r: Node3D in racers:
		if r != me: _arrow(_at(r.position), r.yaw, 4.2, Look.RED if r == foe else RIVAL)
	_dots.draw_circle(_at(me.position), 8.0, Color(Look.ACCENT, 0.25), true, -1.0, true); _arrow(_at(me.position), me.yaw, 6.5, Color.WHITE)

func _arrow(p: Vector2, yaw: float, k: float, col: Color) -> void:
	var a := Vector2(sin(yaw), cos(yaw)).angle(); var q := PackedVector2Array()
	for e: Vector2 in [Vector2(1.15, 0), Vector2(-0.85, 0.8), Vector2(-0.45, 0), Vector2(-0.85, -0.8)]: q.append(p + (e * k).rotated(a))
	_dots.draw_colored_polygon(q, col); q.append(q[0]); _dots.draw_polyline(q, Color(0.03, 0.04, 0.06), 1.4, true)
