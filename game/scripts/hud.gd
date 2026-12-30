extends CanvasLayer
## Drawn during a race: race information, pause and finish list. The main menu is menu.gd.

signal start_race
signal quit_game
signal go_menu
signal open_settings
signal sound(name: String)

const Look := preload("res://scripts/ui_theme.gd")

const Minimap := preload("res://scripts/minimap.gd")
const GREEN := Color("36d17c")
const HURT := Color("ff4d4a")
const TOP_SPEED := 110.0          # end of the dial, km/h
var big: Label                    # 3 2 1 GO!
var back: Control                 # parts that never change, drawn once
var list: Control                 # standings and lap, ten times a second
var face: Control                 # numbers and bars, 40 times a second
var _pen: Control                 # the layer that _plate and _text draw on
var _wait_list := 0.0
var _wait_face := 0.0
var map: Control
var panel: PanelContainer
var box: VBoxContainer
var race_ui: Control
var root: Control
var note := ""
var note_left := 0.0
var note_age := 0.0
var racers: Array = []
var rank: Array = []              # racers, first to last
var foe: Node3D
var me: Node3D
var place := 1
var pulse := 0.0
var time := 0.0
var lap := 1.0
var shown := {"speed": 0.0, "stamina": 1.0, "balance": 1.0, "drift": 0.0}      # bars and needle glide to their value
var fps: Label

func _pin(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax; c.anchor_right = ax; c.anchor_top = ay; c.anchor_bottom = ay; c.offset_left = x; c.offset_top = y; c.offset_right = x + w; c.offset_bottom = y + h

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root)
	race_ui = Control.new(); race_ui.set_anchors_preset(Control.PRESET_FULL_RECT); race_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(race_ui)
	back = Control.new(); list = Control.new(); face = Control.new()
	for e: Array in [[back, _draw_back], [list, _draw_list], [face, _draw_face]]: e[0].set_anchors_preset(Control.PRESET_FULL_RECT); e[0].mouse_filter = Control.MOUSE_FILTER_IGNORE; e[0].draw.connect(e[1]); race_ui.add_child(e[0])
	map = Minimap.new(); race_ui.add_child(map); _pin(map, 0, 1, 28, -196, 120, 152)
	big = Look.label("", 170, Look.TEXT); big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55)); big.add_theme_constant_override("shadow_offset_y", 5); big.add_theme_constant_override("shadow_outline_size", 14); race_ui.add_child(big); big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _pin(big, 0.5, 0.5, -400, -190, 800, 220)
	fps = Look.label("", 16, Look.DIM); race_ui.add_child(fps); _pin(fps, 0.5, 1, -40, -34, 100, 26); fps.visible = false
	panel = PanelContainer.new(); var ps := Look.box(Color(Look.INK, 0.90), Look.ACCENT, 6, 0.0, 26); ps.border_width_top = 3; ps.content_margin_top = 20; ps.content_margin_bottom = 22; panel.add_theme_stylebox_override("panel", ps); panel.set_anchors_preset(Control.PRESET_CENTER); panel.grow_horizontal = Control.GROW_DIRECTION_BOTH; panel.grow_vertical = Control.GROW_DIRECTION_BOTH; root.add_child(panel)
	box = VBoxContainer.new(); box.add_theme_constant_override("separation", 10); box.custom_minimum_size = Vector2(560, 0); panel.add_child(box)

func _clear() -> void:
	for c in box.get_children(): box.remove_child(c); c.queue_free()

func _line(t: String, size: int, col := Look.TEXT, bold := true) -> void:
	var l := Look.label(t, size, col, bold); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; box.add_child(l)

func _button(t: String, fn: Callable, first := false) -> void:
	var b := Look.button(t); b.custom_minimum_size.y = 50; b.add_theme_font_size_override("font_size", 24); b.pressed.connect(func() -> void: sound.emit("ui_ok"); fn.call()); b.mouse_entered.connect(b.grab_focus); box.add_child(b)
	if first: b.grab_focus.call_deferred()
	b.focus_entered.connect(func() -> void: sound.emit("ui_move"))

func hide_all() -> void: online = false; panel.visible = false; race_ui.visible = false; _back = Callable(); _clear()

func show_race() -> void: online = false; panel.visible = false; race_ui.visible = true; big.text = ""; note = ""; pulse = 0.0; foe = null

var online := false                # the race goes on behind the pause list
func show_menu_online(on: bool, back: Callable, leave: Callable) -> void:
	panel.visible = on; online = on; _back = back if on else Callable()
	if on: _clear(); _line("THE RACE GOES ON", 44, Look.ACCENT); _button("Continue", back, true); _button("Settings", func() -> void: panel.visible = false; open_settings.emit()); _button("Leave the race", leave)

var _back := Callable()
func show_pause(on: bool, back: Callable) -> void:
	panel.visible = on; _back = back if on else Callable()
	if on: _clear(); _line("PAUSED", 52, Look.ACCENT); _button("Continue", back, true); _button("Start again", func() -> void: start_race.emit()); _button("Settings", func() -> void: panel.visible = false; open_settings.emit()); _button("Main menu", func() -> void: go_menu.emit()); _button("Quit", func() -> void: quit_game.emit())

## Esc, P or Start also ends the pause (the race itself stands still and cannot hear the key)
func _unhandled_input(e: InputEvent) -> void:
	if (get_tree().paused or online) and panel.visible and _back.is_valid() and (e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel")): get_viewport().set_input_as_handled(); _back.call()

func show_finish(title: String, rows: Array, buttons: Array) -> void:
	online = false; _clear(); panel.visible = true; big.text = ""; _line(title, 46, Look.ACCENT)
	for r: String in rows: _line(r, 24, Look.TEXT, false)
	for i in buttons.size(): _button(buttons[i][0], buttons[i][1], i == 0)

static func ordinal(k: int) -> String: return str(k) + ["th", "st", "nd", "rd"][k if k < 4 else 0]
static func clock(t: float) -> String: return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]

func say(t: String, sec := 1.6) -> void: note = t; note_left = sec; note_age = 0.0

func update_race(p: Node3D, pos: int, t: float, length: float, dt: float) -> void:
	if pos != place and me: pulse = 1.0
	me = p; place = pos; time = t; lap = length; pulse = maxf(0.0, pulse - dt * 2.0); foe = null; var near := 14.0
	for r: Node3D in racers:
		if r != p and r.position.distance_to(p.position) < near: near = r.position.distance_to(p.position); foe = r
	for e: Array in [["speed", absf(p.speed) * 3.6, 12.0], ["stamina", p.stamina, 9.0], ["balance", p.balance, 9.0], ["drift", p.drift / 2.4, 14.0]]: shown[e[0]] = lerpf(shown[e[0]], e[1], 1.0 - exp(-dt * e[2]))
	note_left -= dt; note_age += dt
	if note_left <= 0: note = ""
	if fps.visible: fps.text = "%d fps" % Engine.get_frames_per_second()
	map.me = p; map.racers = racers; map.foe = foe; map.part = clampf(p.progress / length, 0, 1); map.refresh(dt); _wait_list -= dt; _wait_face -= dt
	if _wait_list <= 0 or pulse > 0: _wait_list = 0.1; list.queue_redraw()
	if _wait_face <= 0: _wait_face = 0.025; face.queue_redraw()

func set_map(track: RefCounted) -> void: map.setup(track)

func _plate(x: float, y: float, w: float, h: float, col: Color) -> void:
	var k := h * Look.SLANT; _pen.draw_colored_polygon(PackedVector2Array([Vector2(x + k, y), Vector2(x + w + k, y), Vector2(x + w, y + h), Vector2(x, y + h)]), col)

func _text(t: String, x: float, y: float, size: int, col := Look.TEXT, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT, bold := true) -> void:
	if size > 17: _pen.draw_string(Look.font(bold), Vector2(x + 1, y + 2), t, al, w, size, Color(0, 0, 0, 0.55 * col.a))
	_pen.draw_string(Look.font(bold), Vector2(x, y), t, al, w, size, col)

## Slim bar: a thin line with a bright end
func _meter(t: String, x: float, y: float, v: float, col: Color) -> void:
	var w := 132.0; var k := clampf(v, 0, 1); _pen.draw_line(Vector2(x, y), Vector2(x + w * k, y), col, 3.0, true); _pen.draw_circle(Vector2(x + w * k, y), 3.2, Color.WHITE, true, -1.0, true)
	if v < 0.3: _text(t, x, y - 7, 12, col)

const R := 58.0                   # speed dial
func _dial(c: Control) -> Vector2: return Vector2(c.size.x - 92, c.size.y - 84)

func _draw_back() -> void:
	_pen = back; var W := back.size.x; var H := back.size.y; var m := _dial(back); var a0 := deg_to_rad(140); var sweep := deg_to_rad(260)
	back.draw_circle(m, R + 6, Color(Look.INK, 0.45), true, -1.0, true); back.draw_arc(m, R, a0, a0 + sweep, 64, Color(1, 1, 1, 0.20), 2.0, true); back.draw_arc(m, R, a0 + sweep * 81.0 / TOP_SPEED, a0 + sweep, 24, Color(Look.RED, 0.8), 2.0, true)
	for i in 6: var d := Vector2.from_angle(a0 + sweep * i * 20.0 / TOP_SPEED); back.draw_line(m + d * (R - 7), m + d * (R - 1), Color(1, 1, 1, 0.65), 1.5, true)
	_text("km/h", m.x - 40, m.y + 27, 12, Look.DIM, 80, HORIZONTAL_ALIGNMENT_CENTER); _text("TIME", W - 232, 36, 13, Look.DIM, 200, HORIZONTAL_ALIGNMENT_RIGHT)
	for e: Array in [["STAMINA", H - 78], ["BALANCE", H - 46]]: _text(e[0], W - 310, e[1] - 7, 12, Look.DIM); back.draw_line(Vector2(W - 310, e[1]), Vector2(W - 178, e[1]), Color(1, 1, 1, 0.20), 3.0, true)

func _draw_list() -> void:
	if me == null: return
	_pen = list; var W := list.size.x; var H := list.size.y
	# place and standings, top left
	var ps := 92 + int(26 * pulse); var num := str(place); var nw := Look.font().get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, ps).x
	_text(num, 34, 104, ps, Look.TEXT.lerp(Look.ACCENT, pulse)); _text(ordinal(place).right(2).to_upper(), 42 + nw, 58, 26, Look.ACCENT); _text("/ %d" % racers.size(), 42 + nw, 102, 30, Look.DIM)
	for i in rank.size():
		var r: Node3D = rank[i]; var y := 124.0 + i * 27; var mine: bool = r == me; _plate(28, y, 204, 24, Color(Look.ACCENT, 0.95) if mine else Color(Look.INK, 0.60)); var c := Look.INK if mine else Look.TEXT
		var gap: float = r.progress - me.progress; var g := "" if mine else "FINISH" if r.finished else "DOWN" if r.crash > 0 else "%+d m" % roundi(gap)
		var f := Look.font(); list.draw_string(f, Vector2(42, y + 18), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, c if mine else Look.DIM); list.draw_string(f, Vector2(64, y + 18), r.nick.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 88, 17, c); list.draw_string(f, Vector2(136, y + 18), g, HORIZONTAL_ALIGNMENT_RIGHT, 86, 16, HURT if r.crash > 0 and not mine else Look.DIM)
	# time and lap, top right
	var part := clampf(me.progress / lap, 0, 1)
	_plate(W - 192, 88, 158, 6, Color(0, 0, 0, 0.45)); _plate(W - 192, 88, 158 * part, 6, Look.ACCENT); _text("LAP  %d%%" % int(part * 100), W - 232, 116, 17, Look.TEXT, 200, HORIZONTAL_ALIGNMENT_RIGHT)
	var y2 := 146.0
	for e: Array in [["BAMBOO STICK", me.stick], ["KNOCKED DOWN", me.downs]]:
		if e[1] > 0: _plate(W - 180, y2 - 18, 146, 24, Color(Look.INK, 0.60)); _text("%s  %d" % e, W - 176, y2, 15, Look.ACCENT, 136, HORIZONTAL_ALIGNMENT_CENTER); y2 += 29
	_text("%.1f KM TO GO" % (maxf(0.0, lap - me.progress) / 1000.0), 28, H - 22, 14, Look.TEXT, 120, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_face() -> void:
	if me == null: return
	_pen = face; var W := face.size.x; var H := face.size.y; _text(clock(time), W - 232, 76, 38, Look.TEXT, 200, HORIZONTAL_ALIGNMENT_RIGHT)
	# the racer beside you, top middle
	if foe:
		var x := W / 2 - 120; _plate(x, 24, 240, 44, Color(Look.INK, 0.66)); _plate(x, 24, 5, 44, HURT); _text(foe.nick.to_upper(), x + 20, 47, 20); _text("DOWN" if foe.crash > 0 else "BALANCE", x + 20, 46, 14, HURT if foe.crash > 0 else Look.DIM, 208, HORIZONTAL_ALIGNMENT_RIGHT)
		_plate(x + 16, 55, 208, 6, Color(1, 1, 1, 0.18)); _plate(x + 16, 55, 208 * (foe.balance if foe.crash <= 0 else 0.0), 6, HURT)
	# message
	if note != "":
		var a := minf(clampf(note_age / 0.12, 0, 1), clampf(note_left / 0.25, 0, 1)); var w := Look.font().get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x; var x := W / 2 - w / 2 - 26 + (1.0 - a) * -30.0
		_plate(x, 150, w + 52, 44, Color(Look.INK, 0.72 * a)); _plate(x, 150, 5, 44, Color(Look.ACCENT, a)); _text(note, x + 28, 181, 28, Color(Look.TEXT, a))
	# speed dial, bottom right
	var m := _dial(face); var a0 := deg_to_rad(140); var sweep := deg_to_rad(260); var v: float = shown.speed; var k := clampf(v / TOP_SPEED, 0, 1); var hot: bool = me.boost > 0; var col := Look.ACCENT if hot or me.sprinting else Look.TEXT
	if k > 0.004: face.draw_arc(m, R, a0, a0 + sweep * k, 64, col, 3.5, true)
	var nd := Vector2.from_angle(a0 + sweep * k); face.draw_line(m + nd * (R - 22), m + nd * (R + 3), HURT, 2.5, true)
	_text(str(roundi(v)), m.x - 50, m.y + 12, 34, col, 100, HORIZONTAL_ALIGNMENT_CENTER)
	var word := "BOOST" if hot else "SLIPSTREAM" if me.tow > 0 else "SPRINT" if me.sprinting else "DRIFT" if shown.drift > 0.02 else ""
	if word != "": _text(word, m.x - 60, m.y + 47, 13, Look.ACCENT, 120, HORIZONTAL_ALIGNMENT_CENTER)
	if shown.drift > 0.01: face.draw_arc(m, R - 5, PI / 2 + 0.72, PI / 2 + 0.72 - 1.44 * clampf(shown.drift, 0, 1), 24, Color("ff9d2e"), 3.0, true)
	_meter("STAMINA", W - 310, H - 78, shown.stamina, GREEN if shown.stamina > 0.25 else Look.ACCENT); _meter("BALANCE", W - 310, H - 46, shown.balance, HURT)
