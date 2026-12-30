extends Node3D
## One rickshaw with its driver. Arcade driving on the numbers from track.gd, no physics engine needed.

const CRUISE := 17.6          # m/s, about 63 km/h
const SPRINT := 22.5
const BOOST := 28.0
const RADIUS := 0.8           # body circle for bumps
const WHEEL_R := 0.36

var track: RefCounted
var title := "Racer"          # the rider: body, clothes and voice
var nick := ""                # the name on the screen
var is_player := false        # ridden by a person, here or on another PC
# online races, see net.gd
var slot := -1
var remote := false           # ridden on another PC, only shown here
var seen := {}                # the last news about him
var sent: Array = []          # own hits on racers of other PCs
var hit_side := 1.0
var hit_by := -1
var skill := 1.0              # top speed factor, computer racers only
var rubber := 0.0             # catch-up help or brake, set by main.gd
var lane := 0.0

var yaw := 0.0
var vel := Vector3.ZERO
var speed := 0.0              # forward speed
var s := 0.0                  # distance round the lap
var lat := 0.0
var progress := 0.0           # distance since the start line, negative on the grid
var idx := -1
var stamina := 1.0
var boost := 0.0
var drift := 0.0              # charge
var drift_dir := 0.0
var crash := 0.0              # seconds left lying on the road
var crash_side := 1.0
var safe := 0.0               # seconds of protection after a crash
var crashes := 0
var finished := false
var finish_time := 0.0
var steer := 0.0
var sprinting := false
# fighting and slipstream, see fight.gd
var balance := 1.0            # 0 = tips over
var hurt := 0.0
var swing := -1.0             # seconds since the arm went up, below 0 = no swing
var swing_side := 1.0
var struck := false
var cool := 0.0
var stick := 0                # hits left with the bamboo stick
var downs := 0                # racers knocked down
var by: Node3D                # who knocked this one down
var grudge: Node3D
var grudge_time := 0.0
var draft := 0.0
var tow := 0.0
var slip := 0.0               # seconds with a slipping chain after a start that was too early
var landed := false
var touched := 0.0            # seconds since a car was touched, counts down
var pole: MeshInstance3D
var shade: MeshInstance3D        # soft shade between the wheels
var events: Array[String] = []   # for sounds and messages, read and cleared by main.gd

var model: Node3D
var rig: Node3D
var tree: AnimationTree
var parts := {}
var skins := {}                  # material name -> list of paint materials
var rest := {}
var pedal := 0.0
var roll := 0.0
var lean := 0.0
var skeleton: Skeleton3D
var eyes := Vector3.ZERO         # driver camera, just in front of the face
var dust: GPUParticles3D
var jolt := 0.0                  # sideways jerk of the body after a hit, + = to the left; swings back like a spring
var jolt_v := 0.0
var voice := 1.0                 # pitch of his shouts

func setup(t: RefCounted, start: Vector3, hue: float, cloth_hue: float) -> void:
	track = t; voice = {"Ifty": 1.04, "Signature": 0.84, "Farhan": 1.0, "Afzal": 0.92, "Aryan": 1.13, "Rakib": 0.96}.get(title, 1.0)
	model = Node3D.new(); add_child(model)
	var car: Node3D = (load("res://models/Rickshaw_LOD0.glb") as PackedScene).instantiate()
	model.add_child(car); car.find_child("Rickshaw_Hood", true, false).free()          # no hood: the racer is seen from behind too
	rig = (load("res://racers/%s.glb" % title) as PackedScene).instantiate()
	model.add_child(rig)
	for nm: String in ["Rickshaw_Steering", "Rickshaw_Crank", "Rickshaw_Pedal_L", "Rickshaw_Pedal_R", "Rickshaw_Sprocket", "Rickshaw_Chain"]:
		var node: Node = car.find_child(nm, true, false)
		if node: parts[nm] = node; rest[nm] = (node as Node3D).basis
	for node: Node in car.find_children("Rickshaw_Wheel_*", "", true, false): parts[String(node.name)] = node; rest[String(node.name)] = (node as Node3D).basis
	_paint(car, "M_Rickshaw", hue); _paint(rig, "M_Driver_Cloth", cloth_hue)
	skeleton = rig.find_children("*", "Skeleton3D", true, false)[0]
	_animation(); foot = OnFoot.new(self)
	shade = MeshInstance3D.new(); var sq := PlaneMesh.new(); sq.size = Vector2(1.9, 3.1); shade.mesh = sq; var sm := StandardMaterial3D.new(); sm.albedo_texture = load("res://cars/shadow.png"); sm.albedo_color = Color(1, 1, 1, 0.75); sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.render_priority = -1; shade.material_override = sm; shade.position.y = 0.04; shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(shade)
	_outline(car); pole = MeshInstance3D.new(); var pc := CylinderMesh.new(); pc.top_radius = 0.018; pc.bottom_radius = 0.024; pc.height = 1.15; pc.radial_segments = 8; pole.mesh = pc; var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color("c9a24f"); pmat.roughness = 0.6; pole.material_override = pmat; pole.visible = false; model.add_child(pole)
	dust = GPUParticles3D.new(); dust.amount = 40; dust.lifetime = 0.7; dust.emitting = false; dust.position = Vector3(0, 0.1, -0.9); dust.local_coords = false
	var pm := ParticleProcessMaterial.new(); pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(0.75, 0.03, 0.1); pm.direction = Vector3(0, 1, -0.6); pm.spread = 30; pm.initial_velocity_min = 0.6; pm.initial_velocity_max = 1.8; pm.gravity = Vector3(0, -0.6, 0); pm.scale_min = 0.5; pm.scale_max = 1.4
	var cu := Gradient.new(); cu.set_color(0, Color(0.75, 0.7, 0.62, 0.35)); cu.set_color(1, Color(0.75, 0.7, 0.62, 0)); var gt := GradientTexture1D.new(); gt.gradient = cu; pm.color_ramp = gt; dust.process_material = pm
	var q := QuadMesh.new(); q.size = Vector2(0.55, 0.55); var dm := StandardMaterial3D.new(); dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; dm.vertex_color_use_as_albedo = true; dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var g2 := GradientTexture2D.new(); g2.fill = GradientTexture2D.FILL_RADIAL; g2.fill_from = Vector2(0.5, 0.5); g2.fill_to = Vector2(0.5, 0.02); var gg := Gradient.new(); gg.set_color(0, Color.WHITE); gg.set_color(1, Color(1, 1, 1, 0)); g2.gradient = gg; dm.albedo_texture = g2; q.material = dm; dust.draw_pass_1 = q; add_child(dust)
	position = start
	var f: Vector2 = track.locate(start, -1); s = f.x; lat = f.y; idx = int(s / track.ds)
	progress = s - track.length if s > track.length * 0.5 else s
	var d: Vector3 = track.dir(s); yaw = atan2(d.x, d.z); _pose(0.0)

func _paint(root: Node, mat_name: String, hue: float) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m and m.resource_name == mat_name:
				var sh := ShaderMaterial.new(); sh.shader = load("res://shaders/paint.gdshader")
				sh.set_shader_parameter("tex", m.albedo_texture); sh.set_shader_parameter("hue", hue)
				if m.roughness_texture: sh.set_shader_parameter("orm", m.roughness_texture)
				sh.set_shader_parameter("metal", m.metallic if m.metallic_texture else 0.0); sh.set_shader_parameter("rough", m.roughness)
				if m.normal_texture: sh.set_shader_parameter("bump", m.normal_texture); sh.set_shader_parameter("bump_on", 1.0)
				mi.set_surface_override_material(i, sh); skins.get_or_add(mat_name, []).append(sh)

func set_look(hue: float, cloth_hue: float) -> void:
	for m: ShaderMaterial in skins.get("M_Rickshaw", []): m.set_shader_parameter("hue", hue)
	for m: ShaderMaterial in skins.get("M_Driver_Cloth", []): m.set_shader_parameter("hue", cloth_hue)

func _animation() -> void:
	var ap: AnimationPlayer = rig.find_children("*", "AnimationPlayer", true, false)[0]
	var bs := AnimationNodeBlendSpace1D.new(); bs.sync = true
	for e: Array in [["Driver_Pedal_Right", -1.0], ["Driver_Pedal", 0.0], ["Driver_Pedal_Left", 1.0]]:
		ap.get_animation(e[0]).loop_mode = Animation.LOOP_LINEAR
		var a := AnimationNodeAnimation.new(); a.animation = e[0]; bs.add_blend_point(a, e[1], -1, e[0])
	var bt := AnimationNodeBlendTree.new(); bt.add_node("Steer", bs); bt.add_node("Seek", AnimationNodeTimeSeek.new()); bt.connect_node("Seek", 0, "Steer"); bt.connect_node("output", 0, "Seek")
	tree = AnimationTree.new(); tree.tree_root = bt; ap.get_parent().add_child(tree); tree.anim_player = tree.get_path_to(ap); tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL; tree.active = true

## The shape seen from the front, so a tipping rickshaw rolls over its real edge and nothing goes into the road
static var _hull := PackedVector2Array()
static var _rest := 1.3               # angle at which it lies still
func _outline(car: Node3D) -> void:
	if _hull.size(): return
	var pts := PackedVector2Array()
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		var x := Transform3D.IDENTITY; var n: Node = mi
		while n != car: x = (n as Node3D).transform * x; n = n.get_parent()
		for i in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]: var w := x * v; pts.append(Vector2(w.x, w.y)); pts.append(Vector2(-w.x, w.y))
	_hull = Geometry2D.convex_hull(pts); var low := INF
	for k in range(80, 180): var a := k * 0.01; var h := _lift(a) + 0.8 * cos(a); if h < low: low = h; _rest = a

## The seated man seen from the front, as circles round his joints: without a hood he touches the road first
const FLESH := {"head": 0.13, "neck_01": 0.08, "upperarm_l": 0.10, "upperarm_r": 0.10, "lowerarm_l": 0.08, "lowerarm_r": 0.08, "hand_l": 0.10, "hand_r": 0.10}
func _rider() -> PackedVector2Array:
	tree.set("parameters/Seek/seek_request", 0.0); tree.advance(0); var x: Transform3D = model.global_transform.affine_inverse() * skeleton.global_transform; var out := PackedVector2Array()
	for nm: String in FLESH:
		var p: Vector3 = x * skeleton.get_bone_global_pose(skeleton.find_bone(nm)).origin; if nm == "head": p.y += 0.10
		for k in 12: var q := Vector2.from_angle(k * TAU / 12) * float(FLESH[nm]); out.append(Vector2(p.x, p.y) + q); out.append(Vector2(-p.x, p.y) + q)
	return out

static func _lift(a: float) -> float:
	var m := 0.0
	for p in _hull: m = minf(m, p.x * sin(a) + p.y * cos(a))
	return -m

## How far it lies over during a fall: drops faster and faster, bounces twice, lies, then is pushed up again
static func tip_angle(left: float) -> float:
	var t := 2.0 - left; var a := _rest
	if t < 0.48: a *= pow(t / 0.48, 1.8)
	elif t < 0.72: a -= 0.17 * sin(PI * (t - 0.48) / 0.24)
	elif t < 0.86: a -= 0.05 * sin(PI * (t - 0.72) / 0.14)
	elif t > 1.35: a *= 1.0 - smoothstep(1.35, 2.0, t)
	return a

func wind_up() -> float: return 0.12 if is_player else 0.38

func _bone(nm: String, child: String, want: Vector3, w: float) -> void:
	var b := skeleton.find_bone(nm); var g := skeleton.get_bone_global_pose(b); var cur: Vector3 = (skeleton.get_bone_global_pose(skeleton.find_bone(child)).origin - g.origin).normalized()
	var to: Vector3 = ((model.global_basis.inverse() * skeleton.global_basis).inverse() * want).normalized(); g.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(cur, to), w)) * g.basis; skeleton.set_bone_global_pose(b, g)

## Arm of the driver while hitting: up and back, then out to the side, then home to the handlebar
func _arm() -> void:
	pole.visible = stick > 0 and visible; var out := -swing_side; var sd := "l" if out > 0 else "r"
	if swing < 0: pole.transform = Transform3D(Basis(Vector3.RIGHT, 1.35), Vector3(-0.36, 1.02, 0.05)); return
	var up := wind_up(); var a := smoothstep(0.0, up * 0.8, swing); var k := smoothstep(up * 0.7, up + 0.05, swing); var home := 1.0 - smoothstep(up + 0.14, up + 0.32, swing)
	_bone("upperarm_" + sd, "lowerarm_" + sd, Vector3(out * 0.75, 0.55, -0.35).lerp(Vector3(out, -0.05, 0.25), k), a * home)
	_bone("lowerarm_" + sd, "hand_" + sd, Vector3(out * 0.25, 1.0, -0.2).lerp(Vector3(out, 0.0, 0.12), k), a * home)
	if stick > 0:
		var to := model.global_transform.affine_inverse() * skeleton.global_transform; var h: Vector3 = to * skeleton.get_bone_global_pose(skeleton.find_bone("hand_" + sd)).origin; var d := Vector3(out * 0.2, 1.0, -0.5).lerp(Vector3(out, 0.1, 0.35), k).normalized(); pole.transform = Transform3D(Basis(Quaternion(Vector3.UP, d)), h + d * 0.42)

## Somebody hit him: the body is thrown away from the blow. side: + = towards the right
func jerk(side: float, hard: float) -> void: jolt_v = clampf(jolt_v - side * hard, -13.0, 13.0)

func _turn(nm: String, axis: Vector3, a: float) -> void:
	var b := skeleton.find_bone(nm); var g := skeleton.get_bone_global_pose(b); g.basis = Basis(axis, a) * g.basis; skeleton.set_bone_global_pose(b, g)

## Back, neck and head swing to the side; the hands stay on the handlebar
func _flinch(dt: float) -> void:
	for i in 2: jolt_v += (-150.0 * jolt - 11.0 * jolt_v) * dt * 0.5; jolt = clampf(jolt + jolt_v * dt * 0.5, -0.8, 0.8)
	if absf(jolt) < 0.004: return
	var inv := (model.global_basis.inverse() * skeleton.global_basis).orthonormalized().inverse(); var ax := (inv * Vector3.BACK).normalized(); var up := (inv * Vector3.UP).normalized(); var right := (inv * Vector3.RIGHT).normalized()
	var hold := {}
	for sd: String in ["l", "r"]: hold[sd] = skeleton.get_bone_global_pose(skeleton.find_bone("hand_" + sd))
	for e: Array in [["spine_01", 0.22], ["spine_02", 0.28], ["spine_03", 0.24], ["neck_01", 0.35], ["head", 0.55]]: _turn(e[0], ax, -jolt * e[1])
	_turn("head", up, jolt * 0.9); _turn("neck_01", right, absf(jolt) * 0.35)
	for sd: String in ["l", "r"]:
		if swing >= 0 and sd == ("l" if swing_side < 0 else "r"): continue
		_reach(sd, hold[sd])

## Two-bone arm: bends the elbow so that the hand comes back to where it was
func _reach(sd: String, want: Transform3D) -> void:
	var iu := skeleton.find_bone("upperarm_" + sd); var il := skeleton.find_bone("lowerarm_" + sd); var ih := skeleton.find_bone("hand_" + sd)
	var a := skeleton.get_bone_global_pose(iu).origin; var b := skeleton.get_bone_global_pose(il).origin; var c := skeleton.get_bone_global_pose(ih).origin
	var l1 := a.distance_to(b); var l2 := b.distance_to(c); var to := want.origin - a; var d := minf(to.length(), (l1 + l2) * 0.998); var v := to.normalized(); var pole := b - a; pole = (pole - v * pole.dot(v)).normalized()
	var k := (l1 * l1 + d * d - l2 * l2) / (2.0 * d); var elbow := a + v * k + pole * sqrt(maxf(0.0, l1 * l1 - k * k))
	var g := skeleton.get_bone_global_pose(iu); g.basis = Basis(Quaternion((b - a).normalized(), (elbow - a).normalized())) * g.basis; skeleton.set_bone_global_pose(iu, g)
	var h := skeleton.get_bone_global_pose(il); c = skeleton.get_bone_global_pose(ih).origin; h.basis = Basis(Quaternion((c - h.origin).normalized(), (a + v * d - h.origin).normalized())) * h.basis; skeleton.set_bone_global_pose(il, h)
	skeleton.set_bone_global_pose(ih, Transform3D(want.basis, skeleton.get_bone_global_pose(ih).origin))

func forward() -> Vector3: return Vector3(sin(yaw), 0, cos(yaw))

func head_position() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin

## Camera place just in front of the face, smoothed so pedalling does not shake the view
func eye_point(dt: float) -> Vector3:
	var p: Vector3 = to_local(head_position()) + Vector3(0, 0.12, 0.30)
	eyes = p if eyes == Vector3.ZERO else eyes.lerp(p, minf(1.0, dt * 3.0))
	return eyes

var by_hand := false          # the player holds the keys: he may take his time on foot
const DOWN_MAX := 9.0         # seconds: the longest a crash can last
const OnFoot := preload("res://scripts/on_foot.gd")
var foot: RefCounted          # the rider while he is off the rickshaw
var down_t := 0.0             # seconds since the crash
var tip_t := 0.0              # place in the tipping movement, 0 = stands, 1.35 = lies, 2 = stands again
var why := ""                # what threw him over, for the tests
var impact := 8.0             # how hard the last crash was, m/s
func fall(sgn: float, force := 8.0) -> void:
	if crash > 0 or safe > 0 or finished: return
	impact = force; landed = false; swing = -1.0; balance = 1.0; crash = DOWN_MAX * (4.0 if is_player and by_hand else 1.0); down_t = 0.0; tip_t = 0.0; jolt = 0.0; jolt_v = 0.0; crash_side = sgn if sgn != 0 else 1.0; crashes += 1; drift = 0; drift_dir = 0; boost = 0; events.append("crash"); foot.start(force)

func give_boost(sec: float) -> void:
	boost = maxf(boost, sec); events.append("boost")

## inp: steer -1..1 (+ = left), throttle, brake 0..1, drift and sprint true/false
func tick(dt: float, inp: Dictionary) -> void:
	touched = maxf(0, touched - dt); safe = maxf(0, safe - dt); boost = maxf(0, boost - dt)
	if crash > 0:
		crash -= dt; down_t += dt; foot.tick(dt, inp); vel = vel.move_toward(Vector3.ZERO, (21.0 if down_t < 0.5 else 28.0) * dt); speed = vel.length(); _move(dt)
		yaw += crash_side * 0.045 * minf(speed, 16.0) * dt * 1.6              # slides and turns a little
		if not landed and down_t > 0.48: landed = true; events.append("land")
		tip_t = minf(down_t, 1.35) + foot.lift * 0.65
		if foot.lift > 0:                                                   # pushed upright, back to the road and facing the right way
			var home: float = track.nearest_road(s, lat); position += track.side(s) * (move_toward(lat, home, 2.4 * dt) - lat); var h: Vector3 = track.dir(s); yaw = lerp_angle(yaw, atan2(h.x, h.z), minf(1.0, dt * 6.0)); var f: Vector2 = track.locate(position, idx); lat = f.y; s = f.x
		if foot.done() or crash <= 0:                                       # sits again; after DOWN_MAX seconds in any case, so nobody can be stuck
			if foot.on(): foot.stop()
			lat = track.nearest_road(s, lat); position = track.place(s, lat); var d: Vector3 = track.dir(s); yaw = atan2(d.x, d.z); speed = 4.0; vel = forward() * speed; safe = 2.0; crash = 0; tip_t = 0.0; foot.lift = 0.0; events.append("up"); reset_physics_interpolation()
		_pose(dt); return
	var fwd := forward()
	var left_v := Vector3(fwd.z, 0, -fwd.x)
	speed = vel.dot(fwd)
	var slide: float = vel.dot(left_v)
	steer = move_toward(steer, inp.steer, dt * 6.0)
	sprinting = inp.sprint and stamina > 0.02 and inp.throttle > 0.2
	stamina = clampf(stamina + dt * (-0.27 if sprinting else (0.10 + 0.5 * maxf(0.0, rubber) if inp.throttle > 0.2 else 0.24)), 0, 1)
	var top: float = (BOOST if boost > 0 else SPRINT if sprinting else CRUISE) * skill * (1.0 + rubber * (0.4 if boost > 0 else 1.0))
	var smooth: bool = track.on_road(s, lat)
	if not smooth: top *= 0.74
	if tow > 0 and boost <= 0: top *= 1.13
	if slip > 0: top *= 0.35
	if finished: top = minf(top, 9.0)
	var push: float = 17.0 if boost > 0 else 10.5 if sprinting or tow > 0 else 7.0
	if inp.throttle > 0 and speed < top: speed += push * inp.throttle * maxf(0.12, 1.0 - speed / (top * 1.12)) * dt * 1.7; speed = minf(speed, top)
	elif speed > top: speed = move_toward(speed, top, 5.0 * dt)
	elif inp.throttle <= 0: speed = move_toward(speed, 0, 1.6 * dt)
	if inp.brake > 0: speed = move_toward(speed, -3.0, (13.0 if speed > 0 else 4.0) * inp.brake * dt)
	# drifting: hold the drift button in a bend, let go for a push
	if drift_dir == 0 and inp.drift and absf(steer) > 0.3 and speed > 9: drift_dir = signf(steer); events.append("drift")
	if drift_dir != 0:
		drift += dt * (0.55 + absf(slide) * 0.12)
		if not inp.drift or speed < 6:
			if drift > 0.75: give_boost(minf(drift, 2.4) * 0.7)
			drift_dir = 0; drift = 0
	var turn: float = steer if drift_dir == 0 else clampf(drift_dir * 0.62 + steer * 0.62, -1.15, 1.15)
	yaw += turn * lerpf(1.7, 0.92, clampf(speed / 27.0, 0, 1)) * clampf(speed / 4.0, -1, 1) * (1.28 if drift_dir != 0 else 1.0) * dt
	if is_player and absf(inp.steer) < 0.05 and speed > 3 and drift_dir == 0:       # hands off: slowly straighten along the road
		var d: Vector3 = track.dir(s + speed * 0.35); var e: float = wrapf(atan2(d.x, d.z) - yaw, -PI, PI)
		if absf(e) < 0.7: yaw += e * minf(1.0, 1.1 * dt)
	slide *= exp(-(2.3 if drift_dir != 0 else 9.0) * dt)
	# turning swings the body, the path follows more slowly
	vel = fwd * speed + left_v * slide
	_move(dt); _pose(dt)

func _move(dt: float) -> void:
	position += vel * dt
	var before: float = s
	var f: Vector2 = track.locate(position, idx); s = f.x; lat = f.y; idx = int(s / track.ds) % track.n
	progress += fposmod(s - before + track.length * 0.5, track.length) - track.length * 0.5
	var sg: float = signf(lat)
	var bd: Vector2 = track.bounds(s, lat); var lim: float = bd.y - RADIUS if lat > (bd.x + bd.y) * 0.5 else bd.x + RADIUS; sg = 1.0 if lat > (bd.x + bd.y) * 0.5 else -1.0
	if (lat - lim) * sg > 0:
		var out: Vector3 = track.side(s) * sg
		var hit: float = vel.dot(out)
		var back := lim - lat; if absf(back) > 0.5 and absf(lat - 5.8) < 1.3: back = clampf(back, -9.0 * dt, 9.0 * dt)          # end of a crossing: slides off the strip, no jump
		position += track.side(s) * back; lat += back
		if hit > 0:
			if hit > 7.5 and crash <= 0: why = "wall at lat %.1f" % lat; fall(sg, hit + absf(speed) * 0.3)
			elif hit > 1.2: events.append("bump")
			vel -= out * hit * 1.2; vel *= 1.0 - minf(0.25, hit * 0.03)
			if crash <= 0 and safe <= 0.0 or crash <= 0:
				var d: Vector3 = track.dir(s); yaw = lerp_angle(yaw, atan2(d.x, d.z), minf(1.0, 5.0 * dt))
	position.y = track.height(s, lat)

func _pose(dt: float) -> void:
	# every wheel stands on the ground below it: road, kerb or footpath
	var f := forward(); var l := Vector3(f.z, 0, -f.x); var td: Vector3 = track.dir(s); var ts: Vector3 = track.side(s); var g: Array[float] = []
	for o: Vector3 in [f * -0.99 + l * 0.65, f * -0.99 - l * 0.65, f * 0.99]: g.append(track.height(s + o.dot(td), lat + o.dot(ts)))
	var back := (g[0] + g[1]) * 0.5
	var tip := crash_side * tip_angle(2.0 - tip_t) if tip_t > 0 else 0.0
	lean = lerpf(lean, steer * clampf(speed / 16.0, 0, 1) * 0.055 + (drift_dir * 0.05), minf(1, dt * 7))
	rotation = Vector3(-atan2(g[2] - back, 1.98), yaw, 0)
	shade.visible = tip_t <= 0
	var over := lean - tip + (jolt * 0.10 if crash <= 0 else 0.0); var px := -0.685 * signf(over); model.rotation = Vector3(0, drift_dir * 0.12, atan2(g[0] - g[1], 1.30) + over)
	model.position = Vector3(px - px * cos(over), (back + g[2]) * 0.5 - position.y + _lift(over) + (absf(sin(roll * 0.5)) * 0.008 if track.on_road(s, lat) else absf(sin(roll * 2.0)) * 0.02) * minf(1, absf(speed) * 0.2), 0)
	roll = fposmod(roll + speed * dt / WHEEL_R, TAU * 100)
	if crash <= 0: pedal = fposmod(pedal + clampf(speed / WHEEL_R / 2.4, -4, 15) * dt / TAU, 1.0)
	for nm: String in parts:
		if nm.contains("Wheel") or nm.contains("Sprocket"): parts[nm].basis = rest[nm] * Basis(Vector3.RIGHT, fposmod(roll, TAU))
	if parts.has("Rickshaw_Steering"): parts["Rickshaw_Steering"].basis = rest["Rickshaw_Steering"] * Basis(Vector3.UP, deg_to_rad(30) * _bar())
	if parts.has("Rickshaw_Crank"): parts["Rickshaw_Crank"].basis = rest["Rickshaw_Crank"] * Basis(Vector3.RIGHT, pedal * TAU)
	for nm: String in ["Rickshaw_Pedal_L", "Rickshaw_Pedal_R"]:
		if parts.has(nm): parts[nm].basis = rest[nm] * Basis(Vector3.RIGHT, -pedal * TAU)
	var ch := parts.get("Rickshaw_Chain") as MeshInstance3D
	if ch and ch.get_blend_shape_count() > 0: ch.set_blend_shape_value(0, fposmod(pedal * 24.0, 1.0))
	pole.visible = false
	if not foot.on(): tree.set("parameters/Steer/blend_position", _bar()); tree.set("parameters/Seek/seek_request", pedal); tree.advance(0); _flinch(dt); _arm()
	dust.emitting = (drift_dir != 0 or crash > 0 and landed and down_t < 1.3 or boost > 0 or not track.on_road(s, lat)) and speed > 3
	visible = not (safe > 0 and fposmod(safe, 0.24) > 0.16)

## A rickshaw of another PC: goes on from the last news to the present moment, small differences are smoothed away
func follow(dt: float, now: float) -> void:
	touched = maxf(0, touched - dt); down_t += dt
	if seen.is_empty(): _pose(dt); return
	var raw: float = maxf(0.0, now - seen.t); var age := minf(raw, 0.4); var gone := raw > 0.8          # gone: no news, he stops
	var was := crash; crash = seen.crash; crash_side = seen.crash_side; impact = seen.impact; safe = maxf(0.0, seen.safe - raw); boost = maxf(0.0, seen.boost - raw); steer = move_toward(steer, seen.steer, dt * 6.0); speed = 0.0 if gone else seen.speed; stamina = seen.stamina; balance = seen.balance; stick = seen.stick; drift_dir = seen.drift_dir; sprinting = seen.sprinting
	var down: bool = crash > 0; var slow: float = maxf(0.0, 1.0 - 24.0 * age / maxf(seen.vel.length(), 1.0)) if down else 1.0
	vel = Vector3.ZERO if gone else seen.vel.rotated(Vector3.UP, seen.turn * age) * slow
	var want: Vector3 = seen.pos + seen.vel.rotated(Vector3.UP, seen.turn * age * 0.5) * age * (1.0 + slow) * 0.5; var off := want - position; off.y = 0; var jump := off.length() > 9.0
	if jump: position = want; yaw = seen.yaw
	else:
		var step := vel * dt if raw < 0.4 else Vector3.ZERO; position += step + (off - step) * (1.0 - exp(-10.0 * dt)); yaw = lerp_angle(yaw + seen.turn * dt * (1.0 if raw < 0.4 else 0.0), seen.yaw + seen.turn * age, 1.0 - exp(-12.0 * dt))
	var f: Vector2 = track.locate(position, int(seen.s / track.ds) % track.n if jump else idx); s = f.x; lat = f.y; idx = int(s / track.ds) % track.n; position.y = track.height(s, lat)
	progress = seen.progress + fposmod(s - seen.s + track.length * 0.5, track.length) - track.length * 0.5
	if down:
		if was <= 0: down_t = 0.0; landed = false; tip_t = 0.0; swing = -1.0; jolt = 0.0; jolt_v = 0.0
		var t: float = minf(seen.tip + age, 1.35) if seen.tip < 1.35 else seen.tip; tip_t = lerpf(tip_t, t, 1.0 - exp(-25.0 * dt)) if absf(t - tip_t) < 0.5 else t
		if not landed and down_t > 0.48: landed = true; events.append("land")
	else: tip_t = 0.0
	foot.follow(dt, seen, age, raw); _pose(dt)
	if jump: reset_physics_interpolation()

func _bar() -> float: return clampf(steer * lerpf(1.0, 0.42, clampf(absf(speed) / 18.0, 0, 1)) - (drift_dir * 0.35), -1, 1)
