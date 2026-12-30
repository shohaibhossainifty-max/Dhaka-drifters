extends RefCounted
## All choices of the player: loads, saves and applies them. Knows nothing about the race.

signal changed(key: String)
const DEFAULTS := {"master": 0.8, "effects": 1.0, "street": 1.0, "music": 1.0, "music_on": true, "quality": 2, "fullscreen": false, "view": 0.0, "motion": true, "fps": false, "hue": 0, "shirt": 0, "best": 0.0, "cup_round": 0, "cup_points": [0, 0, 0, 0, 0], "cup_best": 0, "nick": "", "rider": 0, "join_to": "", "net_traffic": true, "net_fight": true}
const KEYS := {"pedal": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "sprint": [KEY_SHIFT], "drift": [KEY_SPACE], "hit": [KEY_F], "bell": [KEY_B], "horn": [KEY_H], "camera": [KEY_C], "rear": [KEY_R], "pause": [KEY_ESCAPE, KEY_P], "fps": [KEY_F3], "music": [KEY_M], "quieter": [KEY_MINUS, KEY_KP_SUBTRACT], "louder": [KEY_EQUAL, KEY_KP_ADD]}
const NAMES := {"pedal": "Pedal", "brake": "Brake", "left": "Steer left", "right": "Steer right", "sprint": "Sprint", "drift": "Drift", "hit": "Hit", "bell": "Bell", "horn": "Horn", "camera": "Driver view", "rear": "Look back"}      # the ones that can be changed
const PAD := {"sprint": JOY_BUTTON_A, "drift": JOY_BUTTON_RIGHT_SHOULDER, "hit": JOY_BUTTON_LEFT_SHOULDER, "bell": JOY_BUTTON_X, "horn": JOY_BUTTON_B, "camera": JOY_BUTTON_Y, "rear": JOY_BUTTON_RIGHT_STICK, "pause": JOY_BUTTON_START, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT}
const AXIS := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "pedal": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
const PAD_TEXT := {"pedal": "RT", "brake": "LT", "left": "Left stick", "right": "Left stick", "sprint": "A", "drift": "RB", "hit": "LB", "bell": "X", "horn": "B", "camera": "Y", "rear": "Press right stick"}
var path := "user://settings.cfg"
var values := DEFAULTS.duplicate(true)
var keys := {}                    # action -> first key
var _host: Node

func setup(host: Node, read: bool) -> void:
	_host = host; keys = _first_keys(); var c := ConfigFile.new()
	var old := OS.get_user_data_dir().get_base_dir().path_join("Hatirjheel Rickshaw Race/settings.cfg")          # choices from before the new name
	if read and not FileAccess.file_exists(path) and FileAccess.file_exists(old): DirAccess.copy_absolute(old, ProjectSettings.globalize_path(path))
	if read and c.load(path) == OK:
		values.master = c.get_value("sound", "volume", values.master); values.music_on = c.get_value("sound", "race_music", values.music_on)          # from older versions
		for k: String in DEFAULTS:
			var v: Variant = c.get_value("choices", k, values[k])
			if typeof(v) == typeof(DEFAULTS[k]): values[k] = v
		values.hue = clampi(values.hue, 0, 7); values.shirt = clampi(values.shirt, 0, 5); values.quality = clampi(values.quality, 0, 2); values.rider = clampi(values.rider, 0, 5); values.cup_round = clampi(values.cup_round, 0, 2)
		if values.cup_points.size() != 5: values.cup_points = [0, 0, 0, 0, 0]
		for k: String in NAMES: keys[k] = int(c.get_value("keys", k, keys[k]))
	apply_keys()

func _first_keys() -> Dictionary:
	var d := {}
	for k: String in KEYS: d[k] = KEYS[k][0]
	return d

func save() -> void:
	if path == "": return
	var c := ConfigFile.new()
	for k: String in values: c.set_value("choices", k, values[k])
	for k: String in NAMES: c.set_value("keys", k, keys[k])
	c.set_value("sound", "volume", values.master); c.set_value("sound", "race_music", values.music_on); c.save(path)

func put(k: String, v: Variant) -> void:
	if values[k] == v: return
	values[k] = v; apply(k); save(); changed.emit(k)

func apply_all() -> void: for k: String in DEFAULTS: apply(k)

func apply(k: String) -> void:
	match k:
		"master": AudioServer.set_bus_volume_db(0, linear_to_db(maxf(values.master, 0.0001))); AudioServer.set_bus_mute(0, values.master < 0.01)
		"effects", "street", "music":
			var i := AudioServer.get_bus_index({"effects": "Effects", "street": "Ambience", "music": "Music"}[k])
			if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(maxf(values[k], 0.0001)))
			if k == "effects" and AudioServer.get_bus_index("Buttons") >= 0: AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Buttons"), linear_to_db(maxf(values[k], 0.0001)))
		"quality": _quality(values.quality)
		"fullscreen":
			if DisplayServer.get_name() != "headless" and values.fullscreen != (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

func _quality(q: int) -> void:                                 # 0 fast, 1 balanced, 2 best
	var vp := _host.get_viewport(); vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X][q]; vp.scaling_3d_scale = [0.72, 1.0, 1.0][q]
	for w: WorldEnvironment in _host.find_children("*", "WorldEnvironment", true, false): w.environment.ssr_enabled = q == 2; w.environment.ssao_enabled = q > 0; w.environment.ssil_enabled = q > 0
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][q], true); RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	for g: ColorRect in _host.find_children("Grade", "ColorRect", true, false): g.visible = q > 0
	for s: DirectionalLight3D in _host.find_children("*", "DirectionalLight3D", true, false): s.directional_shadow_max_distance = [60.0, 90.0, 120.0][q]

func apply_keys() -> void:
	for e: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:       # menus with the gamepad
		var p := InputEventJoypadButton.new(); p.button_index = e[1]; p.device = -1
		if not InputMap.action_has_event(e[0], p): InputMap.action_add_event(e[0], p)
	for k: String in KEYS:
		if InputMap.has_action(k): InputMap.action_erase_events(k)
		else: InputMap.add_action(k, 0.18)
		for c: int in [keys[k]] + KEYS[k].slice(1): var e := InputEventKey.new(); e.physical_keycode = c as Key; InputMap.action_add_event(k, e)
		if PAD.has(k): var j := InputEventJoypadButton.new(); j.button_index = PAD[k]; j.device = -1; InputMap.action_add_event(k, j)
		if AXIS.has(k): var m := InputEventJoypadMotion.new(); m.axis = AXIS[k][0]; m.axis_value = AXIS[k][1]; m.device = -1; InputMap.action_add_event(k, m)

## Gives an action a new key. Two actions swap when the key was taken. Returns false for keys with a fixed job.
func bind(action: String, code: int) -> bool:
	for k: String in KEYS:
		var fixed: Array = KEYS[k].slice(1) if NAMES.has(k) else [keys[k]] + KEYS[k].slice(1)
		if code in fixed: return false
	for k: String in NAMES: if k != action and keys[k] == code: keys[k] = keys[action]
	keys[action] = code; apply_keys(); save(); changed.emit("keys"); return true

func reset_keys() -> void: keys = _first_keys(); apply_keys(); save(); changed.emit("keys")

func key_text(action: String) -> String: return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(keys[action] as Key) if DisplayServer.get_name() != "headless" else keys[action] as Key).to_upper()
