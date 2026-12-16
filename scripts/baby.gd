extends Node3D
## Le bébé : il s'occupe tranquillement selon la pièce (bain, télé, chaise haute, cubes...).
## Il a toujours sa tutute ; si on la lui vole, il hurle et sa mère accourt le consoler.

signal stolen(baby: Node3D)

const MU = preload("res://scripts/mesh_util.gd")
const SFX = preload("res://scripts/sfx.gd")

var activity := "cubes"
var room := ""
var approach_pos := Vector3.ZERO
var crying := false
var cooldown := 0.0

var _t := 0.0
var _seat_y := 0.0
var _root: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _pacifier: Node3D
var _mouth: MeshInstance3D
var _tears: Array[MeshInstance3D] = []
var _prop: Node3D
var _bubbles: Array[MeshInstance3D] = []
var _cry: AudioStreamPlayer3D

const SKIN := Color(1.0, 0.82, 0.7)


func setup(act: String, approach: Vector3, room_name: String) -> void:
	activity = act
	approach_pos = approach
	room = room_name


func _ready() -> void:
	_t = randf() * 10.0
	_build()
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	body.set_meta("interact_obj", self)
	add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.55, 0.65, 0.55)
	cs.shape = sh
	cs.position = Vector3(0, _seat_y + 0.32, 0)
	body.add_child(cs)
	_cry = AudioStreamPlayer3D.new()
	_cry.stream = SFX.baby_cry()
	_cry.unit_size = 5.0
	_cry.max_distance = 45.0
	_cry.position = Vector3(0, _seat_y + 0.4, 0)
	add_child(_cry)


func can_interact() -> bool:
	return not crying and cooldown <= 0.0


func interact_text() -> String:
	return "Voler la tutute du bébé"


func steal(notify: bool = true) -> void:
	if crying:
		return
	if notify and not can_interact():
		return
	crying = true
	_pacifier.visible = false
	_mouth.visible = true
	for t in _tears:
		t.visible = true
	_cry.play()
	if notify:
		stolen.emit(self)


func calm() -> void:
	if not crying:
		return
	crying = false
	cooldown = 25.0
	_pacifier.visible = true
	_mouth.visible = false
	for t in _tears:
		t.visible = false
	_cry.stop()


func focus_point() -> Vector3:
	return global_position + Vector3(0, _seat_y + 0.35, 0)


# ---------------------------------------------------------------- modèle

func _build() -> void:
	var outfit: Color = [Color(0.6, 0.8, 1.0), Color(1.0, 0.7, 0.8), Color(0.75, 0.95, 0.7), Color(1.0, 0.9, 0.55)].pick_random()
	MU.register_style(outfit, "fabric")
	_build_props(outfit)
	_root = Node3D.new()
	_root.position.y = _seat_y
	add_child(_root)
	# corps assis
	var torso := MU.sphere(_root, 0.12, Vector3(0, 0.2, 0), outfit, 14)
	torso.scale = Vector3(1.0, 1.2, 0.9)
	var diaper := MU.sphere(_root, 0.11, Vector3(0, 0.09, 0.01), Color(0.98, 0.98, 0.98), 12)
	diaper.scale = Vector3(1.15, 0.7, 1.0)
	for sx in [-0.06, 0.06]:
		var leg := MU.cyl(_root, 0.045, 0.17, Vector3(sx, 0.06, -0.08), outfit, -1.0, 10)
		leg.rotation.x = PI * 0.5
		MU.sphere(_root, 0.048, Vector3(sx, 0.06, -0.17), outfit.lightened(0.2), 10)
	_arm_l = _make_arm(Vector3(-0.13, 0.28, 0), outfit)
	_arm_r = _make_arm(Vector3(0.13, 0.28, 0), outfit)
	# tête
	_head = Node3D.new()
	_head.position.y = 0.42
	_root.add_child(_head)
	MU.sphere(_head, 0.115, Vector3.ZERO, SKIN, 16)
	MU.sphere(_head, 0.05, Vector3(0, 0.1, 0.02), Color(0.55, 0.35, 0.2), 10)
	for sx in [-0.11, 0.11]:
		MU.sphere(_head, 0.025, Vector3(sx, 0.0, 0.0), SKIN, 8)
	for sx in [-0.04, 0.04]:
		MU.sphere(_head, 0.016, Vector3(sx, 0.025, -0.104), Color(0.1, 0.08, 0.08), 8)
		MU.sphere(_head, 0.022, Vector3(sx * 1.5, -0.025, -0.092), Color(1.0, 0.6, 0.6), 8)
	_mouth = MU.sphere(_head, 0.028, Vector3(0, -0.05, -0.1), Color(0.35, 0.05, 0.08), 8)
	_mouth.scale = Vector3(1.2, 0.8, 0.5)
	_mouth.visible = false
	for sx in [-0.045, 0.045]:
		var tear := MU.sphere(_head, 0.012, Vector3(sx, 0.0, -0.105), Color(0.5, 0.8, 1.0), 6)
		tear.visible = false
		_tears.append(tear)
	# la tutute
	_pacifier = Node3D.new()
	_pacifier.position = Vector3(0, -0.045, -0.112)
	_head.add_child(_pacifier)
	var shield := MU.cyl(_pacifier, 0.04, 0.012, Vector3.ZERO, Color(0.45, 0.75, 1.0), -1.0, 14)
	shield.rotation.x = PI * 0.5
	MU.sphere(_pacifier, 0.012, Vector3(0, 0, -0.01), Color(0.98, 0.98, 0.98), 8)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.016
	tor.outer_radius = 0.024
	ring.mesh = tor
	ring.material_override = MU.mat(Color(0.98, 0.98, 0.98), 0.4)
	ring.rotation.x = PI * 0.5
	ring.position = Vector3(0, -0.012, -0.018)
	_pacifier.add_child(ring)


func _make_arm(pos: Vector3, outfit: Color) -> Node3D:
	var a := Node3D.new()
	a.position = pos
	_root.add_child(a)
	MU.cyl(a, 0.035, 0.15, Vector3(0, -0.075, 0), outfit, -1.0, 8)
	MU.sphere(a, 0.038, Vector3(0, -0.155, 0), SKIN, 8)
	a.rotation.x = -0.6
	return a


func _hand_item(arm: Node3D, node: Node3D) -> void:
	arm.add_child(node)
	node.position = Vector3(0, -0.19, 0)


func _build_props(outfit: Color) -> void:
	match activity:
		"bain":
			for i in 7:
				var a := TAU * i / 7.0
				var bub := MU.sphere(self, randf_range(0.05, 0.09), Vector3(cos(a) * 0.3, 0.24, sin(a) * 0.22), Color(1, 1, 1), 8)
				var bm := StandardMaterial3D.new()
				bm.albedo_color = Color(1, 1, 1, 0.75)
				bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				bm.roughness = 0.2
				bub.material_override = bm
				_bubbles.append(bub)
		"tele":
			_seat_y = 0.06
			MU.rbox(self, Vector3(0.45, 0.06, 0.45), Vector3(0, 0.03, 0), outfit.darkened(0.25), 0.025)
		"chaise_haute":
			_seat_y = 0.57
			var wood := Color(0.96, 0.95, 0.92)
			for sx in [-0.19, 0.19]:
				for sz in [-0.19, 0.19]:
					var leg := MU.cyl(self, 0.018, 0.58, Vector3(sx, 0.29, sz), wood, -1.0, 8)
					leg.rotation = Vector3(sz * 0.35, 0, -sx * 0.35)
			MU.rbox(self, Vector3(0.38, 0.04, 0.38), Vector3(0, 0.56, 0), wood, 0.015)
			MU.rbox(self, Vector3(0.38, 0.42, 0.04), Vector3(0, 0.78, 0.18), wood, 0.015)
			MU.rbox(self, Vector3(0.46, 0.03, 0.24), Vector3(0, 0.8, -0.22), wood, 0.015)
			MU.cyl(self, 0.065, 0.045, Vector3(0.05, 0.835, -0.24), Color(1.0, 0.55, 0.3), 0.05, 14)
			MU.sphere(self, 0.04, Vector3(0.05, 0.855, -0.24), Color(0.95, 0.85, 0.5), 8)
		"cubes":
			var cols: Array[Color] = [Color(0.9, 0.25, 0.25), Color(0.3, 0.55, 0.95), Color(0.95, 0.85, 0.25), Color(0.35, 0.8, 0.4)]
			MU.rbox(self, Vector3(0.09, 0.09, 0.09), Vector3(-0.18, 0.045, -0.25), cols[0], 0.012)
			MU.rbox(self, Vector3(0.09, 0.09, 0.09), Vector3(-0.18, 0.135, -0.25), cols[1], 0.012)
			var c3 := MU.rbox(self, Vector3(0.09, 0.09, 0.09), Vector3(0.15, 0.045, -0.3), cols[2], 0.012)
			c3.rotation.y = 0.5
			_prop = Node3D.new()
			MU.rbox(_prop, Vector3(0.08, 0.08, 0.08), Vector3.ZERO, cols[3], 0.012)
		"livre":
			for sgn in [-1.0, 1.0]:
				var cover := MU.box(self, Vector3(0.15, 0.012, 0.21), Vector3(sgn * 0.075, 0.012, -0.27), Color(0.8, 0.2, 0.25))
				cover.rotation.z = sgn * 0.12
				var page := MU.box(self, Vector3(0.14, 0.01, 0.2), Vector3(sgn * 0.072, 0.022, -0.27), Color(0.98, 0.97, 0.9))
				page.rotation.z = sgn * 0.12
		"voiture":
			_prop = Node3D.new()
			_prop.position = Vector3(0, 0, -0.28)
			add_child(_prop)
			MU.rbox(_prop, Vector3(0.18, 0.06, 0.1), Vector3(0, 0.05, 0), Color(0.9, 0.15, 0.15), 0.02)
			MU.rbox(_prop, Vector3(0.09, 0.05, 0.09), Vector3(-0.01, 0.1, 0), Color(0.7, 0.85, 1.0), 0.015)
			for wx in [-0.06, 0.06]:
				for wz in [-0.05, 0.05]:
					var w := MU.cyl(_prop, 0.024, 0.02, Vector3(wx, 0.024, wz), Color(0.1, 0.1, 0.1), -1.0, 10)
					w.rotation.x = PI * 0.5
		"tambour":
			MU.cyl(self, 0.13, 0.13, Vector3(0, 0.065, -0.25), Color(0.85, 0.2, 0.2), -1.0, 16)
			MU.cyl(self, 0.125, 0.01, Vector3(0, 0.135, -0.25), Color(0.97, 0.95, 0.9), -1.0, 16)
		"chaussettes":
			var scol: Array[Color] = [Color(0.9, 0.3, 0.4), Color(0.3, 0.6, 0.9), Color(0.95, 0.95, 0.95), Color(0.4, 0.8, 0.5)]
			for i in 5:
				var sock := MU.rbox(self, Vector3(0.05, 0.03, 0.14), Vector3(randf_range(-0.25, 0.25), 0.015, randf_range(-0.35, -0.15)), scol[i % scol.size()], 0.012)
				sock.rotation.y = randf() * TAU
			_prop = Node3D.new()
			MU.rbox(_prop, Vector3(0.05, 0.14, 0.03), Vector3(0, -0.06, 0), scol[0], 0.012)
		"ballon":
			_prop = Node3D.new()
			_prop.position = Vector3(0, 0.11, -0.32)
			add_child(_prop)
			MU.sphere(_prop, 0.11, Vector3.ZERO, Color(0.95, 0.3, 0.3), 14)
			var band := MU.cyl(_prop, 0.112, 0.04, Vector3.ZERO, Color(1, 1, 1), -1.0, 14)
			band.rotation.z = 0.4


func _ready_props_in_hand() -> void:
	if _prop and _prop.get_parent() == null:
		_hand_item(_arm_r, _prop)


# ---------------------------------------------------------------- animation

func _process(delta: float) -> void:
	_ready_props_in_hand()
	_t += delta
	cooldown = maxf(0.0, cooldown - delta)
	if crying:
		var f := _t * 14.0
		_root.position.y = _seat_y + absf(sin(f * 0.5)) * 0.03
		_head.rotation = Vector3(-0.25, sin(_t * 3.0) * 0.35, 0)
		_arm_l.rotation.x = -2.0 + sin(f) * 0.6
		_arm_r.rotation.x = -2.0 - sin(f) * 0.6
		_mouth.scale = Vector3(1.2, 0.8 + absf(sin(_t * 2.6)) * 0.7, 0.5)
		for i in _tears.size():
			var tt := fmod(_t * 1.4 + i * 0.5, 1.0)
			_tears[i].position = Vector3(-0.045 if i == 0 else 0.045, 0.0 - tt * 0.12, -0.105)
		return
	_root.position.y = _seat_y
	_head.rotation = Vector3.ZERO
	match activity:
		"bain":
			_arm_l.rotation.x = -1.3 + sin(_t * 9.0) * 0.6
			_arm_r.rotation.x = -1.3 - sin(_t * 9.0) * 0.6
			_head.rotation.y = sin(_t * 0.7) * 0.4
			for i in _bubbles.size():
				_bubbles[i].position.y = 0.24 + sin(_t * 2.0 + i) * 0.02
		"tele":
			_root.rotation.z = sin(_t * 1.5) * 0.08
			_head.rotation.x = -0.15
			_arm_l.rotation.x = -0.35
			_arm_r.rotation.x = -0.35 + absf(sin(_t * 0.9)) * 0.2
		"chaise_haute":
			_arm_r.rotation.x = -1.4 + absf(sin(_t * 5.0)) * 0.8
			_arm_l.rotation.x = -0.9
			_head.rotation.x = 0.15 + sin(_t * 5.0) * 0.05
		"cubes":
			_arm_r.rotation.x = -0.8 - (sin(_t * 1.6) * 0.5 + 0.5) * 1.4
			_arm_l.rotation.x = -0.7
			_head.rotation.x = 0.1
		"livre":
			_head.rotation.x = 0.35
			_arm_r.rotation.x = -0.9 + sin(_t * 0.8) * 0.3
			_arm_r.rotation.z = sin(_t * 0.8) * 0.4
			_arm_l.rotation.x = -0.9
		"voiture":
			_prop.position.x = sin(_t * 1.5) * 0.16
			_arm_r.rotation.x = -1.0
			_arm_r.rotation.z = sin(_t * 1.5) * 0.5
			_head.rotation.y = -sin(_t * 1.5) * 0.3
			_head.rotation.x = 0.2
		"tambour":
			_arm_l.rotation.x = -1.0 + sin(_t * 8.0) * 0.5
			_arm_r.rotation.x = -1.0 - sin(_t * 8.0) * 0.5
			_head.rotation.x = 0.15 + absf(sin(_t * 8.0)) * 0.05
		"chaussettes":
			_arm_r.rotation.x = -2.2 + sin(_t * 4.0) * 0.4
			_arm_l.rotation.x = -0.6
			_head.rotation.y = sin(_t * 1.1) * 0.3
		"ballon":
			var push := sin(_t * 1.3)
			_prop.position.z = -0.32 - maxf(0.0, push) * 0.25
			_prop.rotation.x -= delta * push * 3.0
			_arm_l.rotation.x = -1.0 - maxf(0.0, -push) * 0.4
			_arm_r.rotation.x = -1.0 - maxf(0.0, -push) * 0.4
