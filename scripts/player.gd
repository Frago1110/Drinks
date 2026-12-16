extends CharacterBody3D
## Le daron, en vue à la première personne.

signal searched_spot(spot: Node, found: bool)
signal hid(spot: Node)
signal unhid(spot: Node)
signal interacted(obj: Node)

const MU = preload("res://scripts/mesh_util.gd")
const FX = preload("res://scripts/fx.gd")
const Rig = preload("res://scripts/character_rig.gd")
const HidingSpot = preload("res://scripts/hiding_spot.gd")

const WALK_SPEED := 3.4
const SPRINT_SPEED := 5.8
const CROUCH_SPEED := 1.7
const GRAVITY := 18.0
const STAND_EYE := 1.6
const CROUCH_EYE := 1.0
const SIT_EYE := 1.1
const MOUSE_SENS := 0.0022

var enabled := false
var sitting := false
var crouching := false
var sprinting := false
var exhausted := false
var stamina := 1.0
var search_progress := 0.0
var aimed_spot: HidingSpot = null
var beer_count := 0

var head: Node3D
var camera: Camera3D
var ray: RayCast3D
var locked_round := 0
## Objet interactif visé (bébé, objet à ramasser) : un Node avec interact_text()
var aimed_obj: Node = null
# Atouts
var ghost := false
var inf_stamina := false
var noise_mult := 1.0
var hand: Node3D
## Corps du daron (ventre, jambes, ceinture à bières) visible en regardant vers le bas
var body: Rig
var belt: Node3D
var _belt_slots: Array[Node3D] = []
var _sleeves: Array[MeshInstance3D] = []
var _stash_arm: Node3D
var _stash_tw: Tween
var _bob_t := 0.0
var _eye_h := STAND_EYE
var _arm_l: Node3D
var _arm_r: Node3D
var _arms_t := 0.0
var _arms_out := 0.0

# Cachette
var hidden_in: HidingSpot = null
var hide_cam: Camera3D
var _hide_yaw := 0.0
var _hide_pitch := 0.0
var _hide_cooldown := 0.0
var fov_override := -1.0

# Bruit (en mètres : distance à laquelle on t'entend)
const NOISE_MAX := 11.0
var noise := 0.0
var _noise_spike := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.875, 0)
	add_child(cs)

	head = Node3D.new()
	head.position.y = STAND_EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.near = 0.03
	head.add_child(camera)
	camera.make_current()

	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.3)
	ray.collision_mask = 1 | 8
	camera.add_child(ray)

	hand = Node3D.new()
	hand.position = Vector3(0.3, -0.27, -0.48)
	camera.add_child(hand)

	_arm_l = _make_arm(-1.0)
	_arm_r = _make_arm(1.0)
	_build_belt()
	_stash_arm = _make_arm(1.0)
	Progress.outfit_changed.connect(refresh_outfit)


func _make_arm(side: float) -> Node3D:
	# Bras du daron (manche de maillot + avant-bras + main) visibles pendant la fouille
	var arm := Node3D.new()
	arm.position = Vector3(0.22 * side, -0.75, -0.25)
	arm.visible = false
	camera.add_child(arm)
	var skin := Color(0.92, 0.72, 0.58)
	var sleeve := MU.cyl(arm, 0.05, 0.16, Vector3(0, 0, 0.02), Progress.outfit()["shirt"], 0.055, 10)
	_sleeves.append(sleeve)
	sleeve.rotation.x = PI * 0.5
	var fore := MU.cyl(arm, 0.035, 0.28, Vector3(0, 0, -0.18), skin, 0.042, 10)
	fore.rotation.x = PI * 0.5
	var palm := MU.box(arm, Vector3(0.075, 0.035, 0.09), Vector3(0, -0.005, -0.36), skin)
	palm.rotation.z = 0.3 * side
	for f in 3:
		MU.box(arm, Vector3(0.016, 0.016, 0.05), Vector3(-0.025 + f * 0.025, -0.01, -0.42), skin.darkened(0.05))
	MU.box(arm, Vector3(0.016, 0.016, 0.04), Vector3(-0.045 * side, 0.0, -0.37), skin.darkened(0.05))
	return arm


## Souris : lue dans _input (avant l'interface) pour qu'aucun élément d'interface ne la bloque.
func _input(event: InputEvent) -> void:
	if not enabled or sitting:
		return
	var mm := event as InputEventMouseMotion
	if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * Settings.sensitivity
		_look(mm.relative.x * sens, mm.relative.y * sens)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or sitting:
		return
	# Pavé tactile : glisser à deux doigts pour tourner la caméra
	var pan := event as InputEventPanGesture
	if pan:
		var ps := 0.045 * Settings.touchpad_sens
		_look(pan.delta.x * ps, pan.delta.y * ps)


## Tourne la caméra (dx, dy en radians, dy positif = regarder vers le bas).
func _look(dx: float, dy: float) -> void:
	if Settings.invert_y:
		dy = -dy
	if hidden_in:
		_hide_yaw = clampf(_hide_yaw - dx, -0.7, 0.7)
		_hide_pitch = clampf(_hide_pitch - dy, -0.45, 0.35)
		hide_cam.rotation = Vector3(_hide_pitch, PI + _hide_yaw, 0)
		return
	rotate_y(-dx)
	head.rotation.x = clampf(head.rotation.x - dy, -1.45, 1.45)


func _physics_process(delta: float) -> void:
	var target_fov := fov_override if fov_override > 0.0 else Settings.fov
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))
	if sitting:
		return
	# Caméra au clavier (flèches par défaut)
	if enabled:
		var kx := Input.get_axis("look_left", "look_right")
		var ky := Input.get_axis("look_up", "look_down")
		if kx != 0.0 or ky != 0.0:
			var spd := 2.4 * Settings.key_look_speed * delta
			_look(kx * spd, ky * spd * 0.7)
	_hide_cooldown = maxf(0.0, _hide_cooldown - delta)
	_update_noise(delta)
	if hidden_in:
		velocity = Vector3.ZERO
		search_progress = 0.0
		_update_arms(delta)
		if enabled and _hide_cooldown <= 0.0 and Input.is_action_just_pressed("hide"):
			exit_hide()
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var input_dir := Vector2.ZERO
	if enabled:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	crouching = enabled and Input.is_action_pressed("crouch")
	if search_progress > 0.0:
		input_dir = Vector2.ZERO

	var wants_sprint := enabled and Input.is_action_pressed("sprint") and not crouching and input_dir.length() > 0.1
	if exhausted and stamina > 0.35:
		exhausted = false
	sprinting = wants_sprint and not exhausted and stamina > 0.0
	if sprinting and not inf_stamina:
		stamina = maxf(0.0, stamina - 0.28 * delta)
		if stamina <= 0.0:
			exhausted = true
	else:
		stamina = minf(1.0, stamina + 0.16 * delta)

	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	var dir := transform.basis * Vector3(input_dir.x, 0, input_dir.y)
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	var k := clampf(12.0 * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, dir.x * speed, k)
	velocity.z = lerpf(velocity.z, dir.z * speed, k)
	move_and_slide()

	# Caméra : accroupi + balancement de marche
	var target_eye := CROUCH_EYE if crouching else STAND_EYE
	_eye_h = lerpf(_eye_h, target_eye, clampf(10.0 * delta, 0.0, 1.0))
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if hspeed > 0.3 and is_on_floor():
		var prev_b := _bob_t
		_bob_t += delta * hspeed * 2.4
		# poussière soulevée à chaque foulée quand on court
		if sprinting and int(prev_b / PI) != int(_bob_t / PI):
			var fwd := -global_transform.basis.z
			FX.dust_puff(get_parent(), global_position + fwd * 0.6 + Vector3(0, 0.02, 0), 1.3)
	var amp := minf(hspeed / WALK_SPEED, 1.6)
	head.position.y = _eye_h + sin(_bob_t * 2.0) * 0.035 * amp
	head.position.x = cos(_bob_t) * 0.025 * amp

	_update_search(delta)
	_update_arms(delta)


func _update_arms(delta: float) -> void:
	var target := 1.0 if search_progress > 0.0 else 0.0
	_arms_out = move_toward(_arms_out, target, delta * 6.0)
	var arms_visible := _arms_out > 0.01
	_arm_l.visible = arms_visible
	_arm_r.visible = arms_visible
	if not arms_visible:
		camera.position = Vector3.ZERO
		return
	_arms_t += delta * 14.0
	var e := ease(_arms_out, 0.4)
	for i in 2:
		var arm: Node3D = _arm_l if i == 0 else _arm_r
		var side := -1.0 if i == 0 else 1.0
		var phase := _arms_t + (PI if i == 1 else 0.0)
		var base := Vector3(0.17 * side, lerpf(-0.7, -0.26, e), lerpf(-0.2, -0.3, e))
		arm.position = base + Vector3(sin(phase * 0.5) * 0.03 * side, sin(phase) * 0.05, cos(phase) * 0.06) * e
		arm.rotation = Vector3(-0.35 + sin(phase) * 0.25, -0.15 * side, sin(phase * 0.5) * 0.2 * side) * e
	# légère secousse de caméra pendant qu'on fouille
	camera.position = Vector3(sin(_arms_t * 1.7) * 0.008, sin(_arms_t * 2.3) * 0.01, 0) * e


func _update_search(delta: float) -> void:
	var spot: HidingSpot = null
	if enabled and ray.is_colliding():
		var c := ray.get_collider()
		if c is HidingSpot:
			spot = c as HidingSpot
	locked_round = 0
	aimed_obj = null
	if enabled and ray.is_colliding() and spot == null:
		var lc := ray.get_collider()
		if lc and lc.has_meta("unlock_round"):
			locked_round = int(lc.get_meta("unlock_round"))
		if lc and lc.has_meta("interact_obj"):
			var o: Node = lc.get_meta("interact_obj")
			if is_instance_valid(o) and o.call("can_interact"):
				aimed_obj = o
				if Input.is_action_just_pressed("interact"):
					interacted.emit(o)
	if spot != aimed_spot:
		aimed_spot = spot
		search_progress = 0.0
	if spot and spot.can_hide and enabled and _hide_cooldown <= 0.0 and Input.is_action_just_pressed("hide"):
		enter_hide(spot)
		return
	if spot == null or spot.searched or not enabled:
		search_progress = 0.0
		return
	if Input.is_action_pressed("interact"):
		search_progress += delta / spot.search_time
		spot.search_tick(delta, search_progress)
		if search_progress >= 1.0:
			search_progress = 0.0
			var found := spot.search()
			if found:
				spot.play_found_fx(hand)
			else:
				spot.play_empty_fx()
			searched_spot.emit(spot, found)
	else:
		search_progress = 0.0


func get_prompt_text() -> String:
	if not enabled:
		return ""
	if hidden_in:
		return "Caché %s  -  [%s] sortir" % [hidden_in.hide_label(), Settings.key_name("hide")]
	if aimed_spot == null:
		if aimed_obj:
			return "[%s] %s" % [Settings.key_name("interact"), aimed_obj.call("interact_text")]
		if locked_round > 0:
			return "Porte fermée à clé"
		return ""
	var t := ""
	if aimed_spot.searched:
		t = "Déjà fouillé : %s" % aimed_spot.display_name
	else:
		t = "[%s] Fouiller %s" % [Settings.key_name("interact"), aimed_spot.display_name]
	if aimed_spot.can_hide:
		t += "     [%s] Se cacher %s" % [Settings.key_name("hide"), aimed_spot.hide_label()]
	return t


# ---------------------------------------------------------------- cachette

func enter_hide(spot: HidingSpot) -> void:
	finish_stash()
	hidden_in = spot
	_hide_cooldown = 0.6
	search_progress = 0.0
	velocity = Vector3.ZERO
	crouching = false
	sprinting = false
	_hide_yaw = 0.0
	_hide_pitch = -0.05
	global_position = spot.exit_position()
	hide_cam = Camera3D.new()
	hide_cam.near = 0.02
	hide_cam.fov = Settings.fov
	spot.add_child(hide_cam)
	hide_cam.position = spot.hide_cam_local
	hide_cam.rotation = Vector3(_hide_pitch, PI, 0)
	hide_cam.make_current()
	hand.visible = false
	spot.peek_open()
	make_noise(1.5 if spot.hide_kind == "lit" else 4.5)
	hid.emit(spot)


func exit_hide() -> void:
	if hidden_in == null:
		return
	var spot := hidden_in
	hidden_in = null
	_hide_cooldown = 0.6
	spot.peek_open()
	make_noise(1.5 if spot.hide_kind == "lit" else 4.5)
	global_position = spot.exit_position()
	rotation.y = spot.global_rotation.y + PI
	head.rotation.x = 0.0
	camera.make_current()
	if is_instance_valid(hide_cam):
		hide_cam.queue_free()
	hide_cam = null
	hand.visible = true
	unhid.emit(spot)


func force_unhide() -> void:
	if hidden_in:
		exit_hide()


## Tourne la tête vers un point (jumpscare).
func look_at_point(p: Vector3) -> void:
	var to := p - get_head_position()
	rotation.y = atan2(-to.x, -to.z)
	var flat := Vector2(to.x, to.z).length()
	head.rotation.x = clampf(atan2(to.y, flat), -1.2, 1.2)


func _target_noise() -> float:
	if not enabled or hidden_in:
		return 0.0
	if search_progress > 0.0:
		var loud := aimed_spot != null and aimed_spot.size.y > 1.2
		return 5.0 if loud else 3.5
	var hs := Vector2(velocity.x, velocity.z).length()
	if hs < 0.3:
		return 0.0
	if crouching:
		return 1.0 * clampf(hs / CROUCH_SPEED, 0.0, 1.0)
	if sprinting:
		return 10.0
	return 4.0 * clampf(hs / WALK_SPEED, 0.3, 1.0)


## Ajoute un bruit ponctuel (porte d'armoire, etc.).
func make_noise(radius: float) -> void:
	_noise_spike = maxf(_noise_spike, radius)


func _update_noise(delta: float) -> void:
	var target := maxf(_target_noise(), _noise_spike)
	_noise_spike = maxf(0.0, _noise_spike - delta * 6.0)
	# monte vite, redescend doucement
	var k := 10.0 if target > noise else 3.0
	noise = lerpf(noise, target, clampf(k * delta, 0.0, 1.0))
	if noise < 0.05:
		noise = 0.0


func get_noise_radius() -> float:
	if ghost:
		return 0.0
	return noise * noise_mult


func get_head_position() -> Vector3:
	return head.global_position


func sit_on_couch(pos: Vector3) -> void:
	finish_stash()
	sitting = true
	enabled = false
	crouching = false
	sprinting = false
	velocity = Vector3.ZERO
	search_progress = 0.0
	aimed_spot = null
	force_unhide()
	fov_override = -1.0
	global_position = pos
	rotation.y = 0.0
	hand.visible = false
	_arms_out = 0.0
	head.rotation.x = -0.06
	_eye_h = SIT_EYE
	head.position = Vector3(0, SIT_EYE, 0)


func stand_at(pos: Vector3, yaw: float) -> void:
	force_unhide()
	fov_override = -1.0
	sitting = false
	hand.visible = true
	velocity = Vector3.ZERO
	global_position = pos
	rotation.y = yaw
	head.rotation.x = 0.0
	_eye_h = STAND_EYE
	head.position = Vector3(0, STAND_EYE, 0)
	stamina = 1.0
	exhausted = false
	search_progress = 0.0


## Termine tout de suite le rangement en cours (fin de round, assis, caché...).
func finish_stash() -> void:
	if _stash_tw and _stash_tw.is_valid():
		_stash_tw.custom_step(10.0)
		_stash_tw.kill()
	if _stash_arm:
		_stash_arm.visible = false


func clear_beers() -> void:
	beer_count = 0
	finish_stash()
	for sl in _belt_slots:
		for ch in sl.get_children():
			if ch.name == "can":
				ch.queue_free()


## Une bière trouvée : elle arrive dans la main, puis le daron la range dans sa ceinture.
func add_beer() -> void:
	beer_count += 1
	var idx := beer_count - 1
	if idx >= _belt_slots.size() or not is_inside_tree():
		return
	var slot: Node3D = _belt_slots[idx]
	if _stash_tw and _stash_tw.is_valid():
		_stash_tw.custom_step(10.0)
	# canette dans la main (bras droit qui entre dans le champ)
	var can := _make_can()
	_stash_arm.add_child(can)
	can.position = Vector3(0.0, 0.07, -0.37)
	_stash_arm.visible = true
	_stash_arm.position = Vector3(0.2, -0.5, -0.05)
	_stash_arm.rotation = Vector3(0.35, 0, 0)
	FX.beer_foam(can, Vector3(0, 0.07, 0), 12)
	_stash_tw = create_tween()
	# on la montre fièrement...
	_stash_tw.tween_property(_stash_arm, "position", Vector3(0.18, -0.3, -0.12), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stash_tw.parallel().tween_property(_stash_arm, "rotation", Vector3(0.15, 0.25, -0.15), 0.22)
	_stash_tw.tween_interval(0.25)
	# ...puis la main descend vers la taille
	_stash_tw.tween_property(_stash_arm, "position", Vector3(0.14, -0.85, 0.08), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_stash_tw.parallel().tween_property(_stash_arm, "rotation", Vector3(-0.9, 0.1, 0.1), 0.32)
	_stash_tw.tween_callback(_put_in_belt.bind(can, slot))
	_stash_tw.tween_callback(func(): _stash_arm.visible = false)


func _put_in_belt(can: Node3D, slot: Node3D) -> void:
	if not is_instance_valid(can) or not is_instance_valid(slot):
		return
	can.get_parent().remove_child(can)
	slot.add_child(can)
	can.name = "can"
	can.position = Vector3(0, 0.03, 0)
	can.rotation = Vector3.ZERO
	can.scale = Vector3(1.3, 0.7, 1.3)
	var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(can, "scale", Vector3.ONE, 0.45)
	tw.parallel().tween_property(can, "position", Vector3.ZERO, 0.25)
	make_noise(0.8)


func _make_can() -> Node3D:
	var can := Node3D.new()
	MU.cyl(can, 0.033, 0.12, Vector3.ZERO, Color(0.9, 0.7, 0.15), -1.0, 10)
	MU.cyl(can, 0.034, 0.045, Vector3.ZERO, Color(0.75, 0.12, 0.1), -1.0, 10)
	MU.cyl(can, 0.026, 0.012, Vector3(0, 0.065, 0), Color(0.8, 0.8, 0.82), -1.0, 10)
	return can


func _build_belt() -> void:
	# Le corps complet du daron (même modèle que les autres joueurs), sans la tête ni les bras :
	# la caméra est dans sa tête et les bras de la vue sont gérés à part.
	body = Rig.new()
	body.name = "Corps"
	add_child(body)
	body.setup(Rig.K.DARON, Color(0.3, 0.6, 0.85), true, Progress.outfit())
	body.position.z = 0.13
	body.neck.visible = false
	for u in body.upper:
		u.visible = false
	_no_shadow(body)
	belt = body.spine
	# ceinture qui fait le tour du ventre + passants : on remplit à partir de la boucle,
	# alternativement à droite et à gauche
	var leather := Color(0.36, 0.22, 0.12)
	var by := 0.1
	var strap := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.262
	tor.outer_radius = 0.29
	tor.rings = 20
	tor.ring_segments = 4
	strap.mesh = tor
	strap.scale = Vector3(1.0, 1.8, 0.91)
	strap.position = Vector3(0, by, -0.05)
	strap.material_override = MU.mat(leather, 0.7)
	strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt.add_child(strap)
	for k in 18:
		var side := 1.0 if k % 2 == 0 else -1.0
		var a := side * deg_to_rad(20.0 + (k / 2) * 18.0)
		var sl := Node3D.new()
		sl.position = Vector3(sin(a) * 0.305, by, -0.05 - cos(a) * 0.28)
		sl.rotation = Vector3(-0.3, -a, 0)
		belt.add_child(sl)
		var loop := MU.box(sl, Vector3(0.08, 0.03, 0.012), Vector3(0, -0.01, -0.036), leather.darkened(0.15), 0.7)
		loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_belt_slots.append(sl)
	# boucle dorée
	var buckle := MU.box(belt, Vector3(0.1, 0.07, 0.02), Vector3(0, by, -0.05 - 0.268), Color(0.95, 0.78, 0.3), 0.3)
	buckle.rotation.x = -0.3


## Tenue changée dans la boutique : on reconstruit le corps (en gardant les canettes rangées).
func refresh_outfit() -> void:
	var shirt: Color = Progress.outfit()["shirt"]
	for sl in _sleeves:
		if is_instance_valid(sl):
			sl.material_override = MU.mat(shirt)
	if body:
		remove_child(body)
		body.queue_free()
	body = null
	_belt_slots.clear()
	_build_belt()
	level_layers_hint()
	for i in mini(beer_count, _belt_slots.size()):
		var can := _make_can()
		can.name = "can"
		_belt_slots[i].add_child(can)


## Le corps doit être sur les deux calques de rendu (rez-de-chaussée et étage).
func level_layers_hint() -> void:
	if body:
		_set_layers_rec(body, 3)


func _set_layers_rec(n: Node, mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = mask
	for c in n.get_children():
		_set_layers_rec(c, mask)


func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)


func _process(delta: float) -> void:
	if body == null:
		return
	body.visible = hidden_in == null
	var hs := Vector2(velocity.x, velocity.z).length()
	body.speed = hs if hs > 0.2 and not sitting else 0.0
	body.run_override = 1.0 if sprinting else 0.0
	if sitting:
		body.mode = "sit"
	elif crouching:
		body.mode = "crouch"
	else:
		body.mode = "move"
	# accroupi : le buste penche en avant, on recule un peu le corps pour ne pas avoir la caméra dedans
	body.position.z = lerpf(body.position.z, 0.3 if crouching else (0.2 if sitting else 0.13), clampf(delta * 10.0, 0.0, 1.0))
	body.animate(delta)
