extends CanvasLayer
## Main menu over the live camera: Race, Championship, Garage, Track, Settings, Quit. Only shows and saves choices, the race itself is in main.gd.
## Works with mouse, keyboard (arrows, Enter, Esc) and gamepad (stick or D-pad, A, B).

signal race
signal cup
signal quit
signal look_changed
signal page_changed(name: String)
signal sound(name: String)

const Look := preload("res://scripts/ui_theme.gd")
const COLOURS := [["Classic red", 0.0], ["Orange", 0.07], ["Lime", 0.22], ["Green", 0.36], ["Teal", 0.47], ["Blue", 0.60], ["Purple", 0.76], ["Pink", 0.89]]
const SHIRTS := [["Blue", 0.0], ["Purple", 0.16], ["Pink", 0.30], ["Red", 0.42], ["Orange", 0.50], ["Green", 0.75]]
const RAIL := [["race", "RACE"], ["online", "RACE WITH FRIENDS"], ["cup", "CHAMPIONSHIP"], ["garage", "GARAGE"], ["track", "TRACK"], ["settings", "SETTINGS"], ["quit", "QUIT"]]
var settings: RefCounted
var net: Node
var track: RefCounted
var credit := ""
var root: Control
var home: Control                      # title, buttons and bottom line
var shade: ColorRect
var rail := {}
var page: Control
var page_name := ""
var tab := "Sound"
var status: Label
var listening := ""                    # action that waits for a new key
var key_frame := -9                    # when the last new key was caught: it must not also do its old job
var over_pause := Callable()           # set while the settings are opened from the pause screen
var wipe: Control
var wipe_at := 0.0
var _tween: Tween
var _quiet := true                     # no sound for focus that the player did not move

func setup(st: RefCounted, tr: RefCounted, cr: String) -> void:
	settings = st; track = tr; credit = cr; layer = 5; process_mode = Node.PROCESS_MODE_ALWAYS
	root = _full(self); shade = ColorRect.new(); shade.set_anchors_preset(Control.PRESET_FULL_RECT); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/menu_shade.gdshader"); m.set_shader_parameter("accent", Look.RED); shade.material = m; root.add_child(shade)
	home = _full(root)
	var a := TextureRect.new(); a.name = "Logo"; a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; a.texture = load("res://textures/logo.png"); a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; a.mouse_filter = Control.MOUSE_FILTER_IGNORE; a.position = Vector2(56, 34); a.size = Vector2(356, 160); home.add_child(a)
	var v := VBoxContainer.new(); v.position = Vector2(84, 212); v.size = Vector2(300, 0); v.add_theme_constant_override("separation", 9); home.add_child(v)
	for e: Array in RAIL:
		var k: String = e[0]; var bt := Look.button(e[1], "main" if k == "race" else "rail"); bt.custom_minimum_size = Vector2(300, 66 if k == "race" else 54); _wire(bt); v.add_child(bt); rail[k] = bt
		bt.pressed.connect(func() -> void: _choose(k))
	var foot := HBoxContainer.new(); foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); foot.offset_left = 84; foot.offset_right = -40; foot.offset_top = -44; foot.offset_bottom = -12; home.add_child(foot)
	foot.add_child(Look.label("Arrows  Select     Enter  OK     Esc  Back", Look.SMALL, Look.DIM, false)); var gap := Control.new(); gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL; gap.mouse_filter = Control.MOUSE_FILTER_IGNORE; foot.add_child(gap)
	status = Look.label("", Look.SMALL + 2, Look.TEXT); foot.add_child(status)
	var top := CanvasLayer.new(); top.layer = 9; top.process_mode = Node.PROCESS_MODE_ALWAYS; add_child(top); wipe = _full(top); wipe.draw.connect(_draw_wipe)
	settings.changed.connect(_on_setting); root.visible = false; net.changed.connect(_net_changed)

func _full(parent: Node) -> Control:
	var c := Control.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(c); return c

func _wire(b: Control) -> void:
	b.mouse_entered.connect(func() -> void: if b.focus_mode != Control.FOCUS_NONE and not (b is BaseButton and b.disabled): b.grab_focus())
	b.focus_entered.connect(func() -> void: if not _quiet: sound.emit("ui_move"))

func _focus(c: Control) -> void: _quiet = true; c.grab_focus(); _quiet = false

# ---------------------------------------------------------------- open and close
func open() -> void:
	over_pause = Callable(); listening = ""; _drop_page(); root.visible = true; home.visible = true; shade.visible = true; _status(); _slide(home, -60.0); _focus(rail["race"])

func close() -> void: listening = ""; _drop_page(); root.visible = false; over_pause = Callable()

func is_open() -> bool: return root.visible

## The settings alone, on top of a paused race
func open_settings(back: Callable) -> void:
	over_pause = back; root.visible = true; home.visible = false; shade.visible = false; tab = "Sound"; show_page("settings")

func leave() -> void:                                         # buttons slide out before the race starts
	get_viewport().gui_release_focus(); _drop_page(); var t := create_tween().set_parallel(); t.tween_property(home, "position:x", -420.0, Look.T_SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN); t.tween_property(shade, "modulate:a", 0.0, Look.T_SLIDE)
	await t.finished; root.visible = false; home.position.x = 0; shade.modulate.a = 1.0

func _slide(c: Control, from: float) -> void:
	if _tween: _tween.kill()
	var x: float = c.get_meta("x", 0.0); c.position.x = x + from; c.modulate.a = 0.0; _tween = create_tween().set_parallel()
	_tween.tween_property(c, "position:x", x, Look.T_SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT); _tween.tween_property(c, "modulate:a", 1.0, Look.T_SLIDE * 0.7)

func _choose(k: String) -> void:
	sound.emit("ui_ok")
	if net.on and k in ["race", "cup"]: show_page("online"); return          # first leave the lobby
	match k:
		"race": race.emit()
		"quit": quit.emit()
		_: show_page(k)

func back() -> void:
	sound.emit("ui_back")
	if over_pause.is_valid(): var f := over_pause; close(); f.call(); return
	if page: var k := page_name; _drop_page(); _focus(rail[k])
	else: _focus(rail["quit"])                                   # Esc on the first page only points at Quit

func _drop_page() -> void:
	if page: root.remove_child(page); page.queue_free(); page = null; page_name = ""; page_changed.emit("")

func _input(e: InputEvent) -> void:
	if not root.visible: return
	if listening != "":
		if e is InputEventKey and e.pressed and not e.echo:
			get_viewport().set_input_as_handled(); key_frame = Engine.get_process_frames(); var code: int = e.physical_keycode if e.physical_keycode else e.keycode; var k := listening; listening = ""
			if code == KEY_ESCAPE: _refresh(k); return
			var ok: bool = settings.bind(k, code); sound.emit("ui_ok" if ok else "ui_back"); _refresh(k)
			if not ok: _message("That key already has a fixed job. Choose another one.")
		elif e is InputEventMouseButton and e.pressed or e is InputEventJoypadButton and e.pressed: get_viewport().set_input_as_handled(); var k := listening; listening = ""; _refresh(k)
		return
	if e.is_action_pressed("ui_cancel"): get_viewport().set_input_as_handled(); back()

# ---------------------------------------------------------------- pages
func show_page(k: String) -> void:
	_drop_page(); page_name = k; var r := Rect2(410, 212, 390, 330) if k == "garage" else Rect2(430, 212, 620, 440) if k == "cup" else Rect2(430, 30, 806, 636) if k == "online" else Rect2(430, 50, 790, 600)
	if over_pause.is_valid(): r.position.x = 245
	page = Control.new(); page.position = r.position; page.size = r.size; page.set_meta("x", r.position.x); root.add_child(page)
	var g := ColorRect.new(); g.size = r.size; g.mouse_filter = Control.MOUSE_FILTER_STOP; var m := ShaderMaterial.new(); m.shader = load("res://shaders/glass.gdshader"); m.set_shader_parameter("size", r.size); m.set_shader_parameter("tint", Look.GLASS); m.set_shader_parameter("edge", Look.ACCENT); g.material = m; page.add_child(g)
	var v := VBoxContainer.new(); v.name = "V"; v.position = Vector2(40, 24); v.size = r.size - Vector2(76, 48); v.add_theme_constant_override("separation", 8 if k == "settings" else 10); page.add_child(v)
	v.add_child(Look.label({"online": "RACE WITH FRIENDS", "cup": "CHAMPIONSHIP", "garage": "GARAGE", "track": "TRACK", "settings": "SETTINGS"}[k], Look.HEAD))
	var first: Control = null
	match k:
		"garage": first = _garage(v)
		"online": first = _online(v)
		"track": first = _track(v)
		"cup": first = _cup(v)
		"settings": first = _settings(v)
	_slide(page, 50.0); _focus(first); page_changed.emit(k)

func _refresh(focus_on := "") -> void:                        # builds the settings again, without the slide
	if page_name != "settings": return
	var keep := over_pause; show_page("settings"); over_pause = keep; _tween.kill(); page.position.x = page.get_meta("x"); page.modulate.a = 1.0
	var c := page.find_child(focus_on, true, false) as Control if focus_on != "" else null
	if c: _focus(c)

func _row(v: Control, t: String, c: Control, nm := "") -> Control:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 16); var l := Look.label(t, Look.BODY, Look.TEXT, false); l.custom_minimum_size.x = 210; h.add_child(l); h.add_child(c); c.name = nm if nm else t.validate_node_name(); _wire(c); v.add_child(h); return c

func _chips(v: Control, t: String, key: String, list: Array, base: float) -> Control:
	var name_l := Look.label("", Look.BODY, Look.ACCENT); var h := HBoxContainer.new(); h.add_child(Look.label(t + "  ", Look.BODY, Look.TEXT, false)); h.add_child(name_l); v.add_child(h)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); v.add_child(row); var chips: Array[Button] = []
	var mark := func() -> void:
		name_l.text = list[settings.values[key]][0].to_upper()
		for i in chips.size():
			var on: bool = i == settings.values[key]; var c := Color.from_hsv(fposmod(base + list[i][1], 1.0), 0.80, 0.82); var s := Look.box(c, Color.WHITE, 0, 0.16, 0); s.set_border_width_all(4 if on else 0); var f := Look.box(c, Look.ACCENT, 0, 0.16, 0); f.set_border_width_all(4); f.expand_margin_top = 5; f.expand_margin_bottom = 5
			for st: String in ["normal", "hover", "pressed"]: chips[i].add_theme_stylebox_override(st, s)
			chips[i].add_theme_stylebox_override("focus", f)
	for i in list.size():
		var b := Button.new(); b.custom_minimum_size = Vector2(36, 42); b.tooltip_text = list[i][0]; _wire(b); row.add_child(b); chips.append(b)
		b.pressed.connect(func() -> void: settings.put(key, i); mark.call(); _status(); sound.emit("ui_ok"); look_changed.emit())
	mark.call(); return chips[settings.values[key]]

func _garage(v: Control) -> Control:
	var c := _chips(v, "Rickshaw", "hue", COLOURS, 0.99); v.add_child(HSeparator.new()); _chips(v, "Driver's clothes", "shirt", SHIRTS, 0.58)
	v.add_child(HSeparator.new()); var l := Look.label("Every rickshaw rides equally fast.\nEnter puts the colour on.", Look.SMALL + 1, Look.DIM, false); v.add_child(l); return c

func _track(v: Control) -> Control:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 30); v.add_child(h); var map := Control.new(); map.custom_minimum_size = Vector2(290, 330); h.add_child(map)
	map.draw.connect(func() -> void:
		var r := Rect2(track.points[0].x, track.points[0].z, 0, 0)
		for p: Vector3 in track.points: r = r.expand(Vector2(p.x, p.z))
		var k: float = minf(270.0 / r.size.x, 310.0 / r.size.y); var line := PackedVector2Array()
		for p: Vector3 in track.points: line.append((Vector2(p.x, p.z) - r.get_center()) * k + Vector2(145, 165))
		line.append(line[0]); map.draw_polyline(line, Color(0, 0, 0, 0.5), 12, true); map.draw_polyline(line, Look.TEXT, 6, true); map.draw_circle(line[0], 9, Look.ACCENT))
	var c := VBoxContainer.new(); c.add_theme_constant_override("separation", 8); h.add_child(c); c.add_child(Look.label("HATIRJHEEL SHORT LOOP", Look.ITEM, Look.ACCENT))
	for t: String in ["Length  %.2f km" % (track.length / 1000.0), "One lap, clockwise", "Two bridges, three flyovers", "Late afternoon, with traffic", "Best time  " + _best()]: c.add_child(Look.label(t, Look.BODY, Look.TEXT, false))
	v.add_child(HSeparator.new()); v.add_child(Look.label("FULL LAKE   7.4 km   Not built yet", Look.BODY, Look.DIM))
	var b := Look.button("Race here"); b.name = "Race_here"; b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; b.custom_minimum_size = Vector2(200, 46); _wire(b); v.add_child(b); b.pressed.connect(func() -> void: _choose("race")); return b

func _cup(v: Control) -> Control:
	var n: int = settings.values.cup_round
	v.add_child(Look.label("Three races. The other riders get faster every round.\nPoints: 10, 7, 5, 3 and 1.", Look.BODY, Look.TEXT, false)); v.add_child(HSeparator.new())
	v.add_child(Look.label("ROUND %d OF 3" % (n + 1), Look.ITEM, Look.ACCENT)); var pts: Array = settings.values.cup_points
	if n > 0:
		for r: Array in table(pts): v.add_child(Look.label("%s    %d" % [r[0], r[1]], Look.BODY, Look.ACCENT if r[0] == "Ifty" else Look.TEXT, false))
	if settings.values.cup_best > 0: v.add_child(Look.label("Your best championship: place %d" % settings.values.cup_best, Look.BODY, Look.DIM, false))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); v.add_child(h); var b := Look.button("Start round %d" % (n + 1)); b.name = "Start_cup"; b.custom_minimum_size = Vector2(220, 46); _wire(b); h.add_child(b); b.pressed.connect(func() -> void: sound.emit("ui_ok"); cup.emit())
	if n > 0: var z := Look.button("Start over"); z.custom_minimum_size = Vector2(170, 46); _wire(z); h.add_child(z); z.pressed.connect(func() -> void: settings.put("cup_round", 0); settings.put("cup_points", [0, 0, 0, 0, 0]); sound.emit("ui_ok"); show_page("cup"))
	return b

static func table(points: Array) -> Array:
	var a := []; var names := ["Ifty", "Signature", "Afzal", "Aryan", "Farhan"]
	for i in 5: a.append([names[i], int(points[i]), i])
	a.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1] if x[1] != y[1] else x[2] < y[2]); return a

# ---------------------------------------------------------------- race with friends
func typing() -> bool: return root.visible and get_viewport().gui_get_focus_owner() is LineEdit

func _field(v: Control, t: String, key: String, hint: String, most: int) -> LineEdit:
	var e := LineEdit.new(); e.text = settings.values[key]; e.placeholder_text = hint; e.max_length = most; e.custom_minimum_size = Vector2(300, 42); e.add_theme_font_override("font", Look.font()); e.add_theme_font_size_override("font_size", Look.BODY); e.add_theme_color_override("font_color", Look.TEXT)
	e.add_theme_stylebox_override("normal", Look.box(Color(Look.INK, 0.8), Color(1, 1, 1, 0.3), 2, 0.0, 10)); var f := Look.box(Color(Look.INK, 0.9), Look.ACCENT, 0, 0.0, 10); f.set_border_width_all(2); e.add_theme_stylebox_override("focus", f); e.focus_entered.connect(e.edit)
	_row(v, t, e, key); e.text_changed.connect(func(x: String) -> void: settings.put(key, x)); return e

func _online(v: Control) -> Control:
	var say := func(t: String, col: Color, size := Look.BODY) -> void: var l := Look.label(t, size, col, false); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = 680; v.add_child(l)
	if not net.on or net.joining:
		say.call("Two to six real players in one race, no computer racers. One of you hosts, the others join.", Look.TEXT)
		_field(v, "Your name", "nick", "Type your name", 12); v.add_child(HSeparator.new())
		var h := Look.button("Host a race"); h.name = "Host"; h.custom_minimum_size = Vector2(230, 48); h.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; h.disabled = net.joining; _wire(h); v.add_child(h); h.pressed.connect(func() -> void: sound.emit("ui_ok"); net.host())
		v.add_child(HSeparator.new()); var a := _field(v, "Address of the host", "join_to", "for example 100.101.102.103", 60)
		var j := Look.button("Stop" if net.joining else "Join"); j.name = "Join"; j.custom_minimum_size = Vector2(230, 48); j.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _wire(j); v.add_child(j)
		var go := func() -> void:
			sound.emit("ui_ok")
			if net.joining: net.leave()
			else: net.join(settings.values.join_to)
		j.pressed.connect(go); a.text_submitted.connect(func(_t: String) -> void: go.call())
		if net.note != "": say.call(net.note, Look.ACCENT)
		say.call("Friends in other places: every PC needs the free app Tailscale, and the host shares his PC with the others. See HOW TO PLAY ONLINE.txt.", Look.DIM, Look.SMALL + 1)
		return j if net.joining else h
	var list := VBoxContainer.new(); list.add_theme_constant_override("separation", 3); v.add_child(list)
	for id: int in net.people:
		var p: Dictionary = net.people[id]; var r := HBoxContainer.new(); list.add_child(r); var ms: int = net.ping(id)
		for e: Array in [[p.name, 210, Look.ACCENT if id == net.my_id() else Look.TEXT], ["rides as " + net.RIDERS[p.rider], 230, Look.TEXT], ["host" if id == 1 else "%d ms" % ms if ms > 0 else "", 120, Look.DIM]]: var l := Look.label(e[0], Look.BODY, e[2], e[1] == 210); l.custom_minimum_size.x = e[1]; r.add_child(l)
	for i in 6 - net.people.size(): list.add_child(Look.label("Free place", Look.BODY, Look.DIM, false))
	v.add_child(HSeparator.new()); v.add_child(Look.label("Choose your rider", Look.BODY, Look.TEXT, false)); var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); v.add_child(row)
	for i in 6:
		var b := Look.button(net.RIDERS[i]); b.name = "Rider%d" % i; b.custom_minimum_size = Vector2(114, 40); b.add_theme_font_size_override("font_size", 18); b.disabled = net.people.keys().any(func(id: int) -> bool: return id != net.my_id() and net.people[id].rider == i); _wire(b); row.add_child(b)
		if net.people.has(net.my_id()) and net.people[net.my_id()].rider == i: b.add_theme_stylebox_override("normal", Look.box(Look.ACCENT, Color.WHITE, 2)); b.add_theme_color_override("font_color", Look.INK); b.add_theme_color_override("font_focus_color", Look.INK)
		b.pressed.connect(func() -> void: sound.emit("ui_ok"); settings.put("rider", i); net.my_look())
	var first: Control = null
	if net.hosting:
		var sw := HBoxContainer.new(); sw.add_theme_constant_override("separation", 14); v.add_child(sw)
		for e: Array in [["traffic", "Traffic"], ["fight", "Fighting"]]:
			var c := Look.button("ON" if net.rules[e[0]] else "OFF"); c.name = "Rule_" + e[0]; c.custom_minimum_size = Vector2(100, 40); _wire(c); var lb := Look.label(e[1], Look.BODY, Look.TEXT, false); lb.custom_minimum_size.x = 96; sw.add_child(lb); sw.add_child(c)
			c.pressed.connect(func() -> void: sound.emit("ui_ok"); settings.put("net_" + e[0], not net.rules[e[0]]); net.set_rule(e[0], settings.values["net_" + e[0]]))
		v.add_child(HSeparator.new()); var ad: Array = net.addresses(); var far: bool = ad.size() > 0 and ad[0][0] == "Tailscale"
		if ad.size():
			var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 16); h.add_child(Look.label("Send your friends this address:", Look.BODY, Look.TEXT, false)); h.add_child(Look.label(ad[0][1], Look.ITEM, Look.ACCENT)); var k := Look.button("Copy"); k.name = "Copy"; k.custom_minimum_size = Vector2(110, 38); _wire(k); h.add_child(k); v.add_child(h); k.pressed.connect(func() -> void: DisplayServer.clipboard_set(ad[0][1]); k.text = "Copied"; sound.emit("ui_ok"))
		say.call("This is your Tailscale address. It works from anywhere." if far else "Tailscale is not running: this address only works for friends on the same Wi-Fi.", Look.DIM if far else Look.ACCENT, Look.SMALL + 1)
	else:
		say.call("Traffic: %s      Fighting: %s" % ["on" if net.rules.traffic else "off", "on" if net.rules.fight else "off"], Look.TEXT)
		say.call("A race is running. You ride in the next one." if net.racing else "Waiting for the host to start.", Look.ACCENT)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 14); v.add_child(hb)
	if net.hosting: first = Look.button("Start race" if net.can_start() else "Waiting for a friend"); first.disabled = not net.can_start(); first.name = "Start"; first.custom_minimum_size = Vector2(230, 48); _wire(first); hb.add_child(first); first.pressed.connect(func() -> void: sound.emit("ui_ok"); net.start())
	var z := Look.button("Close the lobby" if net.hosting else "Leave"); z.name = "Leave"; z.custom_minimum_size = Vector2(200, 48); _wire(z); hb.add_child(z); z.pressed.connect(func() -> void: sound.emit("ui_back"); net.leave())
	return first if first and not first.disabled else z

var _could := false
func _net_changed() -> void:                                 # builds the page again, the focus stays where it was
	if page_name != "online" or not root.visible: return
	var f := get_viewport().gui_get_focus_owner(); var nm := String(f.name) if f and page.is_ancestor_of(f) else ""; var at: int = f.caret_column if f is LineEdit else 0
	show_page("online"); _tween.kill(); page.position.x = page.get_meta("x"); page.modulate.a = 1.0
	var c := page.find_child(nm, true, false) as Control if nm != "" else null
	var full: bool = net.can_start(); if full and not _could and nm == "Leave": c = page.find_child("Start", true, false) as Control      # a friend is here: Enter starts
	_could = full
	if c and not (c is BaseButton and c.disabled): _focus(c)
	if c is LineEdit: c.caret_column = at

func _settings(v: Control) -> Control:
	var tabs := HBoxContainer.new(); tabs.add_theme_constant_override("separation", 10); v.add_child(tabs); var here: Control = null
	for t: String in ["Sound", "Picture", "Controls", "Credits"]:
		var b := Look.button(t); b.name = "Tab_" + t; b.custom_minimum_size = Vector2(150, 42); _wire(b); tabs.add_child(b)
		if t == tab: b.add_theme_stylebox_override("normal", Look.box(Look.ACCENT, Color.WHITE, 2)); b.add_theme_stylebox_override("hover", Look.box(Look.ACCENT, Color.WHITE, 2)); b.add_theme_color_override("font_color", Look.INK); b.add_theme_color_override("font_focus_color", Look.INK); b.add_theme_color_override("font_hover_color", Look.INK); here = b
		b.pressed.connect(func() -> void: tab = t; sound.emit("ui_ok"); _refresh("Tab_" + t))
	v.add_child(HSeparator.new())
	match tab:
		"Sound":
			for e: Array in [["master", "Everything"], ["effects", "Bell and effects"], ["street", "Street and people"], ["music", "Music"]]: _slider(v, e[1], e[0], 0.0, 1.0, 0.05, func(x: float) -> String: return "%d%%" % roundi(x * 100))
			_toggle(v, "Race music", "music_on")
		"Picture":
			_cycle(v, "Quality", "quality", ["Fast", "Balanced", "Best"]); _toggle(v, "Full screen", "fullscreen")
			_slider(v, "Field of view", "view", -8.0, 12.0, 1.0, func(x: float) -> String: return "%+d°" % int(x)); _toggle(v, "Camera motion and shake", "motion"); _toggle(v, "Show frame rate", "fps")
			v.add_child(Look.label("Slow on your PC? Choose Fast. Dizzy? Turn camera motion off.", Look.SMALL + 1, Look.DIM, false))
		"Controls":
			var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 26); g.add_theme_constant_override("v_separation", 2); v.add_child(g)
			for t: String in ["", "KEY", "GAMEPAD"]: g.add_child(Look.label(t, Look.SMALL, Look.DIM))
			for k: String in settings.NAMES:
				var l := Look.label(settings.NAMES[k], Look.BODY - 1, Look.TEXT, false); l.custom_minimum_size.x = 170; g.add_child(l); var b := Look.button("Press a key" if listening == k else settings.key_text(k)); b.name = k; b.custom_minimum_size = Vector2(190, 32); b.add_theme_font_size_override("font_size", 17); _tight(b); _wire(b); g.add_child(b); g.add_child(Look.label(settings.PAD_TEXT[k], Look.BODY - 1, Look.DIM, false))
				b.pressed.connect(func() -> void: listening = k; b.text = "Press a key"; sound.emit("ui_ok"))
			var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 18); v.add_child(h); var z := Look.button("Reset keys"); z.name = "Reset"; _tight(z); _wire(z); h.add_child(z); z.pressed.connect(func() -> void: settings.reset_keys(); sound.emit("ui_ok"); _refresh("Reset"))
			var s := Look.label("The arrow keys always work too. Esc pauses.", Look.SMALL, Look.DIM, false); s.name = "Message"; h.add_child(s)
		"Credits":
			var l := Look.label(credit, Look.BODY - 1, Look.TEXT, false); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(700, 0); v.add_child(l)
	return here

func _tight(b: Button) -> void:
	for st: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]: var s: StyleBoxFlat = b.get_theme_stylebox(st); s.content_margin_top = 3; s.content_margin_bottom = 3

func _message(t: String) -> void:
	var l := page.find_child("Message", true, false) as Label if page else null
	if l: l.text = t; l.add_theme_color_override("font_color", Look.ACCENT)

func _slider(v: Control, t: String, key: String, lo: float, hi: float, step: float, show: Callable) -> void:
	var s := Look.slider(settings.values[key], lo, hi, step); _row(v, t, s, key); var n := Look.label(show.call(s.value), Look.BODY, Look.ACCENT); s.get_parent().add_child(n)
	var glow := StyleBoxFlat.new(); glow.draw_center = false; glow.border_color = Color.WHITE; glow.set_border_width_all(2); glow.set_expand_margin_all(4); s.add_theme_stylebox_override("focus", glow)
	s.value_changed.connect(func(x: float) -> void: n.text = show.call(x); settings.put(key, x); if key != "music": sound.emit("ui_move"))

func _toggle(v: Control, t: String, key: String) -> void:
	var b := Look.button("ON" if settings.values[key] else "OFF"); b.custom_minimum_size = Vector2(120, 40); _row(v, t, b, key); b.pressed.connect(func() -> void: settings.put(key, not settings.values[key]); sound.emit("ui_ok"))

func _cycle(v: Control, t: String, key: String, list: Array) -> void:
	var b := Look.button(list[settings.values[key]].to_upper()); b.custom_minimum_size = Vector2(180, 40); _row(v, t, b, key); b.pressed.connect(func() -> void: settings.put(key, (settings.values[key] + 1) % list.size()); b.text = list[settings.values[key]].to_upper(); sound.emit("ui_ok"))

func _on_setting(key: String) -> void:                       # also when changed with M, F3, - or = while the page is open
	if page_name != "settings": return
	var c := page.find_child(key, true, false)
	if c is HSlider: c.set_value_no_signal(settings.values[key]); (c.get_parent().get_child(2) as Label).text = "%d%%" % roundi(c.value * 100) if key != "view" else "%+d°" % int(c.value)
	elif c is Button and typeof(settings.values.get(key)) == TYPE_BOOL: c.text = "ON" if settings.values[key] else "OFF"

func _best() -> String: var t: float = settings.values.best; return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)] if t > 0 else "none yet"
func _status() -> void: status.text = "%s RICKSHAW    /    SHORT LOOP %.2f KM    /    BEST %s" % [COLOURS[settings.values.hue][0].to_upper(), track.length / 1000.0, _best().to_upper()]

# ---------------------------------------------------------------- slanted stripes that hide the change to the race
func cover(on: bool) -> void:
	var t := create_tween(); t.tween_method(func(x: float) -> void: wipe_at = x; wipe.queue_redraw(), 0.0 if on else 1.0, 1.0 if on else 2.0, 0.22).set_trans(Tween.TRANS_SINE); await t.finished
	if not on: wipe_at = 0.0; wipe.queue_redraw()

func _draw_wipe() -> void:
	if wipe_at <= 0.0: return
	var s := wipe.size; var lean := s.y * Look.SLANT * 2.0; var w := s.x + lean * 2.0 + 160.0
	for i in 3:
		var a := lerpf(-lean - 160.0 - w + i * -60.0, -lean - 60.0, clampf(wipe_at, 0, 1)) + maxf(0, wipe_at - 1.0) * (w + 160.0) + i * 0.0; var x := a + (2 - i) * 40.0
		var c: Color = [Look.ACCENT, Look.RED, Look.INK][i]; wipe.draw_colored_polygon(PackedVector2Array([Vector2(x + lean, 0), Vector2(x + w + lean, 0), Vector2(x + w, s.y), Vector2(x, s.y)]), c)
