extends Node
## Online races for up to six people, no computer racers. One player hosts, the others join his address (UDP port 24565).
## Every PC rides its own rickshaw and tells the others 20 times a second. The host leads the traffic and the pedestrians.
## Hits: the PC of the one who hits decides that he hits, the PC of the one who is hit decides what it does to him.

const PORT := 24565
const VERSION := "rickshaw-2"        # raise it when the messages change: old and new games must not race together
const PLACES := 6
var mine := VERSION                  # the test pretends to be an old game
const EVERY := 0.05
const RIDERS := ["Ifty", "Signature", "Afzal", "Aryan", "Farhan", "Rakib"]
signal changed                        # the list of players or the message changed

var main: Node3D
var on := false
var hosting := false
var joining := false
var people := {}                      # peer id -> {name, rider, hue, shirt}
var rules := {traffic = true, fight = true}      # the switches of the host
var racing := false                   # host: a race is running
var hold := false                     # everybody waits until all have loaded
var slots: Array = []                 # one per racer: {rider, owner, name, hue, shirt}
var number := 0                       # of the race, so late messages of an old one are ignored
var note := ""
var goal_test := 0.0                  # tests only: a shorter race
var _loaded := {}
var _wait := 0.0
var _send := 0.0
var _slow := 0.0
var _yaws := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_came); multiplayer.peer_disconnected.connect(_went)
	multiplayer.connected_to_server.connect(func() -> void: joining = false; _patience(1); hello.rpc_id(1, mine, _me()))
	multiplayer.connection_failed.connect(func() -> void: _end("No answer from this address. Is the host in the lobby, and is the game full?"))
	multiplayer.server_disconnected.connect(func() -> void: _end(note if note.begins_with("!") else "The host closed the game."))

func my_id() -> int: return multiplayer.get_unique_id() if on else 1
func _me() -> Dictionary: var v: Dictionary = main.settings.values; return {name = v.nick, rider = v.rider, hue = v.hue, shirt = v.shirt}

static func tidy(t: String) -> String:
	var o := ""
	for c in t.strip_edges(): if c.unicode_at(0) >= 32 and c != "%" and o.length() < 12: o += c
	return o.strip_edges()

func _clean(d: Dictionary, id: int) -> Dictionary:
	var n := tidy(str(d.get("name", ""))); var h: Variant = d.get("hue", 0); var s: Variant = d.get("shirt", 0); var r: Variant = d.get("rider", 0)
	return {name = n if n != "" else "Player %d" % (people.size() + (0 if people.has(id) else 1)), rider = clampi(r if r is int else 0, 0, 5), hue = clampi(h if h is int else 0, 0, 7), shirt = clampi(s if s is int else 0, 0, 5)}

# ---------------------------------------------------------------- come and go
func host() -> bool:
	leave(); var p := ENetMultiplayerPeer.new()
	if p.create_server(PORT, PLACES - 1) != OK: note = "Could not open the game. Is it already running a second time?"; changed.emit(); return false
	multiplayer.multiplayer_peer = p; on = true; hosting = true; note = ""; people = {1: _clean(_me(), 1)}; changed.emit(); return true

func join(address: String) -> void:
	leave(); var a := address.strip_edges(); var port := PORT
	if a.count(":") == 1: port = clampi(int(a.get_slice(":", 1)), 1, 65535); a = a.get_slice(":", 0)
	if a == "": note = "Type the address that the host sees in his lobby."; changed.emit(); return
	var p := ENetMultiplayerPeer.new()
	if p.create_client(a, port) != OK: note = "This address does not work. Check it with the host."; changed.emit(); return
	multiplayer.multiplayer_peer = p; on = true; joining = true; note = "Connecting ..."; _wait = 10.0; changed.emit()

func leave() -> void:
	if on and multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null; on = false; hosting = false; joining = false; racing = false; hold = false; people = {}; slots = []; note = ""; number = 0; changed.emit()

func _end(why: String) -> void:
	leave(); note = why.trim_prefix("!"); main.online_end(note); changed.emit()

func _patience(id: int) -> void:                              # notice after some seconds when a line is dead
	var p := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id); if p: p.set_timeout(32, 8000, 20000)

func _came(id: int) -> void: if hosting: _patience(id)

func _went(id: int) -> void:
	if not hosting or not people.has(id): return
	var n: String = people[id].name; people.erase(id); _loaded[id] = true
	if racing:
		for i in slots.size(): if slots[i].owner == id: gone.rpc(i, "%s left the race" % n)
	_share()

@rpc("any_peer", "reliable")
func hello(version: String, info: Dictionary) -> void:
	if not hosting: return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION: refuse.rpc_id(id, "!You and the host have different versions of the game."); return
	people[id] = _clean(info, id); people[id].rider = _free_rider(people[id].rider, id); _share()

@rpc("authority", "reliable")
func refuse(why: String) -> void: _end(why)

func _free_rider(want: int, id: int) -> int:
	var taken := people.keys().filter(func(k: int) -> bool: return k != id).map(func(k: int) -> int: return people[k].rider)
	for i in PLACES: if (want + i) % PLACES not in taken: return (want + i) % PLACES
	return want

func _share() -> void: changed.emit(); lobby.rpc(people, rules, racing)

@rpc("authority", "reliable")
func lobby(p: Dictionary, b: Dictionary, r: bool) -> void: people = p; rules = {traffic = b.get("traffic", true) == true, fight = b.get("fight", true) == true}; racing = r; note = ""; changed.emit()

## Name, rider or colours changed on this PC
func my_look() -> void:
	if not on or joining: return
	if hosting: _change(1, _me())
	else: look.rpc_id(1, _me())

@rpc("any_peer", "reliable")
func look(info: Dictionary) -> void: if hosting: _change(multiplayer.get_remote_sender_id(), info)

func _change(id: int, info: Dictionary) -> void:
	if not people.has(id): return
	var was: int = people[id].rider; people[id] = _clean(info, id)
	if _free_rider(people[id].rider, id) != people[id].rider: people[id].rider = was          # somebody else has this rider
	_share()

func set_rule(k: String, b: bool) -> void: rules[k] = b; _share()

## [[text, address]] of this PC, the one for friends far away first
static func addresses() -> Array:
	var far := []; var near := []; var last := []
	for a: String in IP.get_local_addresses():
		var p := a.split("."); if p.size() != 4 or a.begins_with("127.") or a.begins_with("169.254."): continue
		if p[0] == "100" and int(p[1]) >= 64 and int(p[1]) < 128: far.append(["Tailscale", a])
		elif a.begins_with("192.168.56."): last.append(["Same Wi-Fi", a])                 # virtual card of VirtualBox
		elif a.begins_with("192.168.") or a.begins_with("10.") or p[0] == "172" and int(p[1]) >= 16 and int(p[1]) < 32: near.append(["Same Wi-Fi", a])
		else: near.append(["Internet", a])
	return far + near + last

func ping(id: int) -> int:                                     # milliseconds there and back
	var e := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not on or joining or e == null or id == my_id() or (not hosting and id != 1): return 0
	var p := e.get_peer(id); return int(p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if p else 0

# ---------------------------------------------------------------- start
func can_start() -> bool: return hosting and people.size() >= 2

func start() -> void:
	if not can_start(): return
	var a := []; var hues := []
	for id: int in people:                                         # one rickshaw for every person, nobody else
		var p: Dictionary = people[id]; var h: int = p.hue
		while h in hues: h = (h + 1) % 8                          # everybody a different colour
		hues.append(h); a.append({rider = p.rider, owner = id, name = p.name, hue = h, shirt = p.shirt})
	a.shuffle(); racing = true; _loaded = {}; _wait = 30.0; begin.rpc(number + 1, a, rules, randi()); _share()

@rpc("authority", "call_local", "reliable")
func begin(n: int, a: Array, how: Dictionary, holes: int) -> void:
	number = n; slots = a; rules = how; hold = true; _yaws = {}; _send = 0.0; _slow = 0.0; main.hole_seed = holes; main.online_race()

## This PC stands on the grid
func ready_to_go() -> void:
	if hosting: _loaded[1] = true
	else: loaded.rpc_id(1, number)

@rpc("any_peer", "reliable")
func loaded(n: int) -> void: if hosting and n == number: _loaded[multiplayer.get_remote_sender_id()] = true

@rpc("authority", "call_local", "reliable")
func go(n: int) -> void: if n == number: hold = false; main.hud.say("Get ready!", 1.5); main.count = 3.99 - ping(1) * 0.0005

@rpc("authority", "call_local", "reliable")
func to_lobby() -> void: racing = false; hold = false; main.online_lobby(); changed.emit()

func stop_race() -> void: if hosting: to_lobby.rpc(); _share()

@rpc("authority", "call_local", "reliable")
func gone(slot: int, text: String) -> void:                    # his rickshaw disappears, the others ride on
	if slot < 0 or slot >= slots.size(): return
	slots[slot].owner = 0; var r := racer(slot)
	if r and r != main.player: main.online_gone(r); main.hud.say(text, 2.5)

# ---------------------------------------------------------------- during the race
func racer(slot: int) -> Node3D:
	for r: Node3D in main.racers: if r.slot == slot and not r.is_queued_for_deletion(): return r
	return null

func _theirs(n: int, slot: int) -> Node3D:                    # the racer, if the sender really rides it
	if not on or n != number or slot < 0 or slot >= slots.size() or slots[slot].owner != multiplayer.get_remote_sender_id(): return null
	var r := racer(slot); return r if r and r.remote else null

func riding() -> bool: return on and not joining and main.racers.size() > 0 and main.racers[0].slot >= 0

func _process(dt: float) -> void:
	if not on: return
	if joining:
		_wait -= dt
		if _wait <= 0: _end("No answer from this address. Is the host in the lobby, and is the game full?")
	elif hosting and hold:
		_wait -= dt; var all := people.keys().all(func(id: int) -> bool: return _loaded.has(id) or not slots.any(func(s: Dictionary) -> bool: return s.owner == id))
		if all or _wait <= 0: go.rpc(number)

func tick(dt: float) -> void:                                  # from main.gd, 60 times a second
	if not riding() or hold: return
	for r: Node3D in main.racers:
		if r.remote: continue
		var y: Array = _yaws.get(r.slot, [r.yaw, 0.0]); _yaws[r.slot] = [r.yaw, lerpf(y[1], wrapf(r.yaw - y[0], -PI, PI) / dt, 0.3)]
		for h: Array in r.sent: if slots[h[0]].owner > 0: hit.rpc_id(slots[h[0]].owner, number, r.slot, h[0], h[1], h[2])
		r.sent.clear()
	_send -= dt; _slow -= dt
	if _send <= 0:
		_send += EVERY
		for r: Node3D in main.racers:
			if not r.remote: snap.rpc(number, r.slot, PackedFloat32Array([main.clock, r.position.x, r.position.z, r.vel.x, r.vel.z, r.yaw, _yaws[r.slot][1] if r.crash <= 0 else 0.0, r.steer, r.speed, r.progress, r.s, r.crash, r.crash_side, r.safe, r.boost, r.stamina, r.balance, r.drift_dir, r.stick, 1.0 if r.sprinting else 0.0, r.impact, r.tip_t, r.foot.state, r.foot.pos.x, r.foot.pos.y, r.foot.pos.z, r.foot.vel.x, r.foot.vel.y, r.foot.vel.z, r.foot.yaw, r.foot.lift]))
	if hosting and _slow <= 0:
		_slow += 0.2; _turn = (_turn + 1) % 3; var c := PackedFloat32Array(); var v := PackedFloat32Array(); var w := PackedFloat32Array()
		for q: Dictionary in main.cars.list: c.append_array([q.s, q.now])
		if _turn == 0 and rules.traffic: for q: Dictionary in main.life.all: v.append_array([q.at, q.now])
		if _turn > 0: w = main.walkers.report(24)
		traffic.rpc(number, main.clock, c, v, w)
var _turn := 0

@rpc("any_peer", "unreliable")
func snap(n: int, slot: int, a: PackedFloat32Array) -> void:
	var r := _theirs(n, slot)
	if r == null or a.size() != 31: return
	for v in a: if not is_finite(v): return
	if r.seen.is_empty() or a[0] > r.seen.t: r.seen = {t = a[0], pos = Vector3(a[1], 0, a[2]), vel = Vector3(a[3], 0, a[4]).limit_length(45.0), yaw = a[5], turn = clampf(a[6], -4, 4), steer = clampf(a[7], -1, 1), speed = a[8], progress = a[9], s = a[10], crash = clampf(a[11], 0, 40), crash_side = signf(a[12]), safe = a[13], boost = a[14], stamina = a[15], balance = clampf(a[16], 0, 1), drift_dir = a[17], stick = int(a[18]), sprinting = a[19] > 0.5, impact = clampf(a[20], 0, 40), tip = clampf(a[21], 0, 2.1), foot = clampi(int(a[22]), 0, 7), man = Vector3(a[23], a[24], a[25]), go = Vector3(a[26], a[27], a[28]).limit_length(15.0), face = a[29], lift = clampf(a[30], 0, 1)}

@rpc("authority", "unreliable")
func traffic(n: int, t: float, c: PackedFloat32Array, v: PackedFloat32Array, w: PackedFloat32Array) -> void:
	if n != number or not riding() or main.state < main.RACE: return
	var now := t + ping(1) * 0.0005; var off: float = now - main.clock      # the clock of the host counts, corrected in small steps
	main.clock += off if absf(off) > 0.6 else clampf(off, -0.01, 0.01)
	var age: float = clampf(main.clock - t, 0.0, 0.5)
	if c.size() == main.cars.list.size() * 2: main.cars.correct(c, age)
	if v.size() == main.life.all.size() * 2: main.life.correct(v, age)
	main.walkers.correct(w, age)

## Pedestrians: the host decides who stops or crosses the road, the PC of the rider decides who is hit
func person(i: int, q: Dictionary) -> void:
	if riding() and hosting: person_is.rpc(number, i, q.state, q.s, q.lat, q.way, q.t, q.yaw, q.get("goal", 0.0))

@rpc("authority", "reliable")
func person_is(n: int, i: int, st: int, s: float, lat: float, way: float, t: float, yaw: float, goal_: float) -> void:
	if n == number and riding() and i >= 0 and i < main.walkers.list.size(): main.walkers.told(i, st, s, lat, way, t, yaw, goal_)

func felled(i: int, q: Dictionary, r: Node3D) -> void: if riding(): person_hit.rpc(number, r.slot, i, q.pos, q.dir, q.vel, q.yaw)

@rpc("any_peer", "reliable")
func person_hit(n: int, slot: int, i: int, pos: Vector3, dir: Vector3, vel: Vector3, yaw: float) -> void:
	var r := _theirs(n, slot)
	if r and i >= 0 and i < main.walkers.list.size() and pos.is_finite() and dir.is_finite() and vel.is_finite(): main.walkers.hit_there(i, r, pos, dir.limit_length(1.0), vel.limit_length(12.0), yaw)

## Things that the others must hear or see: swing, punch, stick, crash
func tell(r: Node3D) -> void:
	if not riding() or r.remote: return
	for e: String in r.events:
		if e in ["swing", "crash", "punch", "stick"]: event.rpc(number, r.slot, e, r.swing_side if e == "swing" else r.hit_side, r.by.slot if e == "crash" and r.by else r.hit_by if e in ["punch", "stick"] else -1)

@rpc("any_peer", "reliable")
func event(n: int, slot: int, kind: String, side: float, by: int) -> void:
	var r := _theirs(n, slot); if r == null: return
	var other := racer(by) if by >= 0 else null
	match kind:
		"swing": r.swing = 0.0; r.struck = false; r.swing_side = signf(side); r.events.append("swing")
		"crash":
			r.by = other; r.swing = -1.0; r.balance = 1.0; r.events.append("crash")
			if other and not other.remote: other.downs += 1; other.stamina = minf(1.0, other.stamina + 0.4)
		"punch", "stick": if other == null or other.remote: r.jerk(signf(side), 11.0 if kind == "stick" else 8.0); r.events.append(kind)     # else: already seen here

@rpc("any_peer", "reliable")
func hit(n: int, by: int, slot: int, side: float, stick: bool) -> void:
	var a := _theirs(n, by); var q := racer(slot)
	if a and q and not q.remote and q.crash <= 0 and q.safe <= 0 and not q.finished and rules.fight and a.position.distance_to(q.position) < 9.0: main.Fight.take(a, q, signf(side), stick)

func took(i: int, t: Dictionary) -> void: if riding(): thing.rpc(number, i, t.back, t.fly)

@rpc("any_peer", "reliable")
func thing(n: int, i: int, back: float, fly: Vector3) -> void:
	if n != number or not riding() or i < 0 or i >= main.things.size() or not fly.is_finite(): return
	var t: Dictionary = main.things[i]; if t.kind == "pad": return
	t.on = false; t.back = clampf(back, 0, 12); t.fly = fly.limit_length(30.0); t.node.visible = fly != Vector3.ZERO

func rang(r: Node3D) -> void: if riding(): bell.rpc(number, r.slot)

@rpc("any_peer", "reliable")
func bell(n: int, slot: int) -> void: var r := _theirs(n, slot); if r: main.cars.bell(r); main.play("bell", r, -3)

func arrived(r: Node3D) -> void: if riding(): finish.rpc(number, r.slot, r.finish_time)

@rpc("any_peer", "reliable")
func finish(n: int, slot: int, t: float) -> void:
	var r := _theirs(n, slot); if r and not r.finished and is_finite(t): r.finished = true; r.finish_time = t; main.order.append(r); main.online_result()

func still_riding() -> int: return main.racers.filter(func(r: Node3D) -> bool: return r.is_player and not r.finished).size()
