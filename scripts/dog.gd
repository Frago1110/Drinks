extends CharacterBody3D
## Le chien de la maison. Il renifle les cachettes où il y a des bières (un indice !),
## et il flaire les darons qui en portent : il les suit en aboyant, ce qui attire la femme.
## Une caresse [E] le calme un moment.

const Rig = preload("res://scripts/character_rig.gd")
const SFX = preload("res://scripts/sfx.gd")

enum D { WANDER, SNIFF, FOLLOW, BARK, CALM }

var main
var level
var puppet := false
var state: int = D.WANDER
var path: Array[Vector3] = []
var target = null
var sniff_spot = null
var _t := 0.0
var _phase := 0.0
var _decide_t := 0.0
var _bark_t := 0.0
var _state_t := 0.0
var _cool_t := 0.0
var _bark_anim := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_init := false

var _model: Node3D
var _head: Node3D
var _jaw: Node3D
var _tail: Node3D
var _legs: Array = []
var _snd: AudioStreamPlayer3D
var _hearts: CPUParticles3D

const SPEED_WALK := 1.7
const SPEED_RUN := 3.6


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	set_meta("interact_obj", self)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.36, 0.55, 0.8)
	cs.shape = sh
	cs.position.y = 0.3
	add_child(cs)
	_build()
	_snd = AudioStreamPlayer3D.new()
	_snd.stream = SFX.dog_bark()
	_snd.unit_size = 6.0
	_snd.max_distance = 30.0
	_snd.volume_db = -4.0
	_snd.position.y = 0.5
	add_child(_snd)


# ---------------------------------------------------------------- modèle low-poly

func _m(parent: Node3D, kind: String, a: float, b: float, c: float, pos: Vector3, col: Color, segs := 7, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Rig._lp(kind, a, b, c, segs)
	mi.material_override = Rig.lp_mat(col)
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build() -> void:
	var brown := Color(0.6, 0.38, 0.2)
	var white := Color(0.95, 0.93, 0.88)
	var dark := Color(0.12, 0.1, 0.1)
	_model = Node3D.new()
	add_child(_model)
	# corps
	_m(_model, "sph", 0.2, 0, 0, Vector3(0, 0.42, 0), brown, 8, Vector3(0.95, 0.85, 1.8))
	_m(_model, "sph", 0.15, 0, 0, Vector3(0, 0.38, -0.18), white, 7, Vector3(0.9, 0.8, 1.2))
	# collier rouge
	_m(_model, "cyl", 0.12, 0.12, 0.04, Vector3(0, 0.52, -0.3), Color(0.85, 0.15, 0.15), 8, Vector3.ONE, Vector3(1.2, 0, 0))
	# tête
	_head = Node3D.new()
	_head.position = Vector3(0, 0.6, -0.36)
	_model.add_child(_head)
	_m(_head, "sph", 0.13, 0, 0, Vector3(0, 0.03, 0), brown, 8, Vector3(1.0, 0.95, 1.05))
	_m(_head, "box", 0.12, 0.09, 0.15, Vector3(0, -0.02, -0.14), white)
	_m(_head, "sph", 0.03, 0, 0, Vector3(0, 0.02, -0.22), dark, 6)
	for sx in [-1.0, 1.0]:
		_m(_head, "sph", 0.022, 0, 0, Vector3(sx * 0.06, 0.07, -0.1), dark, 5)
		var ear := _m(_head, "box", 0.06, 0.15, 0.03, Vector3(sx * 0.12, 0.0, 0.02), brown.darkened(0.25), 0, Vector3.ONE, Vector3(0, 0, sx * 0.25))
		ear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.06, -0.08)
	_head.add_child(_jaw)
	_m(_jaw, "box", 0.09, 0.03, 0.12, Vector3(0, 0, -0.06), white.darkened(0.08))
	# queue
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.5, 0.34)
	_model.add_child(_tail)
	_m(_tail, "cyl", 0.02, 0.035, 0.24, Vector3(0, 0.1, 0.03), brown, 6, Vector3.ONE, Vector3(-0.5, 0, 0))
	_m(_tail, "sph", 0.03, 0, 0, Vector3(0, 0.21, 0.09), white, 5)
	# pattes
	for p in [Vector3(-0.1, 0.36, -0.22), Vector3(0.1, 0.36, -0.22), Vector3(-0.1, 0.36, 0.22), Vector3(0.1, 0.36, 0.22)]:
		var leg := Node3D.new()
		leg.position = p
		_model.add_child(leg)
		_m(leg, "cyl", 0.035, 0.045, 0.34, Vector3(0, -0.17, 0), brown, 6)
		_m(leg, "sph", 0.045, 0, 0, Vector3(0, -0.34, -0.02), white, 5, Vector3(1, 0.7, 1.3))
		_legs.append(leg)
	_hearts = CPUParticles3D.new()
	_hearts.emitting = false
	_hearts.amount = 6
	_hearts.lifetime = 1.4
	_hearts.position = Vector3(0, 0.9, -0.3)
	_hearts.direction = Vector3(0, 1, 0)
	_hearts.spread = 25.0
	_hearts.initial_velocity_min = 0.3
	_hearts.initial_velocity_max = 0.6
	_hearts.gravity = Vector3.ZERO
	var hm := Rig._lp("sph", 0.04, 0, 0, 5)
	_hearts.mesh = hm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.3, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.4)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hearts.material_override = mat
	add_child(_hearts)


# ---------------------------------------------------------------- interaction (caresser)

func can_interact() -> bool:
	return state != D.CALM


func interact_text() -> String:
	return "Caresser le chien"


func pet() -> void:
	if Net.is_online() and not Net.is_host():
		main._net_dog_pet.rpc_id(1)
		return
	_calm()


func _calm() -> void:
	state = D.CALM
	_state_t = 20.0
	path.clear()
	target = null
	_hearts.emitting = true
	if main:
		main.hud.flash_msg("Le chien est tout content : il te laisse tranquille un moment.", Color(1, 0.7, 0.8), 2.5)


# ---------------------------------------------------------------- IA (hôte / solo)

func _physics_process(delta: float) -> void:
	_t += delta
	if puppet:
		var prev := global_position
		global_position = global_position.lerp(_net_pos, clampf(delta * 12.0, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 12.0, 0.0, 1.0))
		velocity = (global_position - prev) / maxf(delta, 0.001)
		if state == D.BARK:
			_bark_t -= delta
			if _bark_t <= 0.0:
				_bark_t = 1.3
				_snd.play()
				get_tree().create_timer(0.7).timeout.connect(_snd.stop)
				_bark_anim = 0.35
		_animate(delta)
		return
	if main == null or not main.is_playing():
		velocity = Vector3.ZERO
		_animate(delta)
		return
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0
	_cool_t = maxf(0.0, _cool_t - delta)
	_decide_t -= delta
	if _decide_t <= 0.0:
		_decide_t = 0.4
		_decide()
	match state:
		D.WANDER:
			if _follow(SPEED_WALK, delta):
				if sniff_spot:
					state = D.SNIFF
					_state_t = randf_range(4.0, 7.0)
				else:
					_wander()
		D.SNIFF:
			_stop()
			if sniff_spot and is_instance_valid(sniff_spot):
				_face(sniff_spot.global_position - global_position, delta)
			_state_t -= delta
			if _state_t <= 0.0 or (sniff_spot and (not sniff_spot.has_beer or sniff_spot.searched)):
				_wander()
		D.FOLLOW:
			if not _valid(target):
				_wander()
			else:
				var goal: Vector3 = _goal_of(target)
				var d := _flat(goal)
				if d < 1.5:
					state = D.BARK
					_state_t = 12.0
					_bark_t = 0.2
					_stop()
				else:
					if path.is_empty() or _bark_t <= 0.0:
						_go_to(goal)
						_bark_t = 0.5
					_bark_t -= delta
					_follow(SPEED_RUN, delta)
		D.BARK:
			_stop()
			if not _valid(target):
				_wander()
			else:
				var goal: Vector3 = _goal_of(target)
				_face(target.global_position - global_position, delta)
				if _flat(goal) > 2.6:
					state = D.FOLLOW
					path.clear()
				_bark_t -= delta
				if _bark_t <= 0.0:
					_bark_t = 1.3
					_bark()
				_state_t -= delta
				if _state_t <= 0.0:
					_cool_t = 10.0
					_wander()
		D.CALM:
			_stop()
			_state_t -= delta
			if _state_t <= 0.0:
				_hearts.emitting = false
				_cool_t = 6.0
				_wander()
	move_and_slide()
	_animate(delta)


func _decide() -> void:
	if state == D.CALM or state == D.BARK or _cool_t > 0.0:
		return
	# un daron qui porte des bières pas trop loin ? il le flaire !
	var best = null
	var bd := 7.5
	for t in main.dog_targets():
		var d := _flat(t.global_position)
		if d < bd:
			bd = d
			best = t
	if best != null:
		if state != D.FOLLOW or target != best:
			target = best
			state = D.FOLLOW
			path.clear()
	elif state == D.FOLLOW:
		_wander()


func _valid(t) -> bool:
	return t != null and is_instance_valid(t) and t.enabled and main.dog_has_beers(t)


## Là où il faut aller : devant la cachette si le daron s'est caché, sinon le daron.
func _goal_of(t) -> Vector3:
	if t.hidden_in:
		return t.hidden_in.exit_position()
	return t.global_position


func _bark() -> void:
	_snd.pitch_scale = randf_range(0.95, 1.1)
	_snd.play()
	get_tree().create_timer(0.7).timeout.connect(_snd.stop)
	_bark_anim = 0.35
	if main:
		for w in main.wives:
			if not w.is_teen:
				w.hear(global_position, 11.0)


func _wander() -> void:
	state = D.WANDER
	target = null
	sniff_spot = null
	var spots: Array = []
	for sp in level.spots:
		if sp.has_beer and not sp.searched and level.is_unlocked(sp.room):
			spots.append(sp)
	if not spots.is_empty() and randf() < 0.65:
		sniff_spot = spots.pick_random()
		_go_to(sniff_spot.exit_position())
	else:
		_go_to(level.room_center(level.random_room([])))


func _go_to(p: Vector3) -> void:
	path.clear()
	var np: PackedVector3Array = level.nav_path(global_position, p)
	for i in range(1, np.size()):
		path.append(np[i])
	if path.is_empty():
		path.append(p)


func _follow(speed: float, delta: float) -> bool:
	while not path.is_empty():
		var to := path[0] - global_position
		var dy := absf(to.y)
		to.y = 0.0
		if to.length() < 0.3 and dy < 1.2:
			path.pop_front()
			continue
		var dir := to.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		_face(dir, delta)
		return false
	_stop()
	return true


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _face(dir: Vector3, delta: float) -> void:
	if Vector2(dir.x, dir.z).length_squared() < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(8.0 * delta, 0.0, 1.0))


func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() + maxf(0.0, absf(p.y - global_position.y) - 0.6) * 3.0


# ---------------------------------------------------------------- animation

func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_phase += delta * hs * 7.0
	var amp := clampf(hs / 2.0, 0.0, 1.0)
	var s := sin(_phase)
	for i in 4:
		# pattes en diagonale : avant gauche + arrière droite ensemble
		var sg := 1.0 if (i == 0 or i == 3) else -1.0
		_legs[i].rotation.x = s * sg * 0.7 * amp
	_model.position.y = absf(sin(_phase)) * 0.03 * amp
	var sit := state == D.CALM
	_model.rotation.x = lerpf(_model.rotation.x, 0.35 if sit else 0.0, clampf(delta * 6.0, 0.0, 1.0))
	if sit:
		_legs[2].rotation.x = -1.2
		_legs[3].rotation.x = -1.2
	var wag := 14.0 if (sit or state == D.BARK) else 6.0
	_tail.rotation.y = sin(_t * wag) * 0.6
	var sniff := state == D.SNIFF
	var hx := 0.5 + sin(_t * 9.0) * 0.08 if sniff else 0.0
	_bark_anim = maxf(0.0, _bark_anim - delta)
	if _bark_anim > 0.0:
		hx = -0.35
	_head.rotation.x = lerpf(_head.rotation.x, hx, clampf(delta * 10.0, 0.0, 1.0))
	_jaw.rotation.x = 0.5 if _bark_anim > 0.15 else 0.0


# ---------------------------------------------------------------- réseau (clients)

func net_apply(pos: Vector3, yaw: float, st: int) -> void:
	_net_pos = pos
	_net_yaw = yaw
	state = st
	_hearts.emitting = st == D.CALM
	if not _net_init:
		_net_init = true
		global_position = pos
