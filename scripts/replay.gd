extends Node
## Replay de la poursuite : enregistre les 12 dernières secondes (daron, femmes, chien),
## puis les rejoue avec une caméra de cinéma, au ralenti sur la fin.

const Rig = preload("res://scripts/character_rig.gd")
const REC_HZ := 20.0
const KEEP := 12.0

var main
var frames: Array = []
var active := false
var _rec_t := 0.0
var _play_t := 0.0
var _dur := 0.0
var _cam: Camera3D
var _prev_cam: Camera3D
var _actors: Array = []   # [{rig, idx, kind}]
var _ui: CanvasLayer
var _label: Label
var _hidden_nodes: Array = []
var _done_cb: Callable
var _cam_pos := Vector3.ZERO


func setup(m) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cam = Camera3D.new()
	_cam.fov = 60.0
	add_child(_cam)
	_ui = CanvasLayer.new()
	_ui.layer = 15
	_ui.visible = false
	add_child(_ui)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.custom_minimum_size = Vector2(0, 70)
		bar.offset_bottom = 70 if top else 0
		bar.offset_top = 0 if top else -70
		_ui.add_child(bar)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	_label.position = Vector2(30, 18)
	_ui.add_child(_label)


func clear() -> void:
	frames.clear()
	_rec_t = 0.0


func has_replay() -> bool:
	return frames.size() > REC_HZ * 2.0


## Appelé à chaque image pendant le jeu.
func record(delta: float) -> void:
	_rec_t -= delta
	if _rec_t > 0.0:
		return
	_rec_t = 1.0 / REC_HZ
	var pl = main.player
	var f := {
		"p": [pl.global_position, pl.rotation.y, pl.crouching, pl.hidden_in != null, pl.sprinting],
		"w": [],
		"d": null,
	}
	for w in main.wives:
		f["w"].append([w.global_position, w.rotation.y, w.state, ("teen" if w.is_teen else ("mil" if w.is_mother_in_law else "wife"))])
	if main.dog and is_instance_valid(main.dog):
		f["d"] = [main.dog.global_position, main.dog.rotation.y]
	frames.append(f)
	while frames.size() > int(KEEP * REC_HZ):
		frames.pop_front()


# ---------------------------------------------------------------- lecture

func play(done: Callable) -> void:
	if not has_replay() or active:
		return
	active = true
	_done_cb = done
	_play_t = 0.0
	_dur = (frames.size() - 1) / REC_HZ
	_prev_cam = get_viewport().get_camera_3d()
	# on cache la scène figée de l'attrape
	_hidden_nodes.clear()
	for w in main.wives:
		if w.visible:
			w.visible = false
			_hidden_nodes.append(w)
	if main.player.body and main.player.body.visible:
		main.player.body.visible = false
		_hidden_nodes.append(main.player.body)
	if main.dog and is_instance_valid(main.dog) and main.dog.visible:
		main.dog.visible = false
		_hidden_nodes.append(main.dog)
	# acteurs
	var d = Rig.new()
	main.add_child(d)
	d.setup(Rig.K.DARON, Color(0.3, 0.6, 0.85), false, Progress.outfit())
	_actors = [{"rig": d, "who": "p"}]
	var f0: Dictionary = frames[frames.size() - 1]
	for i in f0["w"].size():
		var kind: String = f0["w"][i][3]
		var r = Rig.new()
		main.add_child(r)
		if kind == "teen":
			r.setup(Rig.K.TEEN, Color(0.35, 0.75, 0.55))
			r.scale = Vector3.ONE * 0.92
		elif kind == "mil":
			r.setup(Rig.K.MIL, Color(0.52, 0.27, 0.6))
			r.scale = Vector3.ONE * 0.96
		else:
			r.setup(Rig.K.WIFE, Color(0.82, 0.22, 0.27))
			r.scale = Vector3.ONE * 1.03
		_actors.append({"rig": r, "who": "w", "idx": i})
	for a in _actors:
		main.level.set_layers(a["rig"], 3)
	_cam_pos = frames[0]["p"][0] + Vector3(2.5, 2.0, 2.5)
	_cam.global_position = _cam_pos
	_cam.make_current()
	_ui.visible = true
	main.menu.hide_all()
	main.hud.visible = false


func stop() -> void:
	if not active:
		return
	active = false
	for a in _actors:
		if is_instance_valid(a["rig"]):
			a["rig"].queue_free()
	_actors.clear()
	for n in _hidden_nodes:
		if is_instance_valid(n):
			n.visible = true
	_hidden_nodes.clear()
	_ui.visible = false
	main.hud.visible = true
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	if _done_cb.is_valid():
		_done_cb.call()


func _unhandled_input(event: InputEvent) -> void:
	if active and (event.is_action_pressed("confirm") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		stop()


func _sample(t: float) -> Array:
	var x := clampf(t * REC_HZ, 0.0, frames.size() - 1.001)
	var i := int(x)
	return [frames[i], frames[mini(i + 1, frames.size() - 1)], x - i]


func _process(delta: float) -> void:
	if not active:
		return
	# vitesse : normale, puis ralenti sur les 2,5 dernières secondes
	var remaining := _dur - _play_t
	var speed := 1.0 if remaining > 2.5 else 0.3
	_label.text = Lang.t("REPLAY" + ("  —  RALENTI" if speed < 1.0 else "") + "      [Entrée] passer")
	_play_t += delta * speed
	if _play_t >= _dur + 0.6:
		stop()
		return
	var s := _sample(minf(_play_t, _dur))
	var fa: Dictionary = s[0]
	var fb: Dictionary = s[1]
	var k: float = s[2]
	var focus := Vector3.ZERO
	var dpos := Vector3.ZERO
	for a in _actors:
		var r = a["rig"]
		var pa: Array
		var pb: Array
		if a["who"] == "p":
			pa = fa["p"]
			pb = fb["p"]
		else:
			var idx: int = a["idx"]
			if idx >= fa["w"].size() or idx >= fb["w"].size():
				r.visible = false
				continue
			pa = fa["w"][idx]
			pb = fb["w"][idx]
		var pos: Vector3 = (pa[0] as Vector3).lerp(pb[0], k)
		var spd := (pb[0] as Vector3).distance_to(pa[0]) * REC_HZ
		r.global_position = pos
		r.rotation.y = lerp_angle(float(pa[1]), float(pb[1]), k)
		r.speed = spd
		if a["who"] == "p":
			r.visible = not bool(pa[3])
			r.mode = "crouch" if bool(pa[2]) else "move"
			r.run_override = 1.0 if bool(pa[4]) else 0.0
			dpos = pos
		else:
			var chasing: bool = int(pa[2]) == 5
			r.mode = "chase" if chasing else "move"
			r.set_angry(chasing)
			r.run_override = 1.0 if chasing else 0.0
			if pa[3] == "teen":
				r.mode = "phone"
		r.animate(delta * speed)
	# caméra : derrière et un peu au-dessus du daron, cadrée sur le daron et la poursuivante la plus proche
	var near := dpos
	var bd := INF
	for a in _actors:
		if a["who"] == "w" and a["rig"].visible:
			var d: float = a["rig"].global_position.distance_to(dpos)
			if d < bd:
				bd = d
				near = a["rig"].global_position
	focus = dpos.lerp(near, 0.35) + Vector3(0, 1.2, 0)
	var away := (dpos - near)
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(1, 0, 0)
	away = away.normalized()
	var side := Vector3(-away.z, 0, away.x)
	var dist := clampf(3.0 + bd * 0.35, 3.0, 6.5)
	if remaining < 2.5:
		dist = 2.4
	var want := dpos + away * dist * 0.75 + side * dist * 0.55 + Vector3(0, 1.7, 0)
	# pas de caméra dans les murs
	var q := PhysicsRayQueryParameters3D.create(focus, want, 1)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = hit["position"] + (focus - want).normalized() * 0.25
	_cam_pos = _cam_pos.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
	_cam.global_position = _cam_pos
	_cam.look_at(focus, Vector3.UP)
