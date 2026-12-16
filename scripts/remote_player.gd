extends StaticBody3D
## Un autre daron connecté (avatar réseau). Il reproduit la position envoyée par son joueur
## et expose la même interface que le joueur local pour l'IA de la femme (côté hôte).

const MU = preload("res://scripts/mesh_util.gd")

const F_CROUCH := 1
const F_SPRINT := 2
const F_GHOST := 4
const F_SEARCH := 8
const F_ALIVE := 16
const F_SIT := 32

var peer_id := 0
var display_name := "Daron"
var level: Node = null

# interface « joueur » lue par la femme
var enabled := true
var hidden_in = null
var crouching := false
var ghost := false
var sprinting := false
var sitting := false
var noise := 0.0
var yaw := 0.0
var alive := true

var _target_pos := Vector3.ZERO
var _target_yaw := 0.0
var _have_state := false
var _model: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _tag: Label3D
var _walk_t := 0.0
var _search := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.875, 0)
	add_child(cs)
	_build_model()


func _build_model() -> void:
	_model = Node3D.new()
	add_child(_model)
	var skin := Color(0.96, 0.78, 0.64)
	var cols: Array[Color] = [Color(0.2, 0.45, 0.85), Color(0.85, 0.3, 0.25), Color(0.3, 0.7, 0.4), Color(0.9, 0.7, 0.2)]
	var shirt: Color = cols[peer_id % cols.size()]
	var jeans := Color(0.25, 0.32, 0.5)
	MU.register_style(shirt, "fabric")
	MU.register_style(jeans, "fabric")
	_leg_l = _limb(Vector3(-0.12, 0.85, 0), 0.075, 0.8, jeans, Color(0.3, 0.2, 0.15))
	_leg_r = _limb(Vector3(0.12, 0.85, 0), 0.075, 0.8, jeans, Color(0.3, 0.2, 0.15))
	# ventre de daron + maillot
	var belly := MU.sphere(_model, 0.3, Vector3(0, 1.08, -0.03), shirt, 16)
	belly.scale = Vector3(1.05, 1.1, 0.95)
	MU.cyl(_model, 0.27, 0.35, Vector3(0, 1.35, 0), shirt, 0.24, 14)
	MU.cyl(_model, 0.07, 0.1, Vector3(0, 1.55, 0), skin, -1.0, 10)
	# tête, moustache, casquette
	MU.sphere(_model, 0.16, Vector3(0, 1.72, 0), skin, 16)
	MU.rbox(_model, Vector3(0.12, 0.03, 0.03), Vector3(0, 1.66, -0.15), Color(0.3, 0.2, 0.12), 0.012)
	for sx in [-0.055, 0.055]:
		MU.sphere(_model, 0.018, Vector3(sx, 1.75, -0.145), Color(0.1, 0.08, 0.08), 8)
	var cap_top := MU.sphere(_model, 0.165, Vector3(0, 1.79, 0.02), shirt.darkened(0.2), 14)
	cap_top.scale = Vector3(1.0, 0.55, 1.0)
	MU.rbox(_model, Vector3(0.22, 0.025, 0.16), Vector3(0, 1.8, -0.17), shirt.darkened(0.2), 0.01)
	_arm_l = _limb(Vector3(-0.32, 1.45, 0), 0.06, 0.6, skin, skin)
	_arm_r = _limb(Vector3(0.32, 1.45, 0), 0.06, 0.6, skin, skin)
	# canette à la main
	MU.cyl(_arm_r, 0.035, 0.12, Vector3(0, -0.62, -0.03), Color(0.85, 0.75, 0.2), -1.0, 10)
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 40
	_tag.pixel_size = 0.004
	_tag.outline_size = 10
	_tag.modulate = Color(1, 0.9, 0.5)
	_tag.position = Vector3(0, 2.15, 0)
	_tag.text = display_name
	_tag.no_depth_test = true
	add_child(_tag)


func _limb(pivot: Vector3, r: float, length: float, col: Color, end_col: Color) -> Node3D:
	var n := Node3D.new()
	n.position = pivot
	_model.add_child(n)
	MU.cyl(n, r, length, Vector3(0, -length * 0.5, 0), col, r * 0.9, 10)
	MU.sphere(n, r * 1.15, Vector3(0, -length, -0.03), end_col, 8)
	return n


func set_display_name(n: String) -> void:
	display_name = n
	if _tag:
		_tag.text = n


func get_head_position() -> Vector3:
	return global_position + Vector3(0, 0.95 if crouching else 1.6, 0)


func get_noise_radius() -> float:
	return 0.0 if ghost or not alive else noise


## État reçu du réseau.
func apply_state(pos: Vector3, y: float, flags: int, hide_idx: int, nz: float) -> void:
	_target_pos = pos
	_target_yaw = y
	crouching = flags & F_CROUCH != 0
	sprinting = flags & F_SPRINT != 0
	ghost = flags & F_GHOST != 0
	_search = flags & F_SEARCH != 0
	sitting = flags & F_SIT != 0
	noise = nz
	if level and hide_idx >= 0 and hide_idx < level.spots.size():
		hidden_in = level.spots[hide_idx]
	else:
		hidden_in = null
	if not _have_state:
		_have_state = true
		global_position = pos
		rotation.y = y


func set_alive(v: bool) -> void:
	alive = v
	enabled = v
	visible = v
	collision_layer = 2 if v else 0


func _process(delta: float) -> void:
	if not _have_state:
		return
	var prev := global_position
	global_position = global_position.lerp(_target_pos, clampf(delta * 14.0, 0.0, 1.0))
	if global_position.distance_to(_target_pos) > 4.0:
		global_position = _target_pos
	rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(delta * 14.0, 0.0, 1.0))
	yaw = rotation.y
	_model.visible = hidden_in == null
	_tag.visible = alive and hidden_in == null
	var hs := Vector2(global_position.x - prev.x, global_position.z - prev.z).length() / maxf(delta, 0.001)
	if hs > 0.2:
		_walk_t += delta * hs * 3.0
	var sw := minf(hs / 3.0, 1.2)
	_leg_l.rotation.x = sin(_walk_t) * 0.7 * sw
	_leg_r.rotation.x = -sin(_walk_t) * 0.7 * sw
	_arm_l.rotation.x = -sin(_walk_t) * 0.5 * sw
	_arm_r.rotation.x = sin(_walk_t) * 0.5 * sw
	if _search:
		var t := Time.get_ticks_msec() * 0.012
		_arm_l.rotation.x = -1.3 + sin(t) * 0.4
		_arm_r.rotation.x = -1.3 - sin(t) * 0.4
	var target_y := 0.0
	if sitting:
		target_y = -0.45
		_leg_l.rotation.x = -1.5
		_leg_r.rotation.x = -1.5
	elif crouching:
		target_y = -0.4
	_model.position.y = lerpf(_model.position.y, target_y, clampf(delta * 10.0, 0.0, 1.0))
