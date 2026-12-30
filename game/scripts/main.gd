extends Node3D
## Race flow: menu, countdown, race, finish. Also camera, controls, sounds, pickups and obstacles.
## Test runs: godot --headless --fixed-fps 60 --path . -- --test      Pictures: godot --path . -- --shots

const Track := preload("res://scripts/track.gd")
const Racer := preload("res://scripts/racer.gd")
const Pilot := preload("res://scripts/pilot.gd")
const Fight := preload("res://scripts/fight.gd")
const TIPS := ["Pedal exactly when GO! comes", "F hits the racer beside you", "Ring the bell: cars move over", "Hold R to look back", "Ride close behind somebody for a slipstream", "Pass a car very close for extra stamina", "A bamboo stick reaches further and hits harder"]
const GOOD_START := 0.45           # seconds before GO in which pressing the pedal counts as perfect
const World := preload("res://scripts/world.gd")
const Nature := preload("res://scripts/nature.gd")
const Life := preload("res://scripts/life.gd")
const Potholes := preload("res://scripts/potholes.gd")
const OnFoot := preload("res://scripts/on_foot.gd")
var hole_rng := RandomNumberGenerator.new()
const Walkers := preload("res://scripts/walkers.gd")
var walkers: RefCounted
const RoadCars := preload("res://scripts/road_cars.gd")
const Hud := preload("res://scripts/hud.gd")
const Menu := preload("res://scripts/menu.gd")
const Look := preload("res://scripts/ui_theme.gd")
const POINTS := [10, 7, 5, 3, 1]
const CUP_FASTER := 0.012          # how much faster the others get each round
enum {MENU, COUNT, RACE, DONE}

const CREW := [["Ifty", 0.0, 0.0, 1.0], ["Signature", 0.30, 0.0, 0.985], ["Afzal", 0.55, 0.0, 0.965], ["Aryan", 0.78, 0.0, 0.945], ["Farhan", 0.14, 0.0, 0.925], ["Rakib", 0.07, 0.0, 0.95]]      # the sixth rides only online
var track: RefCounted
var hud: CanvasLayer
var cam := Camera3D.new()
var racers: Array = []
var player: Node3D
var boats: Array = []
var things: Array = []            # pickups and obstacles
var state := MENU
var clock := 0.0
var count := 0.0
var driver_view := false
var order: Array = []
var sounds := {}
var loops := {}
var chase := preload("res://scripts/chase_cam.gd").new()
var emitters: Array = []
var voices: Array = []
const VOICE_RANGE := 48.0
var settings := preload("res://scripts/settings.gd").new()
var showcase := preload("res://scripts/showcase.gd").new()
var menu: CanvasLayer
var in_cup := false
var race_id := 0                  # an old finish must not open its list in a new race
var tip := 0
var pressed_at := -1.0            # countdown time when the pedal went down, below 0 = not held
var busy := false                 # on the way from the menu into the race
var clock_menu := 0.0
var fly := 1.0                    # camera on its way from the menu picture to the race, 1 = arrived
var fly_from := [0.0, 5.0, 1.0, 50.0]   # angle, distance, height, view angle
var songs: Array = []
var song := -1
var menu_song: AudioStreamOggVorbis
var nature: RefCounted
var life: RefCounted
var cars: RefCounted
var passed := {}                   # test only: cars overtaken by the player
var grade: ColorRect               # colours, see grade.gdshader
var rush: ColorRect                # smear and streaks at high speed
var rush_now := 0.0
var cam_far := -99.0
var cam_low := 99.0
var shake := 0.0
var auto := false                 # test mode: the computer drives the player too
var test := false
var bad: Array[String] = []
var net: Node                      # online races, see net.gd
var goal := 0.0                   # metres to ride
var hole_seed := 0                # online: the same potholes for everybody
var prev_pos := 5

func _ready() -> void:
	if test_run(): settings.path = ""
	settings.setup(self, not test_run()); settings.changed.connect(_setting)
	track = Track.new()
	World.build(self); boats = World.boats(self); nature = Nature.new(); nature.build(self, track); life = Life.new(); life.build(self, nature); cars = RoadCars.new(); cars.build(self, track); cars.others = life.all; walkers = Walkers.new(); walkers.build(self, track, nature.kinds); cars.people = walkers.crossing
	add_child(cam); cam.far = 2600; cam.near = 0.12; cam.fov = 62; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; cam.make_current()
	var fx := CanvasLayer.new(); fx.layer = 0; add_child(fx); grade = ColorRect.new(); grade.name = "Grade"; grade.set_anchors_preset(Control.PRESET_FULL_RECT); grade.mouse_filter = Control.MOUSE_FILTER_IGNORE; var gm := ShaderMaterial.new(); gm.shader = load("res://shaders/grade.gdshader"); grade.material = gm; fx.add_child(grade); rush = ColorRect.new(); rush.set_anchors_preset(Control.PRESET_FULL_RECT); rush.mouse_filter = Control.MOUSE_FILTER_IGNORE; var rm := ShaderMaterial.new(); rm.shader = load("res://shaders/speed.gdshader"); rush.material = rm; rush.visible = false; fx.add_child(rush)
	hud = Hud.new(); add_child(hud); hud.set_map(track)
	hud.start_race.connect(new_race); hud.quit_game.connect(func() -> void: get_tree().quit()); hud.go_menu.connect(go_menu); hud.open_settings.connect(func() -> void: menu.open_settings(_after_settings))
	goal = track.length; net = preload("res://scripts/net.gd").new(); net.name = "Net"; net.main = self; add_child(net); net.rules = {traffic = settings.values.net_traffic, fight = settings.values.net_fight}
	menu = Menu.new(); menu.net = net; add_child(menu); menu.setup(settings, track, track.credit + "\n\nMusic: \"EDM dj song\" by Foisal72 (Pixabay), \"Black Diamond\" by Joth (opengameart.org), CC0\n\nStreet sounds, bell and voices: free recordings, see CREDITS")
	menu.race.connect(_launch.bind(false)); menu.cup.connect(_launch.bind(true)); menu.quit.connect(func() -> void: get_tree().quit()); menu.look_changed.connect(func() -> void: _paint_player(); net.my_look())
	menu.page_changed.connect(func(p: String) -> void: showcase.want_shift = -2.15 if p == "garage" else -1.0; showcase.want_near = 6.3 if p == "garage" else 5.6)
	for u: CanvasLayer in [menu, hud]: u.sound.connect(func(k: String) -> void: play(k, null, -13, 1.0, "Buttons"))
	_audio(); _things(); settings.apply_all(); _setting("motion"); _setting("view"); _setting("fps"); go_menu()
	var a := OS.get_cmdline_user_args()
	if "--test" in a: test = true; auto = true; _test()
	if "--test-cam" in a: test = true; _test_cam()
	if "--test-cars" in a: test = true; _test_cars()
	if "--bench" in a: auto = true; _bench()
	if "--test-fight" in a: test = true; _test_fight()
	if "--shots-fight" in a: _shots_fight()
	if "--shots-new" in a: _shots_new()
	if "--grain" in a: _grain()
	if "--shots-road" in a: _shots_road()
	if "--perf" in a: _perf()
	if "--test-net" in a: _test_net(a)
	if "--shots-net" in a: _shots_net()
	if "--test-foot" in a: test = true; _test_foot()
	if "--shots-holes" in a: _shots_holes()
	if "--shots-crash" in a: _shots_crash()
	if "--test-crash" in a: test = true; _test_crash()
	if "--shots-people" in a: _shots_people()
	if "--test-menu" in a: _test_menu()
	if "--shots-menu" in a: _shots_menu()
	if "--shots-cars" in a: auto = true; _shots_cars()
	if "--sound" in a: auto = true; _record()
	if "--shots" in a: auto = true; _shots()

func _audio() -> void:
	for e: Array in [["Race", 0.0], ["Effects", 0.0], ["Ambience", 0.0], ["Music", 0.0]]:
		var i := AudioServer.bus_count; AudioServer.add_bus(i); AudioServer.set_bus_name(i, e[0]); AudioServer.set_bus_send(i, "Master"); AudioServer.set_bus_volume_db(i, e[1])
	for k: String in ["Effects", "Ambience"]: AudioServer.set_bus_send(AudioServer.get_bus_index(k), "Race")          # everything of the race in one channel, silent in the menu and in the pause
	AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, "Buttons")
	var lim := AudioEffectHardLimiter.new(); lim.ceiling_db = -3.0; AudioServer.add_bus_effect(0, lim)
	for k: String in ["bell", "bell2", "horn", "crash", "bump", "boost", "pickup", "beep", "go", "swish", "punch", "stick", "ui_move", "ui_ok", "ui_back", "shout0", "shout1", "shout2", "shout3", "shout4", "shout5", "shout6", "shout7", "shout_fall0", "shout_fall1", "shout_fall2", "shout_fall3"]: sounds[k] = load("res://audio/%s.wav" % k)
	for e: Array in [["ride", -60.0, "Effects"], ["drift", -60.0, "Effects"], ["wind", -60.0, "Effects"]]:
		var w: AudioStreamWAV = load("res://audio/%s.wav" % e[0]).duplicate(); w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = int(w.get_length() * w.mix_rate)
		var p := AudioStreamPlayer.new(); p.stream = w; p.volume_db = e[1]; p.bus = e[2]; add_child(p); loops[e[0]] = p; p.play()
	var own := ResourceLoader.exists("res://audio/race_edm.ogg")          # not in the public source code: its licence forbids passing the file on
	var o_: AudioStreamOggVorbis = load("res://audio/race_edm.ogg" if own else "res://audio/race_diamond.ogg").duplicate(); o_.loop = true; o_.loop_offset = 13.25 if own else 0.0; songs.append(o_)
	menu_song = load("res://audio/race_diamond.ogg").duplicate(); menu_song.loop = true
	loops.music = AudioStreamPlayer.new(); loops.music.volume_db = -13.0; loops.music.bus = "Music"; add_child(loops.music)
	# a quiet hum without voices everywhere, traffic from the city side, and voices only where a crowd stands
	for k: String in ["amb_city", "amb_people", "amb_traffic"]: var o: AudioStreamOggVorbis = load("res://audio/%s.ogg" % k).duplicate(); o.loop = true; sounds[k] = o
	var bed := AudioStreamPlayer.new(); bed.stream = sounds.amb_city; bed.volume_db = -7; bed.bus = "Ambience"; add_child(bed); bed.play()
	for e: Array in [["amb_traffic", -3.0, 15.0, [[180, -28], [500, -20], [860, -26], [1300, -28], [1720, -28], [2075, 16], [2540, -26]]]]:
		for at: Array in e[3]:
			var p := AudioStreamPlayer3D.new(); p.stream = sounds[e[0]]; p.volume_db = e[1]; p.unit_size = e[2]; p.max_distance = 150; p.max_db = 0; p.bus = "Ambience"; p.attenuation_filter_cutoff_hz = 9000; add_child(p)
			p.position = track.centre(at[0]) + track.side(at[0]) * at[1] + Vector3(0, 1.7, 0); p.play(fposmod(absf(at[0]) * 7.3, 50.0)); emitters.append(p)
	for g: Dictionary in nature.groups:
		var p := AudioStreamPlayer3D.new(); p.stream = sounds.amb_people; p.volume_db = clampf(-9.0 + g.count * 0.45, -8.0, 0.0); p.unit_size = 7.0; p.max_distance = VOICE_RANGE; p.max_db = 0; p.bus = "Ambience"; add_child(p); p.position = g.at + Vector3(0, 1.6, 0); p.play(fposmod(g.at.x * 3.1, 50.0)); voices.append(p)
	loops.music.stream = menu_song; _set_music(); _race_sound(0.0)

func _next_song() -> void:
	song = (song + 1) % songs.size(); loops.music.stream = songs[song]; loops.music.volume_db = -10.0
	if settings.values.music_on: loops.music.play()

func test_run() -> bool: return OS.get_cmdline_user_args().size() > 0

func _set_music() -> void:
	var on: bool = settings.values.music_on
	if on == loops.music.playing: return
	loops.music.playing = on

func _menu_music() -> void:                                  # already playing: goes on without a jump
	if loops.music.stream == menu_song: return
	loops.music.stream = menu_song; loops.music.volume_db = -13.0
	if settings.values.music_on: loops.music.play()

func _race_sound(dt: float) -> void:                         # fades in 0.4 s, no click
	var want: float = 0.0 if state == MENU or get_tree().paused else 1.0; var i := AudioServer.get_bus_index("Race"); race_level = move_toward(race_level, want, dt / 0.4); AudioServer.set_bus_volume_db(i, linear_to_db(maxf(race_level, 0.0001))); AudioServer.set_bus_mute(i, race_level <= 0.0)
var race_level := 0.0

func _setting(k: String) -> void:
	match k:
		"music_on": _set_music()
		"motion": chase.calm = not settings.values.motion
		"view": chase.view = settings.values.view
		"fps": hud.fps.visible = settings.values.fps

func _paint_player() -> void: player.set_look(Menu.COLOURS[settings.values.hue][1], Menu.SHIRTS[settings.values.shirt][1])

func play(k: String, at: Node3D = null, db := -4.0, pitch := 1.0, bus := "Effects") -> void:
	if test: return
	if at and at != player:
		var p := AudioStreamPlayer3D.new(); p.stream = sounds[k]; p.pitch_scale = pitch; p.unit_size = 7; p.max_distance = 70; p.max_db = 0; p.volume_db = db; p.bus = "Effects"; at.add_child(p); p.finished.connect(p.queue_free); p.play()
	else: var p := AudioStreamPlayer.new(); p.stream = sounds[k]; p.pitch_scale = pitch; p.volume_db = db; p.bus = bus; add_child(p); p.finished.connect(p.queue_free); p.play()

# ---------------------------------------------------------------- things on the road
func _mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.6
	if glow > 0: m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
	return m

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.position = pos; mi.rotation = rot; parent.add_child(mi)

func _cyl(r0: float, r1: float, h: float) -> CylinderMesh: var c := CylinderMesh.new(); c.bottom_radius = r0; c.top_radius = r1; c.height = h; c.radial_segments = 20; return c

func _make(kind: String) -> Node3D:
	var n := Node3D.new()
	match kind:
		"tea":                                             # glass of tea: fills the stamina
			_part(n, _cyl(0.22, 0.30, 0.62), _mat(Color("b5591c"), 0.35), Vector3(0, 0.95, 0)); _part(n, _cyl(0.31, 0.32, 0.10), _mat(Color("f7ead2"), 0.5), Vector3(0, 1.31, 0))
			var t := TorusMesh.new(); t.inner_radius = 0.52; t.outer_radius = 0.60; _part(n, t, _mat(Color("3fc46a"), 1.6), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0))
		"push":                                            # golden arrow: a burst of speed
			var p := PrismMesh.new(); p.size = Vector3(0.8, 0.6, 0.22); _part(n, p, _mat(Color("ffc51a"), 1.3), Vector3(0, 1.25, 0)); _part(n, p, _mat(Color("ff7a1a"), 1.3), Vector3(0, 0.80, 0))
			var t := TorusMesh.new(); t.inner_radius = 0.62; t.outer_radius = 0.70; _part(n, t, _mat(Color("ff9d2e"), 1.6), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0))
		"stick":                                           # bamboo stick: four hard hits
			_part(n, _cyl(0.05, 0.04, 1.5), _mat(Color("d9b25a"), 0.5), Vector3(0, 1.0, 0), Vector3(0, 0, 0.7))
			for y: float in [-0.4, 0.0, 0.4]: _part(n, _cyl(0.058, 0.058, 0.03), _mat(Color("8a6a2a")), Vector3(-sin(0.7) * y, 1.0 + cos(0.7) * y, 0), Vector3(0, 0, 0.7))
			var t := TorusMesh.new(); t.inner_radius = 0.80; t.outer_radius = 0.88; _part(n, t, _mat(Color("e8413c"), 1.6), Vector3(0, 1.0, 0), Vector3(PI / 2, 0, 0))
		"cone":
			_part(n, _cyl(0.24, 0.05, 0.7), _mat(Color("e8541a")), Vector3(0, 0.38, 0)); _part(n, _cyl(0.175, 0.125, 0.17), _mat(Color.WHITE), Vector3(0, 0.42, 0)); var b := BoxMesh.new(); b.size = Vector3(0.52, 0.05, 0.52); _part(n, b, _mat(Color("1c1c1c")), Vector3(0, 0.025, 0))
		"crate":                                           # fruit crates that fell off a van
			for q: Array in [[0.0, 0.0, 0.0], [0.05, 0.42, 0.25]]:
				var b := BoxMesh.new(); b.size = Vector3(0.8, 0.40, 0.55); _part(n, b, _mat(Color("9a6a35")), Vector3(q[0], 0.2 + q[1], 0), Vector3(0, q[2], 0))
			var f := SphereMesh.new(); f.radius = 0.1; f.height = 0.2
			for k in 9: _part(n, f, _mat(Color("f08a1c") if k % 2 else Color("cfd12a")), Vector3(-0.26 + 0.26 * (k % 3), 0.86, -0.15 + 0.15 * (k / 3)))
		"pad":                                             # glowing arrows on the road: ride over them
			var p := PlaneMesh.new(); p.size = Vector2(2.7, 6.0); var m := ShaderMaterial.new(); m.shader = load("res://shaders/pad.gdshader"); _part(n, p, m, Vector3(0, 0.035, 0))
	add_child(n); return n

func _things() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var kinds := ["pad", "cone", "push", "tea", "pad", "cone", "stick", "pad", "crate", "tea", "push", "pad", "cone", "stick"]
	var s := 95.0; var k := 0
	while s < track.length - 70:
		var kind: String = kinds[k % kinds.size()]
		var row: Array = [-3.4, 0.0, 3.4] if kind in ["tea", "push"] and k % 3 == 0 else [[-2.9, 2.9], [0.0], [2.9], [-2.9]][k % 4] if kind == "pad" else [rng.randf_range(-3.9, 3.9)]
		for l: float in row:
			var n := _make(kind); n.position = track.place(s, l)
			if kind == "pad": n.basis = Basis.looking_at((track.centre(s + 2) - track.centre(s - 2)).normalized(), Vector3.UP)
			else: n.rotation.y = rng.randf_range(0, TAU) if kind == "crate" else 0.0
			things.append({node = n, kind = kind, s = s, lat = l, on = true, back = 0.0, fly = Vector3.ZERO, good = kind in ["tea", "push", "pad", "stick"], i = things.size()})
		s += rng.randf_range(30, 46); k += 1
	for i in range(8, track.n - 8, 16):                        # rewards on the second road
		var q: Variant = track.second[i]
		if q != null and q[3] > q[0] + 1.5: _thing(["push", "tea", "stick"][i / 16 % 3], i * track.ds, q[0] + rng.randf_range(-1.5, 1.5), rng)

const TRIP := 18.4                                         # 66 km/h: faster than this a pothole throws the rickshaw over
func hud_say(r: Node3D, t: String) -> void: if r == player: hud.say(t, 1.2)

func _thing(kind: String, s: float, l: float, rng: RandomNumberGenerator) -> void:
	var n := _make(kind); n.position = track.place(s, l); things.append({node = n, kind = kind, s = s, lat = l, on = true, back = 0.0, fly = Vector3.ZERO, good = true, i = things.size()})

func _touch(r: Node3D, t: Dictionary) -> void:
	match t.kind:
		"tea": r.stamina = 1.0; t.on = false; t.back = 6.0; t.node.visible = false; r.events.append("tea")
		"pad":
			if r.boost < 0.7: r.give_boost(1.3)
		"stick": r.stick = 4; t.on = false; t.back = 9.0; t.node.visible = false; r.events.append("got_stick")
		"push": r.give_boost(1.7); t.on = false; t.back = 6.0; t.node.visible = false
		"cone": t.on = false; t.back = 8.0; t.fly = r.vel * 0.7 + Vector3(0, 4.5, 0); r.vel *= 0.86; r.events.append("bump")
		"hole": 
			if r.speed > TRIP and r.safe <= 0 and minf(t.wide, t.long) > 0.45: hud_say(r, "Pothole!"); r.why = "pothole"; r.fall(1.0 if r.lat > t.lat else -1.0, r.speed * 0.8)
			elif r.safe <= 0: r.vel *= 0.72; r.safe = 0.35; r.boost = 0; r.events.append("bump"); if r == player: shake = 0.35
		"crate":
			if r.speed > 11 and r.safe <= 0: r.why = "crate"; r.fall(signf(r.lat - t.lat + 0.01), r.speed * 0.7)
			else: r.vel *= 0.4
			t.on = false; t.back = 9.0; t.fly = r.vel * 0.5 + Vector3(0, 3.5, 0)

# ---------------------------------------------------------------- race flow
func _spawn() -> void:
	for r: Node3D in racers: r.queue_free()
	racers.clear(); order.clear()
	OnFoot.cars = cars; OnFoot.mates = racers
	if online: _spawn_online(); return
	for i in 5:
		var r: Node3D = Racer.new(); add_child(r); r.title = CREW[i][0]; r.nick = r.title; r.is_player = i == 0; r.skill = CREW[i][3] * (1.0 + (CUP_FASTER * settings.values.cup_round if in_cup and i else 0.0))
		var mine: float = Menu.COLOURS[settings.values.hue][1]; var hue: float = CREW[i][1] if i else mine
		if i and mine > 0 and absf(hue - mine) < 0.065: hue = 0.0                # nobody else rides in the player's colour
		r.setup(track, track.grid[4 - i], hue, CREW[i][2] if i else Menu.SHIRTS[settings.values.shirt][1]); r.lane = [0.0, -2.2, 2.2, -0.8, 1.1][i]; r.reset_physics_interpolation(); racers.append(r)
		if i: _tag(r)
	player = racers[0]; hud.racers = racers; chase.reset(player.yaw, player.speed)

func _tag(r: Node3D) -> void:
	var tag := Label3D.new(); tag.text = r.nick; tag.font = Look.font(); tag.font_size = 44; tag.outline_size = 12; tag.pixel_size = 0.006; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.position.y = 2.55; tag.visibility_range_end = 40.0; r.add_child(tag)

# ---------------------------------------------------------------- online, see net.gd
var online := false
func _spawn_online() -> void:                                  # one racer per person; the own rickshaw is always racers[0], slot is its number for everybody
	var id: int = net.my_id(); var line := range(net.slots.size()); line.erase(net.slots.find_custom(func(e: Dictionary) -> bool: return e.owner == id)); line.push_front(net.slots.find_custom(func(e: Dictionary) -> bool: return e.owner == id))
	for k: int in line:
		var e: Dictionary = net.slots[k]; if e.owner == 0: continue
		var r: Node3D = Racer.new(); add_child(r); r.title = CREW[e.rider][0]; r.nick = e.name; r.slot = k; r.is_player = true; r.remote = e.owner != id
		r.setup(track, track.grid[k], Menu.COLOURS[e.hue][1], Menu.SHIRTS[e.shirt][1]); r.lane = [0.0, -2.2, 2.2, -0.8, 1.1, 0.4][k]; r.reset_physics_interpolation(); racers.append(r)
		if racers.size() > 1: _tag(r)
	player = racers[0]; hud.racers = racers; chase.reset(player.yaw, player.speed); life.eyes = racers

func online_race() -> void:                                    # the host has started
	if not net.slots.any(func(e: Dictionary) -> bool: return e.owner == net.my_id()): return
	if menu.is_open() and not busy: menu.close()
	online = true; in_cup = false; showcase.leave(); new_race(); hud.big.text = ""; hud.say("Waiting for your friends ...", 40.0); net.ready_to_go()

func online_lobby() -> void:
	if online: go_menu()
	if menu.is_open(): menu.show_page("online")

func online_end(_why: String) -> void: online_lobby()

func online_gone(r: Node3D) -> void:                           # somebody left: his rickshaw disappears
	racers.erase(r); order.erase(r); cars._near.erase(r); walkers.forget(r, player); hud.foe = null; hud.map.foe = null; hud.rank = _ranking(); prev_pos = hud.rank.find(player) + 1
	for q: Node3D in racers: 
		if q.grudge == r: q.grudge = null
		if q.by == r: q.by = null
	r.queue_free(); online_result()

func _after_settings() -> void:
	if net.riding(): _pause_online(true)
	else: hud.show_pause(true, _pause)

func _leave_online() -> void: net.leave(); go_menu()

func _pause_online(yes: bool) -> void: hud.show_menu_online(yes, func() -> void: _pause_online(false), _leave_online)

var _listed := false
func online_result() -> void:                                  # the list, again whenever somebody arrives
	if not online or not _listed or menu.is_open(): return
	var rows := []; var rk := _ranking(); var left: int = net.still_riding()
	for i in rk.size(): rows.append("%s    %s    %s" % [Hud.ordinal(i + 1), rk[i].nick, Hud.clock(rk[i].finish_time) if rk[i].finished else "still riding"])
	if player.downs > 0: rows.append("Racers knocked down: %d" % player.downs)
	if not net.hosting: rows.append("The host starts the next race.")
	elif left > 0: rows.append("%d still riding. A new race ends this one for everybody." % left)
	var at := rk.find(player) + 1; var out := ["Leave", _leave_online]; var more: Array = [["Lobby", net.stop_race], out]
	if net.can_start(): more.push_front(["Race again", net.start])
	hud.show_finish("YOU WON!" if at == 1 else "YOU FINISHED " + Hud.ordinal(at).to_upper(), rows, more if net.hosting else [out])

## From the menu: buttons slide out, the camera moves in, stripes cover the change, then the camera flies behind the rickshaw
func _launch(cup: bool) -> void:
	if busy: return
	busy = true; in_cup = cup; showcase.want_near = 4.2; showcase.want_shift = 0.0; await menu.leave(); await menu.cover(true)
	var o: Vector3 = cam.global_position - player.global_position; var f := [wrapf(atan2(o.x, o.z) - player.yaw, -PI, PI), Vector2(o.x, o.z).length(), o.y, cam.fov]
	new_race(); fly_from = f; fly = 0.0; busy = false; await menu.cover(false)

func go_menu() -> void:
	get_tree().paused = false; race_id += 1; state = MENU; online = false; _listed = false; in_cup = false; _rules(); driver_view = false; fly = 1.0; shake = 0.0; rush_now = 0.0; rush.visible = false; _menu_music()
	for k: String in ["ride", "drift", "wind"]: loops[k].volume_db = -60.0
	hud.hide_all(); _spawn(); cars.reset(); walkers.reset()
	for t: Dictionary in things: _restore(t)
	showcase.place(self, player, track); menu.open()

func new_race() -> void:
	get_tree().paused = false; race_id += 1; _listed = false; _rules(); menu.close(); showcase.leave(); cam.h_offset = 0.0; fly = 1.0
	if online: hole_rng.seed = hole_seed
	elif test: hole_rng.seed = race_id
	else: hole_rng.randomize()
	Potholes.scatter(self, track, things, hole_rng); _next_song(); _spawn(); state = COUNT; count = 3.99; clock = 0; driver_view = false; prev_pos = racers.size()
	for t: Dictionary in things: _restore(t)
	cars.reset(); walkers.reset(); passed.clear(); hud.show_race(); _camera(1.0); hud.say(TIPS[tip % TIPS.size()], 3.6); tip += 1; pressed_at = count if Input.is_action_pressed("pedal") else -1.0

func _rules() -> void:                                         # what the host has switched off
	Fight.allowed = not online or net.rules.fight; cars.use(not online or net.rules.traffic); walkers.net = net if online else null; life.led = online and not net.hosting
	if not online: life.eyes = []

func _restore(t: Dictionary) -> void:
	if t.kind == "pad": return
	if t.kind == "stick" and not Fight.allowed: t.on = false; t.back = INF; t.fly = Vector3.ZERO; t.node.visible = false; return
	t.on = true; t.back = 0.0; t.fly = Vector3.ZERO; t.node.visible = true; t.node.position = track.place(t.s, t.lat); t.node.rotation.x = 0; t.node.reset_physics_interpolation()

func _ranking() -> Array:
	var a := racers.duplicate()
	a.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.finish_time < y.finish_time if x.finished and y.finished else (x.finished if x.finished != y.finished else x.progress > y.progress))
	return a

func _human() -> Dictionary:
	if online and (hud.panel.visible or menu.is_open()): return {steer = 0.0, throttle = 0.0, brake = 0.0, drift = false, hit = false, sprint = false}
	if player.foot.on():
		var f := Vector3(sin(look_yaw), 0, cos(look_yaw)); var x: float = Input.get_axis("left", "right"); var y: float = Input.get_axis("brake", "pedal")
		return {steer = 0.0, throttle = 0.0, brake = 0.0, drift = false, hit = Input.is_action_just_pressed("hit"), sprint = Input.is_action_pressed("sprint"), walk = (f * y + Vector3(-f.z, 0, f.x) * x).limit_length(1.0)}
	return {steer = Input.get_axis("right", "left"), throttle = Input.get_action_strength("pedal"), brake = Input.get_action_strength("brake"), drift = Input.is_action_pressed("drift"), hit = Input.is_action_just_pressed("hit"), sprint = Input.is_action_pressed("sprint")}

func _physics_process(dt: float) -> void:
	if state == MENU and menu.is_open(): player.steer = sin(clock_menu * 0.5) * 0.35 if settings.values.motion else 0.0; clock_menu += dt; player._pose(dt)
	if state == MENU or state == COUNT and not net.hold: walkers.tick(dt, racers, cars); walkers.voices.clear()
	World.move_boats(boats, dt); nature.tick(dt, player.global_position if state != MENU else Vector3(0, -99, 0)); life.tick(dt, player.global_position if player else Vector3.ZERO, nature.water)
	for t: Dictionary in things:
		if t.good and t.on and t.kind != "pad": t.node.rotation.y += dt * 2.4
		if not t.on:
			t.back -= dt
			if t.fly != Vector3.ZERO: t.fly.y -= 12 * dt; t.node.position += t.fly * dt; t.node.rotation.x += dt * 7; t.node.visible = t.node.position.y > -1.5 and t.back > 6.5
			if t.back <= 0: _restore(t)
	if state == COUNT and not net.hold:
		var a := int(count); count -= dt
		if not Input.is_action_pressed("pedal"): pressed_at = -1.0
		elif pressed_at < 0: pressed_at = count
		if int(count) != a or a == 3 and hud.big.text == "": 
			if count >= 1: hud.big.text = str(int(count)); play("beep", null, -17)
		if count < 1.0: hud.big.text = "GO!"; play("go", null, -17); state = RACE; hud.say("Pedal!"); if not auto and pressed_at >= 0: _start(pressed_at - 1.0 <= GOOD_START)
	if state == RACE or state == DONE:
		if state == RACE and clock < 0.2 and not auto and pressed_at < 0 and Input.is_action_pressed("pedal"): pressed_at = 0.0; _start(true)
		clock += dt; cars.tick(dt, racers, things)
		for c: Dictionary in cars.honks: play("horn", c.n, -7, 0.72)
		walkers.tick(dt, racers, cars)
		for v: Dictionary in walkers.voices: _person_voice(v)
		walkers.voices.clear()
		for r: Node3D in racers:                                 # a lying rickshaw and a rider on foot: cars brake, rivals steer round them
			if r.crash > 0: walkers.crossing.append({s = r.s, lat = r.lat, on = true, kind = "wreck"}); if r.foot.on(): walkers.crossing.append({s = r.foot.s, lat = r.foot.lat, on = true, kind = "man"})
		_bad = _bad_things; Fight.step(dt, racers, cars)
		if hud.big.text == "GO!" and clock > 0.9: hud.big.text = ""
		var lead := 0.0
		for q: Node3D in racers: lead = maxf(lead, q.progress)
		for r: Node3D in racers:
			if r.remote: r.follow(dt, clock); continue
			var inp: Dictionary = _human() if r == player and not auto and not r.finished else Pilot.think(r, racers, _bad, cars)
			if r != player: r.rubber = move_toward(r.rubber, Pilot.rubber(r, player, lead), dt * 0.05); help_seen = maxf(help_seen, r.rubber)
			r.by_hand = r == player and not auto
			if inp.get("hit", false): Fight.swing(r, racers)
			r.tick(dt, inp); cars.hit(r)
			for t: Dictionary in things:
				if t.kind == "hole":
					if r.crash <= 0 and absf(cars.gap(r.s, t.s)) < t.long + 1.3 and Potholes.over(t, cars.gap(r.s, t.s), r.lat - t.lat): _touch(r, t)
				elif t.on and r.crash <= 0 and absf(t.s - r.s) < (3.2 if t.kind == "pad" else 1.7) and absf(t.lat - r.lat) < (1.45 if t.good else 1.0):
					_touch(r, t); if not t.on: net.took(t.i, t)
			if not r.finished and r.progress >= goal:
				r.finished = true; r.finish_time = clock - (r.progress - goal) / maxf(r.speed, 1.0); order.append(r); net.arrived(r)
				if r == player: _finish()
		if cars.near_miss(player) and state == RACE: player.stamina = minf(1.0, player.stamina + 0.2); close_calls += 1; hud.say("Near miss! + stamina", 1.0); play("pickup", null, -16)
		if player.foot.state == OnFoot.RUN and player.foot.close and not player.foot.alone and not auto: hud.say("%s: lift the rickshaw" % _key_name("hit"), 0.25)
		_bumps(); net.tick(dt); chase.feed(dt, player.speed, player.yaw, player.crash > 0)
		if test: _verify()
	for r: Node3D in racers: net.tell(r); _events(r)

var last_scold := -1
func _person_voice(v: Dictionary) -> void:
	if v.at.distance_squared_to(player.position) > 3600: return
	if v.what == "hit": play("bump", v.who, -6)
	if v.what == "hit" and v.who == player: shake = maxf(shake, 0.35); hud.say("Careful! People!", 1.2)
	last_scold = (last_scold + 1 + randi() % 6) % 8; var p := AudioStreamPlayer3D.new(); p.stream = sounds["shout%d" % last_scold]; p.pitch_scale = randf_range(0.82, 1.25); p.unit_size = 6; p.max_distance = 45; p.max_db = -6; p.volume_db = -9; p.bus = "Effects"; add_child(p); p.global_position = v.at + Vector3(0, 1.5, 0); p.finished.connect(p.queue_free); if not test: p.play()

var help_seen := 0.0
var close_calls := 0
func _start(good: bool) -> void:
	if good: player.give_boost(1.1); hud.say.call_deferred("Perfect start!", 1.4)
	else: player.slip = 0.7; hud.say.call_deferred("Too early! The chain slips", 1.4)

var _bad: Array = []
var _bad_things: Array:
	get: return things.filter(func(t: Dictionary) -> bool: return not t.good) + walkers.crossing

func _bumps() -> void:
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			var a: Node3D = racers[i]; var b: Node3D = racers[j]
			if a.position.distance_squared_to(b.position) > 16: continue
			for oa: float in [-0.75, 0.75]:
				for ob: float in [-0.75, 0.75]:
					var d: Vector3 = (b.position + b.forward() * ob) - (a.position + a.forward() * oa); d.y = 0
					var gap: float = d.length()
					if gap < 1.42 and gap > 0.01:
						var u := d / gap; var hit: float = (a.vel - b.vel).dot(u)
						if not a.remote: a.position -= u * (1.42 - gap) * 0.5               # the other PC moves its own half
						if not b.remote: b.position += u * (1.42 - gap) * 0.5
						if hit > 0:                                 # only a push: touching never tips anybody over
							if not a.remote: a.vel -= u * hit * 0.55
							if not b.remote: b.vel += u * hit * 0.55
							if hit > 2.5:                               # a hard shove costs balance on both sides, the pushed one loses more
								a.events.append("bump")
								if Fight.allowed: for e: Array in [[a, b, 0.010], [b, a, 0.022]]: if not e[0].remote and e[0].safe <= 0 and e[0].crash <= 0: e[0].balance = maxf(0.12, e[0].balance - hit * e[2]); e[0].hurt = maxf(e[0].hurt, 1.2)

func _events(r: Node3D) -> void:
	for e: String in r.events:
		match e:
			"crash": 
				if test: print("FALL %s s %.0f %s" % [r.title, r.s, r.why])
				_shout(r, true)
				if r == player: hud.say("%s knocked you down!" % r.by.nick if r.by else "Tipped over!", 1.8)
				elif r.by == player: hud.say("%s is down! + stamina" % r.nick, 1.6)
				r.by = null
			"land":
				play("crash", r, 0); if r == player: shake = 0.8
			"foot":
				if r == player: hud.say("%s %s %s %s: walk     Mouse: look around" % [_key_name("pedal"), _key_name("left"), _key_name("brake"), _key_name("right")], 3.0)
			"reach":
				pass
			"lift":
				play("bump", r, -12)
			"swing": play("swish", r, -8)
			"punch", "stick":
				if r.crash <= 0: _shout(r, false)
				play(e, r, -1); if r == player: shake = maxf(shake, 0.4)
				elif r.grudge == player: shake = maxf(shake, 0.12)
			"got_stick":
				if r == player: play("pickup", null, -12); hud.say("Bamboo stick! Four hard hits", 1.4)
			"tow":
				if r == player: play("boost", null, -18); hud.say("Slipstream!", 1.0)
			"boost": 
				if r == player: play("boost", null, -12); hud.say("Boost!", 1.0)
			"tea": 
				if r == player: play("pickup", null, -12); hud.say("Hot tea! Full stamina", 1.2)
			"bump": 
				play("bump", r, -6); if r == player: shake = maxf(shake, 0.2)
	r.events.clear()
	if r != player and not online and state == RACE and randf() < 0.0004: play("bell2", r, -5)

## A short cry, never the same one twice in a row; every racer has his own pitch
func _shout(r: Node3D, down: bool) -> void:
	var n := 4 if down else 8; var k: int = (int(r.get_meta("cry", randi() % n)) + 1 + randi() % (n - 1)) % n; r.set_meta("cry", k); r.set_meta("cries", int(r.get_meta("cries", 0)) + 1)
	play(("shout_fall%d" if down else "shout%d") % k, r, -9.0 if r == player else -4.0, r.voice * randf_range(0.96, 1.04))

func _finish() -> void:
	state = DONE
	if test: return
	var id := race_id; var t: float = player.finish_time; var record: bool = not auto and (settings.values.best <= 0 or t < settings.values.best)
	if record: settings.put("best", t)
	await get_tree().create_timer(2.6).timeout
	if state != DONE or id != race_id: return
	if online: _listed = true; _pause_online(false); online_result(); return
	var rows := []; var rk := _ranking()
	for i in rk.size(): rows.append("%s    %s    %s" % [Hud.ordinal(i + 1), rk[i].title, Hud.clock(rk[i].finish_time) if rk[i].finished else "still riding"])
	var at := rk.find(player) + 1; var again := ["Race again", new_race]; var out := ["Main menu", go_menu]; var title := "YOU WON!" if at == 1 else "YOU FINISHED " + Hud.ordinal(at).to_upper()
	if player.downs > 0: rows.append("Racers knocked down: %d" % player.downs)
	if record: rows.append("New best time!")
	if not in_cup: hud.show_finish(title, rows, [again, out]); return
	# championship: points, then the next round or the final table
	var pts: Array = settings.values.cup_points.duplicate(); var n: int = settings.values.cup_round
	for i in 5: pts[racers.find(rk[i])] += POINTS[i]
	var tb: Array = Menu.table(pts); rows.append(""); rows.append("Points:  " + "   ".join(tb.map(func(r: Array) -> String: return "%s %d" % [r[0], r[1]])))
	if n < 2: settings.put("cup_points", pts); settings.put("cup_round", n + 1); hud.show_finish("ROUND %d:  %s" % [n + 1, title], rows, [["Next round", new_race], out]); return
	var final := tb.find_custom(func(r: Array) -> bool: return r[2] == 0) + 1; settings.put("cup_points", [0, 0, 0, 0, 0]); settings.put("cup_round", 0)
	if settings.values.cup_best == 0 or final < settings.values.cup_best: settings.put("cup_best", final)
	hud.show_finish("CHAMPION!" if final == 1 else "CHAMPIONSHIP: " + Hud.ordinal(final).to_upper(), rows, [out])

func _pause() -> void:
	if state != RACE and state != COUNT: return
	if online: _pause_online(not hud.panel.visible); return
	get_tree().paused = not get_tree().paused; hud.show_pause(get_tree().paused, _pause)

func _process(dt: float) -> void:
	_race_sound(dt)
	if menu.typing(): return
	if Input.is_action_just_pressed("camera") and state != MENU: driver_view = not driver_view
	if Input.is_action_just_pressed("bell") and state != MENU:
		play("bell")
		if state == RACE: var n: Array = cars.bell(player); net.rang(player); if n[0] + n[1] > 0: hud.say("The car moves over" if n[0] > 0 else "This driver does not listen!", 1.0)
	if Input.is_action_just_pressed("horn") and state != MENU: play("horn")
	if menu.listening != "" or Engine.get_process_frames() <= menu.key_frame + 1: return
	if Input.is_action_just_pressed("music"): settings.put("music_on", not settings.values.music_on); hud.say("Music on" if settings.values.music_on else "Music off", 1.2)
	for e: Array in [["quieter", -0.1], ["louder", 0.1]]:
		if Input.is_action_just_pressed(e[0]): settings.put("master", clampf(snappedf(settings.values.master + e[1], 0.1), 0, 1)); hud.say("Volume %d%%" % roundi(settings.values.master * 100), 1.2)
	if Input.is_action_just_pressed("fps"): settings.put("fps", not settings.values.fps)
	if state == MENU:
		if menu.is_open() or busy: showcase.step(dt, cam, player, settings.values.motion)
		return
	_camera(dt)
	if racers.size():
		var rk := _ranking(); var pos := rk.find(player) + 1
		hud.rank = rk; hud.update_race(player, pos, player.finish_time if player.finished else clock, goal, dt)
		if pos < prev_pos and state == RACE and clock > 3: hud.say("%s place!" % Hud.ordinal(pos), 1.0)
		prev_pos = pos
	rush_now = lerpf(rush_now, clampf((absf(player.speed) - 17.0) / 11.0, 0.0, 1.0) if player.crash <= 0 else 0.0, 1.0 - exp(-dt * 5.0)); rush.visible = rush_now > 0.03 and not Input.is_action_pressed("rear") and settings.values.motion; (rush.material as ShaderMaterial).set_shader_parameter("amount", rush_now); (rush.material as ShaderMaterial).set_shader_parameter("clock", fposmod(Time.get_ticks_msec() * 0.001, 1000.0))
	loops.wind.volume_db = linear_to_db(maxf(rush_now, 0.001)) - 15; loops.wind.pitch_scale = 0.85 + 0.4 * rush_now
	loops.ride.volume_db = linear_to_db(clampf(absf(player.speed) / 22.0, 0.001, 0.5)) - 14; loops.ride.pitch_scale = clampf(0.6 + absf(player.speed) / 22.0, 0.5, 1.8); loops.drift.volume_db = -19.0 if player.drift_dir != 0 else -60.0

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"): _pause()

## Mouse on foot: turns the view round the rider
var look_yaw := 0.0
var look_pitch := 0.30
var was_off := false
func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and was_off and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: look_yaw = wrapf(look_yaw - e.relative.x * 0.0032, -PI, PI); look_pitch = clampf(look_pitch + e.relative.y * 0.0028, -0.12, 1.15)

func _mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if state == RACE and not auto and not get_tree().paused and not hud.panel.visible and not menu.is_open() and player and player.foot.on() and player.foot.state < OnFoot.LIFT else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want: Input.mouse_mode = want

## Third-person place behind the rider; comes closer when a vehicle or the ground is in the way
func _foot_view(man: Vector3) -> Vector3:
	var o := Vector3(-sin(look_yaw) * cos(look_pitch), sin(look_pitch), -cos(look_yaw) * cos(look_pitch)); var from := man + Vector3(0, 1.45, 0); var far := 0.6; var bx: Array = cars.boxes(player.foot.s, racers, player)
	for i in 14:
		var p := from + o * (0.6 + i * 0.25); var q: Vector2 = track.locate(p, player.foot._hint); var y: float = p.y - track.height(q.x, q.y)
		if y < 0.25 or bx.any(func(b: Array) -> bool: return y < b[5] + 0.15 and absf(cars.gap(q.x, b[0])) < b[2] + 0.2 and absf(q.y - b[1]) < b[3] + 0.2): break
		far = 0.6 + i * 0.25
	foot_far = minf(far, foot_far + 0.06); return from + o * foot_far
var foot_far := 3.8

var away := 0.0                # 1 = the camera watches the rider on foot
var last_man := Vector3.ZERO
func _key_name(a: String) -> String:
	for e: InputEvent in InputMap.action_get_events(a): if e is InputEventKey: return OS.get_keycode_string(e.physical_keycode if e.physical_keycode else e.keycode)
	return a.to_upper()

func _camera(dt: float) -> void:
	shake = maxf(0, shake - dt * 1.6)
	var xf: Transform3D = player.get_global_transform_interpolated()
	if not settings.values.motion: shake = 0.0
	var jit := Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.25
	_mouse(); var on_foot: bool = player.foot.on(); var off: bool = on_foot and player.foot.state < OnFoot.LIFT       # from the moment he lifts the rickshaw: back to the race view
	if off and not was_off: var f0: Vector3 = -cam.global_basis.z; look_yaw = atan2(f0.x, f0.z); look_pitch = 0.30; foot_far = 3.8
	was_off = off; away = move_toward(away, 1.0 if off else 0.0, dt * (2.2 if off else 1.6))
	var c: Dictionary = chase.step(dt, xf.origin, player.vel, player.yaw, player.speed, track, player.idx)
	if away > 0:
		if on_foot: var fr := Engine.get_physics_interpolation_fraction(); last_man = player.foot.last.lerp(player.foot.pos, fr); last_man.y = track.height(player.foot.s, player.foot.lat) + clampf(last_man.y - track.height(player.foot.s, player.foot.lat) - 1.0, 0.0, 2.0)
		if off: look_yaw -= Input.get_joy_axis(0, JOY_AXIS_RIGHT_X) * dt * 2.6 * float(absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)) > 0.2)
		var k := smoothstep(0.0, 1.0, away); var p: Vector3 = _foot_view(last_man); var look: Vector3 = p + (last_man + Vector3(0, 1.45, 0) - p).normalized() * 6.0; cam.global_position = (c.pos as Vector3).lerp(p, k) + jit; cam.look_at((c.look as Vector3).lerp(look, k)); cam.fov = lerpf(c.fov, 66.0, k); return
	if Input.is_action_pressed("rear") and fly >= 1.0:       # look back over the seat, as long as the button is held
		var b: Vector3 = xf.basis.z; b.y = 0; b = b.normalized(); cam.global_position = xf.origin - b * 1.45 + Vector3(0, 2.15, 0); cam.look_at(cam.global_position - b * 10.0 - Vector3(0, 1.3, 0)); cam.fov = 72.0; return
	if driver_view and player.crash <= 0:
		cam.global_transform = xf * Transform3D(Basis(Vector3.UP, PI), player.eye_point(dt)); cam.rotate_object_local(Vector3.RIGHT, -0.16); cam.fov = lerpf(cam.fov, 76 + 16 * rush_now, minf(1, dt * 5)); cam.position += jit; return
	if fly < 1.0:                                      # swing round the rickshaw, never through it
		fly = minf(1.0, fly + dt / Look.T_ZOOM); var t := smoothstep(0.0, 1.0, fly); var o: Vector3 = c.pos - xf.origin; var a: float = player.yaw + fly_from[0] + wrapf(atan2(o.x, o.z) - player.yaw - fly_from[0], -PI, PI) * t
		cam.global_position = xf.origin + Vector3(sin(a), 0, cos(a)) * lerpf(fly_from[1], Vector2(o.x, o.z).length(), t) + Vector3(0, lerpf(fly_from[2], o.y, t), 0); cam.look_at((xf.origin + Vector3(0, 1, 0)).lerp(c.look, t)); cam.fov = lerpf(fly_from[3], c.fov, t); return
	cam.global_position = c.pos + jit; cam.look_at(c.look); cam.fov = c.fov

# ---------------------------------------------------------------- automatic tests
var car_gap := INF
func _verify() -> void:
	for i in cars.list.size():
		var c: Dictionary = cars.list[i]; car_gap = minf(car_gap, fposmod((cars.lines[0 if c.way > 0 else 1][(cars.lines[0 if c.way > 0 else 1].find(c) + 1) % cars.lines[0 if c.way > 0 else 1].size()].s - c.s) * c.way, track.length))
		if absf(c.lat) + c.wide * 0.5 > track.half_width: bad.append("car %d off the road at s %.0f" % [i, c.s])
		var ds: float = cars.gap(c.s, player.s)
		if c.way > 0 and ds > 2 and ds < 30: passed[i] = false
		elif c.way > 0 and ds < -3 and ds > -30 and passed.has(i): passed[i] = true
		for r: Node3D in racers:
			if r.crash <= 0 and r.safe <= 0 and absf(r.lat - c.lat) < c.wide * 0.5 + 0.2 and absf(fposmod(r.s - c.s + 50.0, track.length) - 50.0) < c.len * 0.5: bad.append("%s inside a car at s %.0f" % [r.title, r.s])
	if not driver_view and not Input.is_action_pressed("rear"):
		var q: Vector2 = track.locate(cam.global_position, player.idx); var cb: Vector2 = track.bounds(q.x, q.y); cam_far = maxf(cam_far, maxf(q.y - cb.y, cb.x - q.y)); cam_low = minf(cam_low, cam.global_position.y - track.height(q.x, q.y))
	for r: Node3D in racers:
		if not r.position.is_finite() or not is_finite(r.yaw): bad.append("%s position broken at %.1f s" % [r.title, clock])
		if r.lat > track.bounds(r.s, r.lat).y + 0.6 or r.lat < track.bounds(r.s, r.lat).x - 0.9: bad.append("%s outside the walls at s %.0f lat %.2f" % [r.title, r.s, r.lat])
		if absf(r.position.y - track.height(r.s, r.lat)) > 0.35: bad.append("%s height wrong at s %.0f" % [r.title, r.s])
		if r.speed > 34: bad.append("%s too fast %.1f" % [r.title, r.speed])

## The same ride at 30, 60 and 144 frames per second must give the same camera, and a stopped or reversing rickshaw a still one
func _test_cam() -> void:
	var runs := []; var S0 := 900.0
	for fps: int in [30, 60, 144]:
		var c := preload("res://scripts/chase_cam.gd").new(); var sp := 0.0; var d := S0; var log := []; var rows := []; var dt := 1.0 / fps; var y0 := 0.0; var turned := 0.0
		c.reset(atan2(track.dir(d).x, track.dir(d).z), 0)
		for i in fps * 12:
			var t := i * dt; var a := 9.0 if t < 1.6 else 0.0 if t < 4 else 6.0 if t < 5 else -12.0 if t < 6.7 else 0.0
			sp = maxf(0, sp + a * dt) if t < 9 else maxf(-3.0, sp - 4 * dt); d += sp * dt; var f: Vector3 = track.dir(d); var yaw := atan2(f.x, f.z)
			c.feed(dt, sp, yaw, false); c.step(dt, track.place(d, 0), f * sp, yaw, sp, track, int(d / track.ds))
			if t >= 8.0: turned = maxf(turned, absf(wrapf(c.heading - (y0 if y0 != 0 else c.heading), -PI, PI))); y0 = c.heading if y0 == 0 else y0
			if (i + 1) % (fps / 2 if fps != 144 else 72) == 0: log.append(Vector3(c.dist, c.fov, c.side)); rows.append("%.1f" % c.dist)
		runs.append(log); print("CAM %d fps: distance every half second %s, turned while stopped and reversing %.1f degrees" % [fps, " ".join(rows), rad_to_deg(turned)])
	var worst := Vector3.ZERO
	for i in runs[0].size():
		for k in 2: worst = worst.max((runs[k][i] - runs[2][i]).abs())
	print("CAM biggest difference between frame rates: distance %.2f m, view angle %.2f degrees, side %.2f m" % [worst.x, worst.y, worst.z])
	var quiet := 0; var loud := 0; var worst_v := 0.0
	for s in range(0, int(track.length), 5):
		var d := INF
		for v: Node3D in voices: d = minf(d, v.position.distance_to(track.centre(s)))
		var crowd: int = nature.count_near(track.centre(s), 40.0); loud += int(d < VOICE_RANGE); quiet += int(d >= VOICE_RANGE)
		if d < VOICE_RANGE and crowd == 0: worst_v += 1
	print("VOICES %d places, heard on %d%% of the lap, silent on %d%%, heard with nobody in 40 m: %d of %d points" % [voices.size(), 100 * loud / (loud + quiet), 100 * quiet / (loud + quiet), int(worst_v), loud])
	World.move_boats(boats, 0.1)
	var near := INF; var who := ""; var step := 0.0; var bank := {}
	for k in 2400:
		var old := boats.map(func(b: Dictionary) -> Vector3: return b.node.position); World.move_boats(boats, 0.5)
		for i in boats.size():
			step = maxf(step, old[i].distance_to(boats[i].node.position))
			for j in range(i + 1, boats.size()):
				var g: float = boats[i].node.position.distance_to(boats[j].node.position)
				if g < near: near = g; who = boats[i].kind + " and " + boats[j].kind
	for b: Dictionary in boats: bank[b.kind] = bank.get(b.kind, 0) + 1
	# swan boats against the others and the jetties, traffic against itself and the race road
	var fixed: Array[Vector3] = []; var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://nature/places.json")); var sw := INF; var gap := INF; var side := INF
	for m: Array in pl.moored: fixed.append(Vector3(m[0], -2.6, -m[1]))
	for k in 900:
		World.move_boats(boats, 0.4); life.tick(0.4, track.centre(k * 7.0), nature.water)
		for w: Dictionary in life.swans:
			for b: Dictionary in boats: sw = minf(sw, w.n.position.distance_to(b.node.position))
			for q: Vector3 in fixed: sw = minf(sw, w.n.position.distance_to(q))
		for L: Dictionary in life.lanes:
			for i in L.list.size():
				if i: gap = minf(gap, L.list[i - 1].at - L.list[i].at - (L.list[i - 1].len + L.list[i].len) * 0.5)
				var f: Vector2 = track.locate(L.list[i].n.position, -1) if k % 60 == 0 else Vector2(0, 99); side = minf(side, absf(f.y))
	print("LIFE swans %d, closest to another boat %.1f m; traffic %d vehicles, smallest gap %.1f m, closest to the middle of the race road %.1f m" % [life.swans.size(), sw, life.lanes.reduce(func(m: int, L: Dictionary) -> int: return m + L.list.size(), 0), gap, side])
	print("BOATS %s, closest pair in 20 minutes %.1f m (%s), biggest move in half a second %.2f m" % [bank, near, who, step]); get_tree().quit()

## Records what the player hears during the first 25 seconds of a race
func _record() -> void:
	var rec := AudioEffectRecord.new(); AudioServer.add_bus_effect(0, rec); await get_tree().create_timer(1).timeout; new_race(); rec.set_recording_active(true)
	await get_tree().create_timer(13).timeout; play("bell"); await get_tree().create_timer(12).timeout; rec.set_recording_active(false)
	rec.get_recording().save_to_wav(ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures/sound_check.wav")); print("RECORDED"); get_tree().quit()

func _test() -> void:
	seed(5); await get_tree().process_frame
	new_race()
	var k := 0
	while clock < 420 and order.size() < 5: await get_tree().physics_frame; k += 1
	for r: Node3D in order: print("FINISH %s %s crashes %d" % [r.title, Hud.clock(r.finish_time), r.crashes])
	print("HELP at most %.0f %% faster, first to last %.1f s" % [help_seen * 100, order[-1].finish_time - order[0].finish_time])
	print("RACE finished %d of 5, faults %d %s" % [order.size(), bad.size(), str(bad.slice(0, 5))])
	print("FIGHT knocked down: %s, near misses %d" % [racers.map(func(r: Node3D) -> String: return "%s %d" % [r.title, r.downs]), close_calls])
	print("CARS %d on the race road, you overtook %d, smallest gap between two cars %.0f m" % [cars.list.size(), passed.values().count(true), car_gap])
	print("CAMERA past the walls %.2f m (below 0 is good), lowest %.2f m above the ground" % [cam_far, cam_low])
	var worst := 0.0; var gaps: Array[Vector3] = []            # feet must stay on the pedals through a whole turn
	for i in 24:
		player.pedal = i / 24.0; player._pose(0.0); player.skeleton.force_update_all_bone_transforms()
		for sd: String in ["l", "r"]: gaps.append(player.parts["Rickshaw_Pedal_" + sd.to_upper()].global_position - player.skeleton.global_transform * player.skeleton.get_bone_global_pose(player.skeleton.find_bone("ball_" + sd)).origin)
	for i in range(2, gaps.size()): worst = maxf(worst, gaps[i].distance_to(gaps[i % 2]))
	print("FEET drift from the pedals %.1f mm, distance %.2f m" % [worst * 1000, gaps[0].length()])
	# a hard crash must reset after 2 seconds
	new_race(); while state != RACE: await get_tree().physics_frame
	while clock < 6: await get_tree().physics_frame
	var c0 := clock; player.safe = 0; player.fall(1.0); while player.crash > 0: await get_tree().physics_frame
	print("CRASH lasted %.2f s, back on the road at side %.1f" % [clock - c0, player.lat])
	# drift must give a push
	var tm := 0.0; player.lat = 0; player.position = track.place(player.s, 0); player.vel = player.forward() * 17; auto = true
	player.boost = 0
	for i in 65: player.tick(1 / 60.0, {steer = 0.35, throttle = 1.0, brake = 0.0, drift = true, sprint = false})
	var ch: float = player.drift; player.tick(1 / 60.0, {steer = 0.0, throttle = 1.0, brake = 0.0, drift = false, sprint = false}); print("DRIFT charge %.2f boost %.2f s" % [ch, player.boost])
	player.stamina = 1.0; tm = 0
	while player.stamina > 0.03 and tm < 10: player.tick(1 / 60.0, {steer = 0.0, throttle = 1.0, brake = 0.0, drift = false, sprint = true}); tm += 1 / 60.0
	print("SPRINT lasts %.1f s" % tm)
	# real key presses
	auto = false; new_race(); while state != RACE: await get_tree().physics_frame
	_key(KEY_W, true); await _wait(3.0); print("KEY W: speed %.1f m/s" % player.speed)
	var a0: float = player.yaw; _key(KEY_D, true); await _wait(0.3); _key(KEY_D, false); print("KEY D: turned %.0f degrees right" % rad_to_deg(a0 - player.yaw)); await _wait(0.2)
	a0 = player.yaw; _key(KEY_A, true); await _wait(0.5); _key(KEY_A, false); print("KEY A: turned %.0f degrees left" % rad_to_deg(player.yaw - a0)); await _wait(3.0); print("HANDS OFF 3 s: side %.1f m, speed %.1f, crashes %d" % [player.lat, player.speed, player.crashes])
	_key(KEY_C, true); await get_tree().process_frame; await get_tree().process_frame; _key(KEY_C, false); print("KEY C: driver view ", driver_view)
	for e: Array in [["held", true], ["let go", false]]:
		_key(KEY_R, e[1]); await _frames(3); print("KEY R %s: camera looks %s" % [e[0], "back" if cam.global_basis.z.dot(player.forward()) > 0.7 else "forward"])
	_key(KEY_W, false); _key(KEY_S, true); await _wait(1.6); _key(KEY_S, false); print("KEY S: speed %.1f m/s" % player.speed)
	_key(KEY_ESCAPE, true); await get_tree().process_frame; await get_tree().process_frame; _key(KEY_ESCAPE, false); print("KEY Esc: paused ", get_tree().paused); await get_tree().process_frame
	hud.box.get_child(1).pressed.emit(); print("BUTTON Continue: paused ", get_tree().paused, "  faults ", bad.size()); get_tree().quit()

## Riding into a car: fast from behind tips over, slowly only bumps, from the side pushes away. A rickshaw lying in the road stops the car.
func _test_cars() -> void:
	await get_tree().process_frame
	for e: Array in [["fast behind", -6.0, 0.0, 24.0, 0.0], ["head on", -30.0, 0.0, 17.0, 0.0], ["slow behind", -4.5, 0.0, 17.5, 0.0], ["from the side", 0.0, 2.6, 11.0, 0.45]]:
		new_race(); state = MENU; for r: Node3D in racers: r.position = track.place(1800, 0)
		var c: Dictionary = cars.lines[1][7] if e[0] == "head on" else cars.lines[0][5]; c.now = c.v; player.position = track.place(c.s + e[1], c.lat - signf(c.lat) * e[2]); player.idx = -1; var f: Vector2 = track.locate(player.position, -1); player.s = f.x; player.lat = f.y; player.idx = int(f.x / track.ds)
		var d: Vector3 = track.dir(player.s); player.yaw = atan2(d.x, d.z) + e[4] * (-signf(c.lat)); player.vel = player.forward() * e[3]; player.events.clear(); var inside := 0; var ev := {}
		for i in 90:
			player.tick(1 / 60.0, {steer = 0.0, throttle = 1.0, brake = 0.0, drift = false, sprint = false}); cars.hit(player); cars.tick(1 / 60.0, [player], []); player.balance = 1.0
			for q: String in player.events: ev[q] = ev.get(q, 0) + 1
			player.events.clear()
			if absf(player.lat - c.lat) < c.wide * 0.5 and absf(player.s - c.s) < c.len * 0.5: inside += 1
		print("CAR hit %s: events %s, frames inside the car %d, car speed after %.1f m/s, still %.1f m behind" % [e[0], ev, inside, c.now, c.s - player.s])
	get_tree().quit()

## Real cost of a picture without the monitor's limit. "--bench parts" switches single effects off to see what they cost
const VIEWS := [[60, "street"], [625, "modhubag"], [1100, "west"], [1500, "park"], [2225, "midbridge"], [2560, "home"]]
## Which part of the game logic costs time, in a real race. Vsync off, so the frame rate is the true one
func _perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); await get_tree().create_timer(2).timeout; new_race(); auto = true
	while state != RACE: await get_tree().process_frame
	for k: float in [90.0, 800.0, 1300.0, 1700.0, 2450.0]:
		_jump(k); await get_tree().create_timer(2.0).timeout; var n := 0; var t0 := Time.get_ticks_usec(); var ph := 0.0; var pr := 0.0; var worst := 0; var last := t0
		while Time.get_ticks_usec() - t0 < 4000000:
			await get_tree().process_frame; n += 1; ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS); pr += Performance.get_monitor(Performance.TIME_PROCESS); var now := Time.get_ticks_usec(); worst = maxi(worst, now - last); last = now
		print("PERF s %.0f fps %.0f worst frame %.0f ms | logic step %.1f ms, frame part %.1f ms | draws %d" % [player.s, n / 4.0, worst / 1000.0, ph / n * 1000, pr / n * 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	set_physics_process(false); set_process(false); var dt := 1 / 60.0; var none := {steer = 0.0, throttle = 1.0, brake = 0.0, drift = false, sprint = false}
	var parts := {"cars": func() -> void: cars.tick(dt, racers, things), "walkers": func() -> void: walkers.tick(dt, racers, cars), "pilots": _perf_pilots, "racers": _perf_racers.bind(none), "boats": func() -> void: World.move_boats(boats, dt), "camera": func() -> void: _camera(dt), "bumps": _bumps, "bad things": func() -> void: walkers.gap(_bad_things.size(), 0)}
	for nm: String in parts:
		var t0 := Time.get_ticks_usec(); for i in 60: parts[nm].call()
		print("PART %-12s %.2f ms" % [nm, (Time.get_ticks_usec() - t0) / 60000.0])
	get_tree().quit()

func _perf_pilots() -> void:
	for r: Node3D in racers: Pilot.think(r, racers, _bad, cars)
func _perf_racers(inp: Dictionary) -> void:
	for r: Node3D in racers: r.tick(1 / 60.0, inp)

## Several copies of the game race each other: --test-net host 6 / --test-net join 127.0.0.1:24600 name. Each writes what it sees twice a second; tools/net_check.py compares
func _test_net(a: PackedStringArray) -> void:
	Engine.max_fps = 60; auto = true; var i := a.find("--test-net"); var hosting: bool = a[i + 1] == "host"; settings.values.nick = "Host" if hosting else a[i + 3]; goal = 480.0; var need: int = int(a[i + 2]) if hosting else 0; var t0 := Time.get_ticks_msec(); await get_tree().create_timer(0.5).timeout
	if hosting:
		print("NET host ", net.host(), " may start alone: ", net.can_start())
		while net.people.size() < need and Time.get_ticks_msec() - t0 < 40000: await get_tree().create_timer(0.2).timeout
		print("NET lobby ", net.people.values().map(func(p: Dictionary) -> String: return "%s/%s" % [p.name, net.RIDERS[p.rider]])); net.start()
	else:
		if a[i + 3] == "Old": net.mine = "rickshaw-1"
		for k in 120:
			if a[i + 3] in ["Old", "Seventh"] and net.note != "": break
			if not net.on or not (net.joining or net.people.size()): net.join(a[i + 2])
			await get_tree().create_timer(0.5).timeout
			if net.people.size(): break
	net.changed.connect(func() -> void: if not net.on: print("NET end: ", net.note))
	var done := -1
	for race in 2:
		while net.on and not (online and state == RACE and race_id != done): await get_tree().physics_frame
		if not net.on: break
		var hs := 0.0; for t: Dictionary in things: if t.kind == "hole": hs += t.s * 1.7 + t.lat
		print("NET race %d racers %d holes %.3f cars %d fight %s grid %.0f people %d" % [race + 1, racers.size(), hs, cars.list.size(), Fight.allowed, player.progress, walkers.list.size()]); var next := 1.0; var id := race_id; var fell := false
		while net.on and online and race_id == id:
			await get_tree().physics_frame
			if clock >= next:
				var row := []; for r: Node3D in racers: row.append([r.slot, snappedf(r.progress, 0.01), snappedf(r.lat, 0.01), int(r.crash > 0), r.foot.state, snappedf(r.foot.pos.x, 0.01) if r.foot.on() else 0.0, snappedf(r.foot.pos.z, 0.01) if r.foot.on() else 0.0, snappedf(r.balance, 0.01)])
				print("SEE ", JSON.stringify({"race": net.number - 1, "t": next, "me": player.slot, "r": row, "c": cars.list.map(func(c: Dictionary) -> float: return snappedf(c.s, 0.01)), "v": life.all.map(func(c: Dictionary) -> float: return snappedf(c.at, 0.01)), "w": walkers.list.map(func(q: Dictionary) -> Array: return [snappedf(q.s, 0.01), snappedf(q.lat, 0.01), q.state])})); next += 0.5
			if settings.values.nick == "Thrown" and clock > 9.0 and not fell: fell = true; player.safe = 0.0; player.fall(1.0, 16.0)
			if settings.values.nick == "Leaver" and race == 0 and clock > 16.0: print("NET leaving"); get_tree().quit(); return
			done = race_id
			if hosting and a.size() > i + 3 and a[i + 3] == "dies" and clock > 10.0: print("NET host dies"); OS.kill(OS.get_process_id())
			if clock > 42.0 or net.still_riding() == 0 and clock > 20.0: break
		await get_tree().create_timer(1.0).timeout
		if not net.on: break
		print("NET result %d: " % (race + 1), _ranking().map(func(r: Node3D) -> String: return "%s %.1f" % [r.nick, r.finish_time]), " downs ", player.downs, " crashes ", player.crashes, " fps ", Engine.get_frames_per_second())
		if hosting and race == 0: net.set_rule("traffic", false); net.set_rule("fight", false); await get_tree().create_timer(1.0).timeout; net.start()
	if hosting: net.stop_race(); await get_tree().create_timer(1.5).timeout; print("NET back in the lobby: ", state == MENU and menu.page_name == "online"); net.leave()
	else:
		var w := 0.0
		while net.on and w < 25.0: await get_tree().create_timer(0.2).timeout; w += 0.2
	print("NET over: on %s, menu %s, page %s, note %s" % [net.on, menu.is_open(), menu.page_name, net.note]); get_tree().quit()

func _shots_net() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout
	menu.show_page("online"); await get_tree().create_timer(0.8).timeout; await _shot("net_join"); settings.values.nick = "Player A"; net.host()
	for i in 5: net.people[100 + i] = {name = "Player " + "BCDEF"[i], rider = i + 1, hue = i + 1, shirt = i}
	net.changed.emit(); await get_tree().create_timer(0.8).timeout; await _shot("net_lobby")
	net.slots = []; for i in 6: net.slots.append({rider = i, owner = [1, 100, 101, 102, 103, 104][i], name = "Player " + "ABCDEF"[i], hue = i, shirt = i})
	auto = true; hole_seed = 5; net.number = 1; online_race(); net.hold = false; await get_tree().create_timer(0.6).timeout; await _shot("net_grid"); cam.global_position = track.place(track.length - 1.0, -4.4) + Vector3(0, 1.9, 0); set_process(false); cam.look_at(track.place(track.length - 13.0, 1.0) + Vector3(0, 0.8, 0)); cam.fov = 60; await get_tree().create_timer(0.3).timeout; await _shot("net_six")
	var k: Node3D = racers.filter(func(r: Node3D) -> bool: return r.title == "Rakib")[0]; cam.global_position = k.position + k.forward() * 2.4 + Vector3(0.7, 1.7, 0); cam.look_at(k.position + Vector3(0, 1.4, 0)); cam.fov = 45; await get_tree().create_timer(0.3).timeout; await _shot("net_rakib"); get_tree().quit()

## On foot with real keys and mouse: solid bus, camera turns, lifting, view goes back. Then the potholes of many races
func _test_foot() -> void:
	await get_tree().process_frame; new_race(); while state != RACE: await get_tree().physics_frame
	for r: Node3D in racers: if r != player: _far(r)
	var bus: Dictionary = cars.lines[0].filter(func(c: Dictionary) -> bool: return c.len > 8)[0]; var inside := 0; var o := {n = 0}
	for mode: String in ["keys", "by himself"]:
		_put(1900.0, -2.6, 0.0); player.by_hand = true; player.fall(1.0, 16.0); while player.foot.state != OnFoot.RUN: await get_tree().physics_frame
		bus.v = 0.0; bus.now = 0.0; bus.s = fposmod(player.s + 9.0, track.length); bus.lat = -2.6; bus.lane = -2.6                    # the bus stops between him and the rickshaw
		player.foot.pos = track.place(bus.s + 7.0, -2.6) + Vector3(0, 0.95, 0); player.foot.s = bus.s + 7.0; await _frames(2); var d: Vector3 = track.dir(bus.s); look_yaw = atan2(-d.x, -d.z); var t0 := 0.0; var least := INF
		if mode == "keys": _key(KEY_W, true)
		while player.foot.on() and t0 < 14.0:
			await get_tree().physics_frame; t0 += 1 / 60.0; var ds: float = absf(cars.gap(player.foot.s, bus.s)); var dl: float = absf(player.foot.lat - bus.lat); least = minf(least, maxf(ds - 4.8, dl - bus.wide * 0.5)); if ds < 4.7 and dl < bus.wide * 0.5 - 0.05: inside += 1
			if mode == "keys" and t0 > 3.0: break
		_key(KEY_W, false); print("FOOT bus in the way, %s: %d frames inside, nearest %.2f m, %s" % [mode, inside, least, "still in front of it" if player.foot.on() else "riding again after %.1f s" % t0])
		if mode == "keys": 
			var y0 := look_yaw; var e := InputEventMouseMotion.new(); e.relative = Vector2(200, 60); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; was_off = true; _input(e); print("FOOT mouse turns the view %.0f degrees%s" % [rad_to_deg(absf(wrapf(look_yaw - y0, -PI, PI))), "" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else " (no mouse in this window)"])
			look_yaw = atan2(d.x, d.z); var s0: float = player.foot.s; var l0: float = player.foot.lat
			for k: Array in [[KEY_W, "W"], [KEY_S, "S"], [KEY_A, "A"], [KEY_D, "D"]]:
				s0 = player.foot.s; l0 = player.foot.lat; _key(k[0], true); await _wait(0.5); _key(k[0], false); print("FOOT %s for half a second: %.1f m along, %.1f m to the right" % [k[1], cars.gap(player.foot.s, s0), player.foot.lat - l0]); await _wait(0.1)
			player.foot.pos = player.position + track.side(player.s) * 2.2 + Vector3(0, 0.95, 0); await _wait(0.2); _key(KEY_F, true); await _wait(0.1); _key(KEY_F, false); var t1 := 0.0; while player.foot.on() and t1 < 6.0: await get_tree().physics_frame; t1 += 1 / 60.0
			print("FOOT F beside the rickshaw: riding after %.1f s" % t1); await _wait(1.0); print("FOOT camera is %.1f m behind the rickshaw again, away %.1f" % [cam.global_position.distance_to(player.global_position), away])
	var least := 999; var most := 0; var faults := 0; var places := {}; var forms := {}
	for i in 30:
		Potholes.scatter(self, track, things, hole_rng); var h: Array = things.filter(func(t: Dictionary) -> bool: return t.kind == "hole"); least = mini(least, h.size()); most = maxi(most, h.size()); places[snappedf(h[0].s, 0.1)] = true
		for t: Dictionary in h:
			forms["%d" % t.look] = forms.get("%d" % t.look, 0) + 1; if Potholes.on_bridge(t.s) or absf(t.lat) + t.wide > 5.6: faults += 1
			var free := 0.0; var run := 0.0; for x in range(-49, 50): run = 0.0 if h.any(func(q: Dictionary) -> bool: return absf(q.s - t.s) < q.long + 1.0 and absf(x * 0.1 - q.lat) < q.wide) else run + 0.1; free = maxf(free, run)
			if free < 2.4: faults += 1
	print("HOLES 30 races: %d to %d potholes, %d different layouts, kinds %s, faults %d" % [least, most, places.size(), str(forms), faults]); get_tree().quit()

func _shots_holes() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; hole_rng.seed = 4; new_race(); state = RACE; auto = true; hud.visible = false; set_physics_process(false); set_process(false)
	Potholes.scatter(self, track, things, hole_rng); var h: Array = things.filter(func(t: Dictionary) -> bool: return t.kind == "hole"); var i := 0; for r: Node3D in racers: r.position = track.place(700, 0)
	for f: Callable in [func(t: Dictionary) -> bool: return t.wide > 0.7 and t.long < 1.5 and t.look == 0, func(t: Dictionary) -> bool: return t.long > 2.4, func(t: Dictionary) -> bool: return t.look == 2, func(t: Dictionary) -> bool: return t.look == 3, func(t: Dictionary) -> bool: return t.wide > t.long * 1.6, func(t: Dictionary) -> bool: return t.look == 4]:
		var l: Array = h.filter(f); if l.is_empty(): print("none for ", i); i += 1; continue
		var t: Dictionary = l[0]; cam.fov = 60; cam.global_position = track.place(t.s - 3.4 - t.long, clampf(t.lat * 0.8, -4, 4)) + Vector3(0, 1.9, 0); cam.look_at(t.node.position); await get_tree().create_timer(0.3).timeout; await _shot("hole%d" % i); i += 1
	hud.visible = true; set_physics_process(true); set_process(true); var big: Array = h.filter(func(t: Dictionary) -> bool: return t.long > 2.2 and t.s > 900)
	_put(big[0].s - 40.0, 0.0, 15.0); chase.reset(player.yaw, 15.0); await get_tree().create_timer(1.1).timeout; await _shot("hole_ride")
	_put(1000.0, -2.0, 15.0); auto = false; chase.reset(player.yaw, 15.0); await get_tree().create_timer(0.3).timeout; player.by_hand = true; player.fall(1.0, 16.0); await get_tree().create_timer(2.6).timeout; await _shot("foot_view")
	_key(KEY_S, true); await get_tree().create_timer(0.5).timeout; var y0 := look_yaw; var e := InputEventMouseMotion.new(); e.relative = Vector2(300, 40); _input(e); print("MOUSE captured %s, view turned %.0f degrees" % [Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, rad_to_deg(absf(wrapf(look_yaw - y0, -PI, PI)))]); await get_tree().create_timer(0.3).timeout; await _shot("foot_turned"); _key(KEY_S, false)
	player.foot.pos = player.position + track.side(player.s) * 2.2 + Vector3(0, 0.95, 0); await get_tree().create_timer(0.2).timeout; await _shot("foot_near"); _key(KEY_F, true); await get_tree().process_frame; await get_tree().physics_frame; await get_tree().physics_frame; _key(KEY_F, false); await get_tree().create_timer(3.0).timeout; await _shot("foot_after"); print("MOUSE free again %s, riding %s" % [Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, not player.foot.on()]); get_tree().quit()

## Crash and recovery: how far he flies, how long it takes, nothing below the road, nobody stuck, also at bad places
func _test_crash() -> void:
	await get_tree().process_frame; new_race(); state = MENU; set_physics_process(false); for r: Node3D in racers: r.position = track.place(1800, 0)
	var worst := 0.0; var none := {steer = 0.0, throttle = 0.0, brake = 0.0, drift = false, sprint = false, hit = false}; var run := none.duplicate(); run.throttle = 1.0; var longest := 0.0; var deep := 0.0; var far_out := 0.0
	for e: Array in [["slow", 900.0, 0.0, 8.0], ["middle", 900.0, 1.0, 15.0], ["fast", 900.0, -2.0, 24.0], ["head on", 900.0, 2.6, 30.0], ["bridge", 2250.0, 4.0, 24.0], ["bridge end", 2168.0, 4.5, 24.0], ["footpath", 300.0, -6.5, 20.0], ["second road", 130.0, 10.5, 24.0], ["end of second road", 236.0, 8.0, 24.0], ["strip", 40.0, 6.9, 20.0], ["finish line", 2655.0, 0.0, 24.0], ["bend", 545.0, 3.0, 24.0]]:
		for inp: Dictionary in [run, none]:
			_put(e[1], e[2], minf(e[3], 22.0)); player.crash = 0; player.fall(1.0 if e[2] > 0 else -1.0, e[3]); var time := 0.0
			while player.crash > 0 and time < 12.0:
				player.tick(1 / 60.0, inp); time += 1 / 60.0
				if player.foot.on(): deep = minf(deep, player.foot._lowest() + player.foot.pos.y - player.foot.ground.y); var bd: Vector2 = track.bounds(player.foot.s, player.foot.lat); far_out = maxf(far_out, maxf(player.foot.lat - bd.y, bd.x - player.foot.lat))
			var bd: Vector2 = track.bounds(player.s, player.lat); var good: bool = player.crash <= 0 and time < 9.05 and player.lat > bd.x and player.lat < bd.y and not player.rig.top_level; longest = maxf(longest, time)
			print("CRASH %-18s %s: thrown %.1f m, back on after %.1f s, side %.1f %s" % [e[0], "running" if inp == run else "no keys", player.foot.thrown, time, player.lat, "ok" if good else "FAULT"])
	print("CRASH deepest body part %.0f mm, outside the road edge %.2f m, longest %.1f s" % [deep * 1000, far_out, longest]); var seat: Array = _bones_of(player); player._pose(0.0); print("CRASH hands back on the bar: %.1f cm off" % (seat[1].distance_to(_bones_of(player)[1]) * 100)); get_tree().quit()

func _shots_crash() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race(); state = RACE; auto = true
	for r: Node3D in racers: if r != player: _far(r)
	for e: Array in [["a", 20.0, 0.0], ["b", 11.0, 0.0]]:
		_put(860.0, -1.0, 18.0); chase.reset(player.yaw, 18.0); away = 0.0; await get_tree().create_timer(0.3).timeout; player.fall(1.0, e[1]); var t0 := 0.0; var i := 0
		for w: float in [0.22, 0.6, 1.0, 1.75, 2.6, 0.0, 0.0]:
			if w > 0: await get_tree().create_timer(w - t0).timeout; t0 = w
			else:
				var want: int = 6 if i == 5 else 7; while player.foot.on() and player.foot.state < want: await get_tree().physics_frame
				if i == 5: await get_tree().create_timer(0.45).timeout
			await _shot("crash_%s%d" % [e[0], i]); i += 1
		while player.crash > 0: await get_tree().physics_frame
	get_tree().quit()

func _far(r: Node3D) -> void: r.position = track.place(1500, 0); r.idx = -1; r.finished = true

## Pedestrians: strolling, looking, hit, lying, scolding
func _shots_people() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race(); state = RACE; auto = true; hud.visible = false
	for r: Node3D in racers: if r != player: r.position = track.place(900, 0); r.idx = -1; r.finished = true
	_put(200.0, -6.2, 12.0); set_process(false); await get_tree().create_timer(0.3).timeout
	var ped: Dictionary = walkers.active.filter(func(q: Dictionary) -> bool: return q.lat < -5 and walkers.gap(q.s, player.s) > 6)[0]
	for e: Array in [["people_walk", 12.0, 0.05], ["people_hit", 1.2, 0.22], ["people_lie", -1.0, 1.2], ["people_scold", -1.0, 2.6]]:
		if e[0] == "people_hit": _put(ped.s - 1.3, ped.lat, 16.0)
		await get_tree().create_timer(e[2]).timeout
		if e[0] == "people_hit": player.position = track.place(ped.s + 9.0, -3.0); player.idx = -1; player.vel = Vector3.ZERO; set_meta("hold", true)
		var f: Vector3 = track.dir(ped.s); cam.global_position = ped.pos - f * 4.6 + track.side(ped.s) * 2.4 + Vector3(0, 1.7, 0); cam.look_at(ped.pos + Vector3(0, 0.8, 0) + f * 1.0); print("PED ", e[0], " state ", ped.state, " lat %.1f" % ped.lat); await _shot(e[0])
	cam.global_position = track.place(100, -6.4) + Vector3(0, 1.8, 0); cam.look_at(track.place(125, -5.5) + Vector3(0, 1, 0)); _put(108.0, -1.0, 0.0); await get_tree().create_timer(0.6).timeout; await _shot("people_street"); print("PEOPLE all %d, moving %d" % [walkers.list.size(), walkers.active.size()]); get_tree().quit()

func _put(s: float, lat: float, v: float) -> void:
	player.position = track.place(s, lat); player.idx = -1; var f: Vector2 = track.locate(player.position, -1); player.s = f.x; player.lat = f.y; player.idx = int(f.x / track.ds); var d: Vector3 = track.dir(s); player.yaw = atan2(d.x, d.z); player.vel = player.forward() * v; player.speed = v; player.crash = 0; player.safe = 0; player.reset_physics_interpolation()

## The crossings, the second road and the traffic
func _shots_road() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race(); state = RACE; auto = true
	for e: Array in [[84.0, 5.5, "road_a"], [130.0, 10.0, "road_b"], [985.0, 9.0, "road_c"], [1290.0, 8.0, "road_d"], [20.0, 1.0, "road_e"], [1700.0, 0.0, "road_f"]]:
		_jump(e[0]); player.position = track.place(e[0], e[1]); player.idx = -1; var f: Vector2 = track.locate(player.position, -1); player.s = f.x; player.lat = f.y; player.idx = int(f.x / track.ds); player.safe = 3.0; player.visible = true
		await get_tree().create_timer(0.5).timeout; print("FPS %s %d, lat %.1f" % [e[2], Engine.get_frames_per_second(), player.lat]); await _shot(e[2])
	get_tree().quit()

## Which light makes speckles? The same still picture with one light setting changed at a time
func _grain() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race(); state = DONE; order.clear(); race_level = 0
	var env: Environment = find_children("*", "WorldEnvironment", true, false)[0].environment; var sun: DirectionalLight3D = find_child("Sun", true, false); _jump(60.0); hud.visible = false; set_physics_process(false); await get_tree().create_timer(0.5).timeout; get_tree().paused = true
	for e: Array in [["base", func() -> void: pass], ["angle0", func() -> void: sun.light_angular_distance = 0.0], ["nossil", func() -> void: env.ssil_enabled = false], ["nossao", func() -> void: env.ssao_enabled = false], ["nossr", func() -> void: env.ssr_enabled = false]]:
		e[1].call()
		for k in 12: await get_tree().process_frame
		await _shot("grain_" + e[0])
	get_tree().quit()

func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0; var vp := get_viewport().get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(vp, true)
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race(); state = DONE; order.clear()
	var env: Environment = find_children("*", "WorldEnvironment", true, false)[0].environment; var sun: DirectionalLight3D = find_child("Sun", true, false); var parts := "parts" in OS.get_cmdline_user_args()
	var tests := {"all on": func(_on: bool) -> void: pass}
	if parts: tests.merge({"no screen": func(on: bool) -> void: hud.race_ui.visible = on, "no map": func(on: bool) -> void: hud.map.visible = on, "no bounce": func(on: bool) -> void: env.ssil_enabled = on, "shadow 4096": func(on: bool) -> void: RenderingServer.directional_shadow_atlas_set_size(8192 if on else 4096, true), "soft 2": func(on: bool) -> void: RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if on else RenderingServer.SHADOW_QUALITY_SOFT_LOW), "no ssr": func(on: bool) -> void: env.ssr_enabled = on, "no ssao": func(on: bool) -> void: env.ssao_enabled = on, "no shadow": func(on: bool) -> void: sun.shadow_enabled = on, "no glow": func(on: bool) -> void: env.glow_enabled = on, "no msaa": func(on: bool) -> void: get_viewport().msaa_3d = Viewport.MSAA_2X if on else Viewport.MSAA_DISABLED, "half size": func(on: bool) -> void: get_viewport().scaling_3d_scale = 1.0 if on else 0.5})
	for e: Array in VIEWS:
		if parts and e[1] not in ["street", "west", "home"]: continue
		for nm: String in tests:
			_jump(e[0]); set_physics_process(false); tests[nm].call(false); await get_tree().create_timer(0.35).timeout; var t0 := Time.get_ticks_usec(); var c := 0.0; var g := 0.0; var n := 0
			while Time.get_ticks_usec() - t0 < 900000: await get_tree().process_frame; n += 1; c += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(); g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			print("BENCH %-10s %-10s fps %4d   cpu %.1f ms   gpu %.1f ms   draws %d   tris %dk" % [e[1], nm, n / 0.9, c / n, g / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]); tests[nm].call(true)
		if not parts and e[1] == "home": _key(KEY_R, true); await _frames(4); await _shot("view_rear"); _key(KEY_R, false); await _frames(4)
		if not parts: hud.fps.visible = false; await _shot("view_" + e[1])
		set_physics_process(true)
	get_tree().quit()

## Tyres on the ground, no falls from touching, hitting, rivals, slipstream, near miss, bell and start
func _beside(q: Node3D, side: float, gap := 1.8) -> void:
	for r: Node3D in racers: if r != player and r != q: r.position = track.place(player.s + 300, 0); r.idx = -1; var g: Vector2 = track.locate(r.position, -1); r.s = g.x; r.lat = g.y; r.idx = int(g.x / track.ds)
	q.position = track.place(player.s, player.lat + side * gap); q.s = player.s; q.lat = player.lat + side * gap; q.idx = player.idx; q.yaw = player.yaw; q.vel = player.vel; q.crash = 0; q.safe = 0; q.progress = player.progress

func _verts() -> Array:
	var out := []
	for mi: MeshInstance3D in player.model.get_child(0).find_children("*", "MeshInstance3D", true, false):
		var seen := {}
		for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: seen[v.snapped(Vector3.ONE * 0.04)] = v
		out.append([mi, seen.values(), String(mi.name).contains("Wheel")])
	return out

func _lowest(vs: Array) -> Array:                              # deepest point of everything, highest gap under a wheel
	var low := INF; var gap := -INF
	for e: Array in vs:
		var x: Transform3D = e[0].global_transform; var mine := INF
		for v: Vector3 in e[1]: var p := x * v; var o := p - player.position; var h: float = p.y - track.height(player.s + o.dot(track.dir(player.s)), player.lat + o.dot(track.side(player.s))); mine = minf(mine, h)
		low = minf(low, mine); if e[2]: gap = maxf(gap, mine)
	return [low, gap]

func _bones_of(r: Node3D) -> Array:
	var x: Transform3D = r.model.global_transform.affine_inverse() * r.skeleton.global_transform; return ["head", "hand_l", "hand_r"].map(func(n: String) -> Vector3: return x * r.skeleton.get_bone_global_pose(r.skeleton.find_bone(n)).origin)

func _test_fight() -> void:
	seed(5); await get_tree().process_frame; new_race(); state = MENU; set_physics_process(false); var vs := _verts(); var low := INF; var gap := 0.0; var none := {steer = 0.0, throttle = 1.0, brake = 0.0, drift = false, sprint = false}
	for k in 60:                                               # riding: all round the lap, on the road, the kerb and the footpath, leaning
		var s0: float = k * track.length / 60.0; player.s = s0; player.lat = [-4.9, -2.0, 0.0, 3.0, 4.9, 5.4][k % 6]; player.position = track.place(s0, player.lat); var d: Vector3 = track.dir(s0); player.yaw = atan2(d.x, d.z) + [0.0, 0.3, -0.3][k % 3]; player.steer = [0.0, 1.0, -1.0][k % 3]; player.speed = 17.0; player._pose(1.0); var m := _lowest(vs); low = minf(low, m[0]); gap = maxf(gap, m[1])
	print("TYRES riding: deepest point %.0f mm, highest wheel %.0f mm above the ground" % [low * 1000, gap * 1000]); low = INF; var high := 0.0
	player.steer = 0; player.lean = 0; player.speed = 0; player.s = 900.0; player.lat = 1.0; player.position = track.place(900.0, 1.0)
	for sd: float in [-1.0, 1.0]:
		for k in 60: player.crash_side = sd; player.tip_t = k / 30.0; player._pose(0.0); var m := _lowest(vs); low = minf(low, m[0]); high = maxf(high, m[0])
	print("TYRES tipping over: deepest point %.0f mm, floating at most %.0f mm, lies at %.0f degrees" % [low * 1000, high * 1000, rad_to_deg(player._rest)])
	low = INF
	for r: Node3D in racers:
		r.steer = 0; r.lean = 0; r.speed = 0; r.jolt = 0; r.s = 900.0; r.lat = 1.0; r.position = track.place(900.0, 1.0)
		for k in 120: r.crash_side = 1.0 if k % 2 else -1.0; r.tip_t = (k / 2) / 30.0; r._pose(0.0); for nm: String in r.FLESH: var p: Vector3 = r.skeleton.global_transform * r.skeleton.get_bone_global_pose(r.skeleton.find_bone(nm)).origin; low = minf(low, p.y - r.position.y)
		r.tip_t = 0
	print("RIDER tipping over: lowest joint of any racer %.0f mm above the road" % (low * 1000)); player.crash = 0
	set_physics_process(true); auto = true; state = RACE
	for r: Node3D in racers: r.crashes = 0
	for v: float in [6.0, 12.0, 20.0, 28.0]:                    # ramming: from behind, from the side and head on
		for e: Array in [[-4.0, 0.2, 0.0], [0.0, 2.6, 0.9], [4.0, 0.3, PI]]:
			set_physics_process(false); player.lat = 0; player.s = 900; player.position = track.place(900, 0); player.idx = int(900 / track.ds); player.vel = Vector3.ZERO; var q: Node3D = racers[1]; _beside(q, 1.0, 0.0); var d: Vector3 = track.dir(900); player.yaw = atan2(d.x, d.z); q.position = track.place(900 + e[0], e[1]); q.yaw = player.yaw + e[2]; q.vel = q.forward() * v
			for i in 40: _bumps(); q.position += q.vel / 60.0; player.position += player.vel / 60.0
	print("TOUCH 12 hard collisions between rickshaws, falls: %d" % (player.crashes + racers[1].crashes))
	for e: Array in [["fist", 8.0], ["stick", 11.0]]:              # the body jerks away, the hands stay on the grips
		var worst := 0.0; var head := 0.0; var rest_at := 0.0
		set_physics_process(false)
		for r: Node3D in racers:
			r.crash = 0; r.swing = -1.0; r.speed = 0; r.steer = 0; r.jolt = 0; r.jolt_v = 0; r._pose(0.0); var p0: Array = _bones_of(r); r.jerk(1.0, e[1])
			for i in 60: r._pose(1 / 60.0); var p1: Array = _bones_of(r); head = maxf(head, p1[0].distance_to(p0[0])); worst = maxf(worst, maxf(p1[1].distance_to(p0[1]), p1[2].distance_to(p0[2]))); rest_at = maxf(rest_at, absf(r.jolt)) if i > 50 else 0.0
		print("JERK %s: head moves %.0f cm, hands leave the grips by at most %.1f cm, after 1 s %.3f" % [e[0], head * 100, worst * 100, rest_at])
	# player hits with the real key
	set_physics_process(true); auto = false; new_race(); while state != RACE: await get_tree().physics_frame
	for e: Array in [[0, -1.0], [4, 1.0]]:
		_jump(560); player.stick = e[0]; var q: Node3D = racers[3]; var d0: int = q.crashes; var n := 0; q.balance = 1.0; _key(KEY_W, true)
		while q.crashes == d0 and n < 8: _beside(q, e[1]); q.cool = 9; _key(KEY_F, true); await _wait(0.06); _key(KEY_F, false); await _wait(0.6); n += 1
		print("HIT %s: Aryan down after %d hits, knocked down by you %d, stamina %.2f" % ["with stick" if e[0] else "with fist", n, player.downs, player.stamina])
	_beside(racers[3], 1.0, 4.0); var b0: float = racers[3].balance; await _wait(0.5); _key(KEY_F, true); await _wait(0.05); _key(KEY_F, false); await _wait(0.5); print("HIT out of reach does nothing: ", racers[3].balance >= b0); print("SHOUTS Aryan cried out %d times" % int(racers[3].get_meta("cries", 0)))
	for i in [1, 2, 3, 4]:                                      # who hits first?
		_jump(560); player.crash = 0; player.balance = 1; player.downs = 0; var c0: int = player.crashes; var dn: int = racers[i].downs; var n := 0; var last := 1.0; var q: Node3D = racers[i]; q.cool = 0; q.grudge_time = 0; player.stick = 0
		for f in 600:
			if f % 20 == 0: _beside(q, -1.0)
			await get_tree().physics_frame
			if player.balance < last - 0.05: n += 1
			last = player.balance
		print("RIVAL %s beside you for 10 s: %d hits on you, knocked you down %d times, falls for other reasons %d" % [q.title, n + q.downs - dn, q.downs - dn, player.crashes - c0 - q.downs + dn])
	_key(KEY_W, false); state = MENU; await get_tree().physics_frame
	# slipstream: the same ride alone and behind somebody
	set_physics_process(false); var way := []
	for tail: bool in [false, true]:
		player.s = 900; player.lat = 0; player.idx = int(900 / track.ds); player.position = track.place(900, 0); var d: Vector3 = track.dir(900); player.yaw = atan2(d.x, d.z); player.vel = player.forward() * 17; player.boost = 0; player.draft = 0; player.tow = 0; player.crash = 0; player.swing = -1; var p0: float = player.progress; cars.reset(); for c: Dictionary in cars.list: c.lat = 99.0
		for i in 180:
			var q: Node3D = racers[1]; q.crash = 0; q.s = fposmod(player.s + (6.0 if tail else 90.0), track.length); q.lat = player.lat; Fight.step(1 / 60.0, [player, q], cars); player.tick(1 / 60.0, none)
		way.append(player.progress - p0)
	print("SLIPSTREAM 3 s alone %.1f m, behind somebody %.1f m" % way)
	cars.reset(); var c: Dictionary = cars.list[2]; var got := []
	for lat_gap: float in [0.4, 1.4]:                           # passing close and passing wide
		player.touched = 0; player.safe = 0; player.crash = 0; player.s = c.s - 5; cars._near[player] = [c]; player.speed = 17; player.lat = c.lat - signf(c.lat) * (c.wide * 0.5 + 0.68 + lat_gap); var yes := 0
		for i in 60: player.s = c.s - 5 + i * 0.2; yes += int(cars.near_miss(player))
		got.append(yes)
	print("NEAR MISS close %d, wide %d (must be 1 and 0)" % got)
	cars.reset(); var l0: float = absf(c.lat); player.s = c.s - 25; player.position = track.place(player.s, 0); cars.bell(player)
	for i in 90: cars.tick(1 / 60.0, [player], [])
	print("BELL the car moved %.2f m to the edge, its side is %.2f m inside the road" % [absf(c.lat) - l0, track.half_width - absf(c.lat) - c.wide * 0.5]); set_physics_process(true)
	for e: Array in [["held from the beginning", 3.5], ["0.3 s before GO", 1.3], ["0.1 s after GO", 0.9], ["late", -1.0]]:
		new_race(); player.boost = 0
		while state == COUNT and count > e[1]: await get_tree().physics_frame
		if e[1] < 0: await _wait(0.6)
		elif e[1] < 1: await _wait(0.1)
		_key(KEY_W, true); while state != RACE or clock < 0.3: await get_tree().physics_frame
		print("START %s: boost %.1f, slipping %s" % [e[0], player.boost, player.slip > 0]); _key(KEY_W, false); await _frames(2)
	get_tree().quit()

func _shots_fight() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2).timeout; new_race()
	while state != RACE: await get_tree().process_frame
	auto = true; _jump(560); await get_tree().create_timer(0.8).timeout; auto = false
	for e: Array in [["punch", 0, -1.0], ["stick", 4, 1.0]]:
		_beside(racers[1], e[2]); player.stick = e[1]; player.cool = 0; player.swing = -1; racers[1].cool = 9; Fight.swing(player, racers); while player.swing < 0.14: await get_tree().process_frame
		await _shot("fight_" + e[0])
		set_process(false); rush.visible = false; hud.visible = false; get_tree().paused = true; cam.position = player.global_position + player.forward() * 3.8 + Vector3(0, 1.9, 0) - track.side(player.s) * e[2] * 1.6; cam.look_at((player.global_position + racers[1].global_position) * 0.5 + Vector3(0, 1.0, 0)); cam.fov = 60; await get_tree().create_timer(0.2).timeout; await _shot("fight_%s_front" % e[0]); get_tree().paused = false; hud.visible = true; set_process(true); await get_tree().create_timer(0.8).timeout
	_beside(racers[1], -1.0, 3.0); racers[1].fall(1.0); state = MENU; set_process(false); hud.visible = false; rush.visible = false
	for r: Node3D in racers: r.visible = r == racers[1]
	var q: Node3D = racers[1]; q.position = track.place(q.s, 0); q.lat = 0; q.vel = Vector3.ZERO; q.speed = 0; cam.fov = 48
	for k in 6: q.tip_t = [0.2, 0.36, 0.5, 1.0, 1.6, 1.8][k]; q._pose(0.0); q.reset_physics_interpolation(); cam.position = q.position - q.forward() * 4.6 + Vector3(0, 1.0, 0) + track.side(q.s) * 0.4; cam.look_at(q.position + Vector3(0, 0.7, 0)); await get_tree().create_timer(0.15).timeout; await _shot("tip%d" % k)
	get_tree().quit()

## Works through the menu with real key, gamepad and mouse events, and checks that nothing is left behind after going back and forth
func _pad(b: JoyButton, on: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = on; Input.parse_input_event(e); Input.flush_buffered_events()
func _tap(k: Key) -> void: _key(k, true); await _frames(2); _key(k, false); await _frames(2)
func _press(b: JoyButton) -> void: _pad(b, true); await _frames(2); _pad(b, false); await _frames(2)
func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame
func _ok(what: String, good: bool) -> void: print("MENU %s  %s" % ["ok  " if good else "FAIL", what])
func _low() -> float:
	var low := -99.0
	for c: Control in menu.page.find_children("*", "Control", true, false): low = maxf(low, c.get_global_rect().end.y - menu.page.get_global_rect().end.y)
	return low
func _focused() -> Control: return get_viewport().gui_get_focus_owner()

func _test_menu() -> void:
	settings.path = "user://test_settings.cfg"; await _frames(20); _ok("opens with RACE selected", menu.is_open() and _focused() == menu.rail.race)
	await _tap(KEY_DOWN); await _tap(KEY_DOWN); await _tap(KEY_DOWN); _ok("arrow keys reach GARAGE", _focused() == menu.rail.garage)
	await _tap(KEY_ENTER); _ok("Enter opens the garage", menu.page_name == "garage"); await _tap(KEY_RIGHT); await _tap(KEY_RIGHT); await _tap(KEY_RIGHT); await _tap(KEY_ENTER)
	_ok("colour 3 chosen and on the rickshaw", settings.values.hue == 3 and is_equal_approx(player.skins.M_Rickshaw[0].get_shader_parameter("hue"), 0.36)); await _tap(KEY_ESCAPE); _ok("Esc goes back to the button", menu.page_name == "" and _focused() == menu.rail.garage)
	await _press(JOY_BUTTON_DPAD_DOWN); await _press(JOY_BUTTON_DPAD_DOWN); await _press(JOY_BUTTON_A); _ok("gamepad opens the settings", menu.page_name == "settings"); await _press(JOY_BUTTON_B); _ok("gamepad B goes back", menu.page_name == "")
	var b: Button = menu.rail.track
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = on; e.position = get_viewport().get_screen_transform() * b.get_global_rect().get_center(); e.global_position = e.position; Input.parse_input_event(e); await _frames(2)
	_ok("mouse click opens the track page", menu.page_name == "track"); menu.show_page("settings"); await _frames(2)
	for t: String in ["Picture", "Controls", "Credits", "Sound"]:
		menu.page.find_child("Tab_" + t, true, false).pressed.emit(); await _frames(2); _ok("tab %s fits its panel (%.0f)" % [t, _low()], menu.tab == t and _low() <= 0.5)
	menu.page.find_child("music", true, false).value = 0.5; _ok("music slider moves the sound level", absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) + 6.0) < 0.1); await _tap(KEY_MINUS); _ok("minus key moves the slider too", is_equal_approx(menu.page.find_child("master", true, false).value, 0.7))
	menu.tab = "Controls"; menu._refresh(); await _frames(2); menu.page.find_child("bell", true, false).pressed.emit(); await _tap(KEY_N); _ok("bell moved to N", settings.keys.bell == KEY_N and InputMap.action_has_event("bell", _ev(KEY_N)) and not InputMap.action_has_event("bell", _ev(KEY_B)))
	menu.page.find_child("horn", true, false).pressed.emit(); await _tap(KEY_N); _ok("a taken key is swapped", settings.keys.horn == KEY_N and settings.keys.bell == KEY_H); menu.page.find_child("horn", true, false).pressed.emit(); var was: bool = settings.values.music_on; await _tap(KEY_M); _ok("M is refused and music stays", settings.keys.horn == KEY_N and settings.values.music_on == was)
	settings.put("quality", 0); var st := preload("res://scripts/settings.gd").new(); st.path = settings.path; st.setup(self, true); _ok("choices come back after a restart", st.values.hue == 3 and st.values.quality == 0 and is_equal_approx(st.values.music, 0.5) and st.keys.horn == KEY_N)
	_ok("fast quality is on", get_viewport().scaling_3d_scale < 0.8); settings.put("quality", 2); settings.reset_keys(); var steer: bool = InputMap.action_has_event("left", _ev(KEY_LEFT)); _ok("keys reset, arrows still steer", settings.keys.bell == KEY_B and steer)
	# into the race and back, three times
	menu.back(); await _frames(2); var before := {}; var top_jump := 0.0
	for k in 3:
		menu.rail.race.pressed.emit(); menu.rail.race.pressed.emit()
		while state != COUNT: await get_tree().process_frame
		await _frames(3); var last := cam.global_position
		for i in 100: await get_tree().process_frame; top_jump = maxf(top_jump, cam.global_position.distance_to(last)); last = cam.global_position
		while state != RACE: await get_tree().process_frame
		_key(KEY_W, true); await _wait(1.5); _key(KEY_W, false); await _tap(KEY_ESCAPE); var p1: bool = get_tree().paused; hud.box.get_child(3).pressed.emit(); await _frames(2); var p2: bool = menu.page_name == "settings"; await _tap(KEY_ESCAPE); var p3: bool = hud.panel.visible and get_tree().paused and not menu.is_open(); await _tap(KEY_ESCAPE); var p4: bool = not get_tree().paused
		if k == 0: _ok("pause, settings on top, back to pause, Esc rides on (%s %s %s %s)" % [p1, p2, p3, p4], p1 and p2 and p3 and p4)
		await _tap(KEY_ESCAPE); hud.box.get_child(4).pressed.emit(); await _wait(1.5)
		var now := {"nodes": get_tree().get_node_count() - things.filter(func(t: Dictionary) -> bool: return t.kind == "hole").size() - find_children("*", "AudioStreamPlayer", true, false).size() - find_children("*", "AudioStreamPlayer3D", true, false).size(), "ticks": get_tree().get_processed_tweens().size(), "listeners": settings.changed.get_connections().size() + menu.race.get_connections().size() + hud.go_menu.get_connections().size()}
		if k == 0: before = now
		else: _ok("round trip %d leaves nothing behind %s %s" % [k + 1, before, now], now == before)
	_ok("menu is quiet: riding sounds off", loops.ride.volume_db <= -59 and loops.wind.volume_db <= -59 and not get_tree().paused and state == MENU); _ok("camera flight is smooth, biggest step %.2f m" % top_jump, top_jump < 0.6)
	# a whole championship, computer at the wheel
	auto = true; menu.show_page("cup"); await _frames(2); menu.page.find_child("Start_cup", true, false).pressed.emit(); while state != COUNT: await get_tree().process_frame
	for n in 3:
		while state != RACE: await get_tree().process_frame
		var sk: float = racers[1].skill
		for i in 5: racers[i].progress += track.length - 60.0 - i
		while state != DONE: await get_tree().process_frame
		while not hud.panel.visible: await get_tree().process_frame
		print("MENU ok    cup round %d: Signature's speed %.3f, saved points %s, title %s" % [n + 1, sk, settings.values.cup_points, hud.box.get_child(0).text]); _button_named("Next round" if n < 2 else "Main menu"); await _frames(3)
	_ok("championship ends in the menu, best place %d" % settings.values.cup_best, menu.is_open() and settings.values.cup_round == 0 and settings.values.cup_best in [1, 2, 3, 4, 5]); _ok("automatic rides set no best time", settings.values.best == 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path)); get_tree().quit()

func _button_named(t: String) -> void:
	for c: Node in hud.box.get_children():
		if c is Button and c.text == t: c.pressed.emit(); return
func _ev(k: Key) -> InputEventKey: var e := InputEventKey.new(); e.physical_keycode = k; return e

func _shots_menu() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(2.5).timeout; print("FPS menu %d" % Engine.get_frames_per_second()); await _shot("menu0")
	for p: String in ["garage", "track", "cup"]: menu.show_page(p); await get_tree().create_timer(1.0).timeout; await _shot("menu_" + p)
	for t: String in ["Sound", "Picture", "Controls"]: menu.tab = t; menu.show_page("settings"); await get_tree().create_timer(0.6).timeout; await _shot("menu_" + t)
	menu.back(); showcase.angle = 2.4; settings.put("hue", 5); _paint_player(); await get_tree().create_timer(1.5).timeout; await _shot("menu1"); menu.rail.race.pressed.emit(); var t0 := Time.get_ticks_msec()
	for i in 6:
		while Time.get_ticks_msec() - t0 < 300 + i * 330: await get_tree().process_frame
		await _shot("fly%d" % i)
	while state != RACE: await get_tree().process_frame
	_pause(); await get_tree().create_timer(0.4).timeout; await _shot("menu_pause"); get_tree().quit()

func _shots_new() -> void:                                       # the five racers from the front, and every new vehicle on the road
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); await get_tree().create_timer(1.5).timeout; new_race(); state = MENU; hud.visible = false; rush.visible = false; set_process(false)
	for i in 5:
		var r: Node3D = racers[i]; r.s = 25.0; r.position = track.place(25.0, [0.0, -1.7, 1.7, 3.4, -3.4][i]); var d: Vector3 = track.dir(25.0); r.yaw = atan2(d.x, d.z) + PI; r.speed = 0; r.vel = Vector3.ZERO; r._pose(0.0); r.reset_physics_interpolation()
	var f: Vector3 = track.dir(25.0); cam.fov = 48; cam.position = track.place(25.0, 0) - f * 7.2 + Vector3(0, 1.9, 0); cam.look_at(track.place(25.0, 0) + Vector3(0, 0.95, 0)); await get_tree().create_timer(0.4).timeout; await _shot("line_up")
	for i in 5: var p: Vector3 = racers[i].head_position(); cam.fov = 34; cam.position = p - f * 1.9 + track.side(25.0) * 0.6 + Vector3(0, 0.12, 0); cam.look_at(p + Vector3(0, -0.03, 0)); await get_tree().create_timer(0.25).timeout; await _shot("face%d" % i)
	for r: Node3D in racers: r.visible = false
	var x := 0.0
	for nm: String in ["CNG_near", "Pickup_near", "Bus_Red_near", "Bus_Blue_near"]:
		var mi := MeshInstance3D.new(); mi.mesh = Nature.mesh(nm); add_child(mi); x += 6.0 if nm.begins_with("Bus") else 3.0; mi.position = track.place(1000.0 + x, -1.5 if int(x) % 2 else 1.5); mi.rotation.y = atan2(track.dir(1000.0).x, track.dir(1000.0).z); x += 6.0 if nm.begins_with("Bus") else 2.0
	var g: Vector3 = track.dir(1000.0); var sd: Vector3 = track.side(1000.0); cam.fov = 55
	for e: Array in [["veh_a", -5.0, 4.0, 5.0], ["veh_b", 12.0, -4.5, 2.0], ["veh_c", 36.0, 4.5, 24.0], ["veh_d", 9.0, 4.5, 22.0]]: cam.position = track.place(1000.0, 0) + g * e[1] + sd * e[2] + Vector3(0, 1.9, 0); cam.look_at(track.place(1000.0, 0) + g * e[3] + Vector3(0, 1.0, 0)); await get_tree().create_timer(0.3).timeout; await _shot(e[0])
	get_tree().quit()

func _shots_cars() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); set_meta("dir", dir); hud.fps.visible = true
	await get_tree().create_timer(2).timeout; new_race()
	while state != RACE: await get_tree().process_frame
	for i in 4:
		var c: Dictionary = cars.list[[0, 3, 9, 14][i]]; _jump(c.s - 20.0); await get_tree().create_timer(1.1).timeout; print("FPS car%d %d" % [i, Engine.get_frames_per_second()]); await _shot("car%d" % i)
	hud.visible = false; rush.visible = false; set_process(false); cam.fov = 50
	for i in 6:
		var c: Dictionary = cars.list[[0, 2, 3, 4, 5, 6][i]]; state = MENU; player.position = track.place(c.s + 60, 0); var f: Vector3 = track.dir(c.s) * (1 if i % 2 else -1); cam.position = c.n.position + f * 5.2 - track.side(c.s) * signf(c.lat) * 3.0 + Vector3(0, 1.5, 0); cam.look_at(c.n.position + Vector3(0, 0.6, 0)); await get_tree().create_timer(0.3).timeout; await _shot("close%d" % i)
	for e: Array in [["parked0", 20.0], ["parked1", 90.0], ["parked2", -60.0], ["parked3", 130.0]]: cam.fov = 62; cam.position = track.place(e[1], 5.0) + Vector3(0, 1.9, 0); cam.look_at(track.place(e[1] + 22.0, 13.0) + Vector3(0, 0.5, 0)); await get_tree().create_timer(0.3).timeout; await _shot(e[0])
	get_tree().quit()

func _key(k: Key, on: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e); Input.flush_buffered_events()

func _wait(sec: float) -> void:
	for i in int(sec * 60): await get_tree().physics_frame

func _jump(at: float) -> void:
	for i in 5:
		var r: Node3D = racers[i]; r.crash = 0; r.idx = -1; r.position = track.place(at + [0.0, 9.0, 13.0, -7.0, 20.0][i], [0.4, -1.6, 1.7, 1.5, -0.4][i]); var f: Vector2 = track.locate(r.position, -1); r.s = f.x; r.lat = f.y; r.idx = int(f.x / track.ds); r.progress = f.x
		var d: Vector3 = track.dir(r.s); r.yaw = atan2(d.x, d.z); r.speed = 13; r.vel = r.forward() * 13; r.reset_physics_interpolation()
	chase.reset(player.yaw, player.speed)

func _shots() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("game_pictures"); DirAccess.make_dir_recursive_absolute(dir); set_meta("dir", dir); hud.fps.visible = true
	await get_tree().create_timer(3).timeout; await _shot("menu")
	new_race(); await get_tree().create_timer(2.2).timeout; await _shot("grid")
	while clock < 3: await get_tree().process_frame
	for e: Array in [[60, "street", false], [330, "driver", true], [500, "flyover", false], [625, "modhubag", false], [1100, "west", false], [1500, "park", false], [2075, "flyover2", false], [2225, "midbridge", false], [2380, "eastend", false], [2560, "home", false]]:
		_jump(e[0]); driver_view = e[2]; await get_tree().create_timer(1.3).timeout; print("FPS %s %d  draws %d  tris %dk" % [e[1], Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]); await _shot(e[1])
	set_process(false); rush.visible = false                # free camera over the lake
	for e: Array in [["lake1", 40, 60.0, 4.0], ["lake2", 1500, 45.0, 9.0], ["lake3", 2225, 7.0, 3.5]]:
		var at: Vector3 = track.centre(e[1]) + track.side(e[1]) * e[2]; var b: Vector3 = at + Vector3(0, -99, 0); var nd := INF
		for q: Dictionary in boats:
			if String(q.kind).begins_with("Lake") and q.node.position.distance_to(at) < nd: nd = q.node.position.distance_to(at); b = q.node.position
		cam.position = b + (at - b).normalized() * minf(nd, 26.0); cam.position.y = e[3] - 2.0; cam.look_at(b + Vector3(0, 0.8, 0)); cam.fov = 62; await get_tree().create_timer(0.6).timeout; await _shot(e[0])
	hud.visible = false
	for e: Array in [["fountain", life.fountain.position, 34.0, 7.0], ["swan", life.swans[0].c, 15.0, 3.2], ["swan2", life.swans[3].c, 24.0, 6.0], ["jetty", life.moored[2], 26.0, 7.0]]:
		var tc: Vector3 = track.centre(track.locate(e[1], -1).x); cam.position = e[1] + (tc - e[1]).normalized().rotated(Vector3.UP, 0.5) * e[2] + Vector3(0, e[3], 0); cam.look_at(e[1] + Vector3(0, 2.5 if e[0] == "fountain" else 0.8, 0)); cam.fov = 60; await get_tree().create_timer(0.6).timeout; await _shot(e[0])
	for e: Array in [["crowd", 24, -4.6, 1.5, 30, -8.0, 0.9], ["crowd2", 22, 5.6, 1.5, 15, 8.4, 0.7], ["shore", 1480, 9.0, 1.6, 1500, 24.0, -0.5], ["bank", 1790, 40.0, 0.6, 1800, 22.0, 0.5], ["tower", 300, -4.0, 2.2, 262, -34.0, 19.0], ["amphi", 0, 0.0, 0.0, 0, 0.0, 0.0]]:
		cam.fov = 60; player.global_position = track.place(e[1], 0)
		if e[0] == "amphi": var c := Vector3(99, 0, -950); cam.position = c + (track.centre(track.locate(c, -1).x) - c).normalized() * 30 + Vector3(0, 9, 0); cam.look_at(c)
		else: cam.position = track.centre(e[1]) + track.side(e[1]) * e[2] + Vector3(0, e[3], 0); cam.look_at(track.centre(e[4]) + track.side(e[4]) * e[5] + Vector3(0, e[6], 0))
		await get_tree().create_timer(0.7).timeout; await _shot(e[0])
	hud.visible = true; set_process(true); state = RACE; order.clear(); hud.show_race()
	for r: Node3D in racers: r.finished = false
	_jump(700); player.speed = 14; player.give_boost(1.5); await get_tree().create_timer(1.0).timeout; await _shot("boost")
	driver_view = false; _jump(1200); player.fall(1.0); await get_tree().create_timer(0.9).timeout; await _shot("crash")
	_jump(track.length - 40); while state != DONE: await get_tree().process_frame
	await get_tree().create_timer(3.4).timeout; await _shot("finish"); get_tree().quit()

func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(get_meta("dir")).path_join(nm + ".png")); print("SHOT ", nm)
