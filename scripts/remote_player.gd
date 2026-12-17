extends StaticBody3D
## Un autre daron connecté (avatar réseau). Il reproduit la position envoyée par son joueur
## et expose la même interface que le joueur local pour l'IA de la femme (côté hôte).

const Rig = preload("res://scripts/character_rig.gd")
const FX = preload("res://scripts/fx.gd")

const F_CROUCH := 1
const F_SPRINT := 2
const F_GHOST := 4
const F_SEARCH := 8
const F_ALIVE := 16
const F_SIT := 32

var peer_id := 0
var display_name := "Daron"
var outfit: Dictionary = {}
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
var rig: Rig
var _tag: Label3D
var _talk_t := 0.0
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
	var cols: Array[Color] = [Color(0.2, 0.45, 0.85), Color(0.85, 0.3, 0.25), Color(0.3, 0.7, 0.4), Color(0.9, 0.7, 0.2)]
	rig = Rig.new()
	_model.add_child(rig)
	rig.setup(Rig.K.DARON, cols[peer_id % cols.size()], false, outfit)
	rig.footstep.connect(_on_footstep)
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


func _on_footstep(pos: Vector3, strength: float) -> void:
	if sprinting and _model.visible:
		FX.dust_puff(get_parent(), pos, strength)


func set_talking(on: bool) -> void:
	if on:
		_talk_t = 0.35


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
	_talk_t = maxf(0.0, _talk_t - delta)
	_tag.text = ("» " + display_name + " «") if _talk_t > 0.0 else display_name
	_tag.modulate = Color(0.5, 1.0, 0.6) if _talk_t > 0.0 else Color(1, 0.9, 0.5)
	var hs := Vector2(global_position.x - prev.x, global_position.z - prev.z).length() / maxf(delta, 0.001)
	rig.speed = hs if hs > 0.15 else 0.0
	rig.run_override = 1.0 if sprinting else 0.0
	if sitting:
		rig.mode = "sit"
	elif _search:
		rig.mode = "search"
	elif crouching:
		rig.mode = "crouch"
	else:
		rig.mode = "move"
	rig.animate(delta)
