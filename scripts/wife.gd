extends CharacterBody3D
## La femme du daron (ou la belle-mère) : patrouille, se méfie, poursuit,
## vérifie les cachettes et fait peur.

signal caught_player
signal said(speaker: String, text: String)
signal chase_started
signal lost_player
signal distract_arrived(w)
signal distract_done(w, kind: String)
## L'ado : elle ne t'attrape pas, elle te dénonce (position, et la cachette si elle t'a vu y entrer)
signal denounced(pos: Vector3, spot)

const MU = preload("res://scripts/mesh_util.gd")
const SFX = preload("res://scripts/sfx.gd")
const PlayerScript = preload("res://scripts/player.gd")
const LevelScript = preload("res://scripts/level.gd")
const HidingSpot = preload("res://scripts/hiding_spot.gd")
const Rig = preload("res://scripts/character_rig.gd")
const FX = preload("res://scripts/fx.gd")

enum S { IDLE, PATROL, WAIT, LOOK, INVESTIGATE, CHASE, SEARCH, CHECK, CHECK_OPEN, DISTRACT }

const LINES_WIFE := {
	"hear": ["Hein ? C'était quoi ce bruit ?", "Chéri ? C'est toi ?", "J'ai entendu quelque chose..."],
	"look": ["Hmm ?...", "Qu'est-ce que tu fabriques, toi ?", "Chéri... ?"],
	"chase": ["JE T'AI VU !", "REVIENS ICI !", "TU VAS VOIR CE QUE TU VAS PRENDRE !", "PAS DE BIÈRE CE SOIR !"],
	"search": ["Je sais que t'es là...", "Sors de ta cachette, chéri...", "Je vais te trouver...", "Tu peux pas te cacher éternellement..."],
	"check": ["Et là-dedans ?...", "Je t'entends respirer...", "Coucou..."],
	"empty": ["Hmm... personne.", "T'as de la chance.", "La prochaine fois..."],
	"lost": ["Il s'est volatilisé...", "Bon... je reviendrai.", "Tu perds rien pour attendre !", "J'ai dû rêver..."],
	"idle": ["Il a intérêt à rester sur son canapé.", "Il les trouvera jamais, mes cachettes.", "Je l'entends... quelque part.", "Chéri ? T'es toujours devant le match ?"],
	"caught": ["TROUVÉ !"],
	"baby": ["Oh mon bébé ! Qu'est-ce qui se passe ?", "Chuuut, maman arrive !", "Qui t'a pris ta tutute ?!"],
	"comfort": ["Là, là... chuuut...", "Fais dodo, mon cœur...", "Voilà ta tutute, mon chéri."],
	"item": ["C'est quoi ce boucan ?!", "Qui a mis ça là ?", "Encore un de tes gadgets !"],
	"item_done": ["Bon, c'est réglé.", "Pfff... n'importe quoi.", "Je vais finir par devenir folle."],
	"livreur": ["J'arrive ! C'est sûrement mon colis !", "Oui oui, j'arrive !", "Encore un de tes achats en ligne ?"],
	"telephone": ["Allô ? Ah, maman !", "Allô Josiane ? Tu ne devineras jamais...", "Oui... oui... non mais attends..."],
}

const LINES_TEEN := {
	"hear": ["Hein ?", "Papa ?", "C'est quoi ce bruit..."],
	"look": ["Euh... papa ?", "Attends, t'es où là ?"],
	"chase": ["MAMAAAN ! PAPA EST LÀ !", "MAMAN ! IL CHERCHE LES BIÈRES !", "MAMAN ! VIENS VOIR !"],
	"search": ["Bof...", "Il est pas là."],
	"check": ["MAMAN ! IL S'EST CACHÉ LÀ-DEDANS !", "MAMAN ! IL EST DANS LE PLACARD !"],
	"empty": ["Bon."],
	"lost": ["Pfff, il est parti."],
	"idle": ["Trop nul ce match...", "J'ai plus de batterie...", "Mdr cette vidéo", "Quelqu'un a vu mon chargeur ?"],
	"caught": ["Grillé !"],
	"baby": ["Oh non, le petit pleure..."],
	"comfort": ["Chut..."],
	"item": ["C'est quoi ce truc ?"],
	"item_done": ["Bref."],
	"livreur": ["C'est pour moi ?"],
	"telephone": ["Allô ?"],
}

const LINES_MIL := {
	"hear": ["Qui va là ?", "C'est encore lui, je parie..."],
	"look": ["Tiens tiens tiens...", "Je t'ai à l'œil, mon gendre."],
	"chase": ["MA FILLE ! IL EST LÀ !", "VIENS ICI, VAURIEN !"],
	"search": ["Il se cache comme un rat...", "Je vais le trouver, moi."],
	"check": ["Voyons voir là-dedans...", "Je sens l'odeur de la bière..."],
	"empty": ["Pfff... rien.", "Il est malin, le bougre."],
	"lost": ["Il m'a semée, le gredin.", "Mes vieilles jambes..."],
	"idle": ["De mon temps, on regardait pas le foot.", "Quelle poussière dans cette maison..."],
	"caught": ["ATTRAPÉ !"],
	"baby": ["Mon petit-fils pleure !", "J'arrive, mon trésor !"],
	"comfort": ["Mamie est là...", "Chuuut, mon ange..."],
	"item": ["Quel vacarme !", "Qu'est-ce que c'est que ce machin ?"],
	"item_done": ["Voilà, silence.", "Ces jeunes, alors..."],
	"livreur": ["Qui sonne à cette heure-ci ?", "J'y vais, ma fille !"],
	"telephone": ["Allô ? Parlez plus fort !", "Allô, c'est le docteur ?"],
}

var is_mother_in_law := false
var is_teen := false
## Femme incarnée par un joueur (mode « un contre tous ») : l'IA est coupée
var controlled := false
var ctrl_dir := Vector2.ZERO
var ctrl_yaw := 0.0
var ctrl_sprint := false
var stamina := 1.0
var _teen_cool := 0.0
var _yell_t := 0.0
var speed_patrol := 1.6
var speed_chase := 3.3
var view_dist := 7.0
var view_angle := 50.0
var detect_rate := 0.8
var hear_mult := 1.0
var intuition := 0.0
var wait_min := 1.5
var wait_max := 3.5
var check_prob := 0.3

## Cible actuelle (joueur local ou avatar réseau) et toutes les cibles possibles (multijoueur)
var player = null
var targets: Array = []
var level: LevelScript
## Côté client en ligne : la femme ne pense pas, elle rejoue ce que l'hôte envoie
var puppet := false
var frozen := false
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_init := false

var active := false
var state: int = S.IDLE
var path: Array[Vector3] = []
var suspicion := 0.0
var last_seen := Vector3.ZERO
var can_see := false
var time_since_seen := 99.0
var time_since_heard := 99.0
## Délai sans te voir ni t'entendre avant que l'alerte retombe
var calm_delay := 3.0
var wait_timer := 0.0
var look_yaw := 0.0
var investigate_target := Vector3.INF
var idle_talk_timer := 8.0
var check_spot: HidingSpot = null
var _checked: Array = []

var _stuck_timer := 0.0
var _last_pos := Vector3.ZERO
var _walk_t := 0.0
var _last_step_sign := 1.0
var _model: Node3D
var rig: Rig
var _bubble: Label3D
var _mark: Label3D
var _bubble_timer := 0.0
var _steps: AudioStreamPlayer3D
var _creak: AudioStreamPlayer3D
var _scared_mode := false
var _chase_repath := 0.0
var _force_path := 0.0
var _unstick_t := 0.0
var _unstick_dir := Vector3.ZERO
var _probe := SphereShape3D.new()
var _jumpscare := false
## Distraction (bébé qui pleure, objet bruyant)
var distract_pos := Vector3.ZERO
var distract_look := Vector3.ZERO
var distract_timer := 0.0
var distract_kind := ""
var _distract_arrived := false
var _distract_travel := 0.0
var slow_mult := 1.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	_build_model()
	_probe.radius = 0.32
	_steps = AudioStreamPlayer3D.new()
	_steps.stream = SFX.thud()
	_steps.unit_size = 3.0
	_steps.max_distance = 22.0
	_steps.position = Vector3(0, 0.1, 0)
	add_child(_steps)
	_creak = AudioStreamPlayer3D.new()
	_creak.stream = SFX.creak()
	_creak.unit_size = 4.0
	_creak.max_distance = 18.0
	_creak.position = Vector3(0, 1.0, 0)
	add_child(_creak)


func _build_model() -> void:
	_model = Node3D.new()
	add_child(_model)
	_model.scale = Vector3.ONE * (0.92 if is_teen else (0.96 if is_mother_in_law else 1.03))
	rig = Rig.new()
	_model.add_child(rig)
	if is_teen:
		rig.setup(Rig.K.TEEN, Color(0.35, 0.75, 0.55))
	else:
		rig.setup(Rig.K.MIL if is_mother_in_law else Rig.K.WIFE, Color(0.52, 0.27, 0.6) if is_mother_in_law else Color(0.82, 0.22, 0.27))
	rig.footstep.connect(_on_footstep)

	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = int(40 * Settings.text_scale)
	_bubble.pixel_size = 0.004
	_bubble.outline_size = 12
	_bubble.position = Vector3(0, 2.35, 0)
	_bubble.width = 500.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.visible = false
	add_child(_bubble)

	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.font_size = 110
	_mark.pixel_size = 0.004
	_mark.outline_size = 24
	_mark.position = Vector3(0, 2.1, 0)
	_mark.text = ""
	add_child(_mark)


func speaker_name() -> String:
	if is_teen:
		return "Ta fille"
	return "Ta belle-mère" if is_mother_in_law else "Ta femme"


func head_position() -> Vector3:
	return rig.head_global() if rig else global_position + Vector3(0, 1.75, 0)


func activate() -> void:
	active = true
	suspicion = 0.0
	_last_pos = global_position
	idle_talk_timer = randf_range(5.0, 12.0)
	_enter_wait()
	wait_timer = randf_range(0.5, 1.5)


# ---------------------------------------------------------------- boucle

func _physics_process(delta: float) -> void:
	if puppet:
		_puppet_step(delta)
		return
	_pick_target()
	if not active:
		velocity = Vector3.ZERO
		if not _jumpscare:
			_mark.text = ""
		_animate(delta)
		return
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0
	if controlled:
		_controlled_step(delta)
		return

	_update_vision(delta)
	_force_path = maxf(0.0, _force_path - delta)

	var moving := false
	match state:
		S.PATROL:
			moving = true
			if _follow_path(speed_patrol, delta):
				_enter_wait()
		S.INVESTIGATE:
			moving = true
			if _follow_path(speed_patrol * 1.35, delta):
				_enter_search()
		S.WAIT, S.SEARCH:
			_stop()
			wait_timer -= delta
			rotation.y = lerp_angle(rotation.y, look_yaw, clampf(2.5 * delta, 0.0, 1.0))
			if absf(wrapf(look_yaw - rotation.y, -PI, PI)) < 0.15:
				look_yaw = rotation.y + randf_range(-2.4, 2.4)
			if wait_timer <= 0.0:
				if state == S.SEARCH and _maybe_check_nearby():
					pass
				else:
					_new_patrol()
		S.LOOK:
			_stop()
			_face(player.global_position - global_position, delta, 6.0)
			if not can_see:
				wait_timer -= delta
				if wait_timer <= 0.0:
					_investigate(last_seen)
			else:
				wait_timer = 1.6
		S.CHASE:
			moving = true
			var target: Vector3 = player.global_position if can_see else last_seen
			var to := target - global_position
			to.y = 0.0
			if to.length() < 0.45 and not can_see:
				_enter_search()
			elif _direct_clear(target):
				# ligne droite libre : elle fonce
				path.clear()
				var dir := to.normalized()
				velocity.x = dir.x * speed_chase
				velocity.z = dir.z * speed_chase
				_face(dir, delta, 10.0)
			else:
				# un meuble ou un mur entre vous : elle le contourne
				_chase_repath -= delta
				if _chase_repath <= 0.0 or path.is_empty():
					_go_to(target)
					_chase_repath = 0.4
				if _follow_path(speed_chase, delta) and not can_see:
					_enter_search()
		S.CHECK:
			moving = true
			var spd := speed_chase * 0.85 if suspicion >= 1.0 else speed_patrol * 1.4
			if _follow_path(spd, delta):
				state = S.CHECK_OPEN
				wait_timer = 1.1
				if check_spot:
					check_spot.open_doors()
					_creak.play()
		S.DISTRACT:
			if not _distract_arrived:
				moving = true
				_distract_travel += delta
				var fl := Vector2(distract_pos.x - global_position.x, distract_pos.z - global_position.z).length()
				var done := _follow_path(speed_patrol * 1.6, delta)
				if done or (fl < 1.0 and absf(distract_pos.y - global_position.y) < 1.2) or _distract_travel > 20.0:
					_distract_arrived = true
					path.clear()
					_stop()
					distract_arrived.emit(self)
					if distract_kind == "baby":
						_say("comfort", true)
			else:
				_stop()
				_face(distract_look - global_position, delta, 6.0)
				distract_timer -= delta
				if distract_timer <= 0.0:
					_end_distract()
		S.CHECK_OPEN:
			_stop()
			if check_spot:
				_face(check_spot.global_position - global_position, delta, 8.0)
			wait_timer -= delta
			if wait_timer <= 0.0:
				_finish_check()

	if _unstick_t > 0.0:
		# petit pas de côté pour se décoincer d'un meuble
		_unstick_t -= delta
		velocity.x = _unstick_dir.x * speed_patrol
		velocity.z = _unstick_dir.z * speed_patrol
	velocity.x *= slow_mult
	velocity.z *= slow_mult
	move_and_slide()
	_check_catch()
	_check_stuck(delta, moving)
	_animate(delta)
	_update_talk(delta)


func _update_vision(delta: float) -> void:
	if is_teen and _teen_cool > 0.0:
		# elle vient de te dénoncer : elle retourne à son téléphone un moment
		_teen_cool -= delta
		can_see = false
		suspicion = maxf(0.0, suspicion - delta)
		_mark.text = ""
		return
	can_see = _check_sight()
	if can_see:
		time_since_seen = 0.0
		last_seen = player.global_position
		var d := _flat_dist(player.global_position)
		var closeness := 1.0 - clampf(d / view_dist, 0.0, 1.0)
		var rate := detect_rate * (0.5 + closeness * 2.5)
		if player.crouching:
			rate *= 0.55
		if d < 2.0:
			rate *= 3.0
		suspicion = minf(1.0, suspicion + rate * delta)
		if state != S.CHASE and state != S.CHECK and state != S.CHECK_OPEN:
			if suspicion >= 1.0:
				_enter_chase()
			elif state != S.LOOK and suspicion > 0.12:
				_enter_look()
		elif state == S.CHECK or state == S.CHECK_OPEN:
			if suspicion >= 1.0:
				_enter_chase()
	else:
		time_since_seen += delta
		time_since_heard += delta
		var calm := time_since_seen > calm_delay and time_since_heard > calm_delay
		if state == S.CHASE:
			# Elle t'a perdu (ni vu ni entendu depuis un moment) : elle abandonne
			if time_since_seen > calm_delay + 1.5 and time_since_heard > calm_delay:
				_give_up()
		elif state != S.CHECK and state != S.CHECK_OPEN:
			suspicion = maxf(0.0, suspicion - (0.22 if calm else 0.04) * delta)

	_set_angry(state == S.CHASE or state == S.CHECK or state == S.CHECK_OPEN)
	if state == S.CHASE:
		_mark.text = "!"
		_mark.modulate = Color(1, 0.2, 0.15)
	elif suspicion > 0.05:
		_mark.text = "?"
		_mark.modulate = Color(1, 1, 0.3).lerp(Color(1, 0.5, 0.1), suspicion)
	else:
		_mark.text = ""


func _check_sight() -> bool:
	return _sight_of(player)


func _valid_target(t) -> bool:
	return t != null and is_instance_valid(t) and t.enabled


func _sight_of(t) -> bool:
	if not _valid_target(t) or t.hidden_in != null or t.ghost:
		return false
	var eye := head_position() - Vector3(0, 0.05, 0)
	var target: Vector3 = t.get_head_position() - Vector3(0, 0.1, 0)
	var to := target - eye
	var dist := to.length()
	var max_d := view_dist * (1.5 if state == S.CHASE else 1.0)
	if t.crouching and state != S.CHASE:
		max_d *= 0.7
	if state == S.DISTRACT and _distract_arrived:
		max_d *= 0.4
	if dist > max_d:
		return false
	if state != S.CHASE and dist > 1.3:
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length() > 0.01 and rad_to_deg(fwd.angle_to(flat)) > view_angle:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	return hit["collider"] == t


## Multijoueur : elle se concentre sur le daron qu'elle voit (sinon le plus proche).
func _pick_target() -> void:
	if targets.is_empty():
		return
	if state == S.CHASE and _valid_target(player) and player.hidden_in == null:
		return
	if (state == S.CHECK or state == S.CHECK_OPEN) and _valid_target(player):
		return
	var best = null
	var bd := INF
	for t in targets:
		if not _valid_target(t):
			continue
		var d: float = _flat_dist(t.global_position)
		if _sight_of(t):
			d -= 1000.0
		if d < bd:
			bd = d
			best = t
	if best != null:
		player = best


func _direct_clear(target: Vector3) -> bool:
	if _force_path > 0.0 or absf(target.y - global_position.y) > 0.6:
		return false
	# On "lance" une sphère de la taille de son corps vers la cible
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _probe
	params.collision_mask = 1
	var from := global_position + Vector3(0, 0.55, 0)
	params.transform = Transform3D(Basis(), from)
	params.motion = Vector3(target.x, from.y, target.z) - from
	var r := space.cast_motion(params)
	return r.size() > 0 and r[0] >= 0.98


func _check_catch() -> void:
	if is_teen or not active or not _valid_target(player):
		return
	if _flat_dist(player.global_position) < 1.05 and can_see:
		_catch()


func _catch() -> void:
	active = false
	_stop()
	_say("caught", true)
	caught_player.emit()


func _check_stuck(delta: float, moving: bool) -> void:
	var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
	_last_pos = global_position
	if not moving:
		_stuck_timer = 0.0
		return
	if moved < 0.25 * speed_patrol * delta:
		_stuck_timer += delta
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta)
	if _stuck_timer > 0.7:
		_stuck_timer = 0.0
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		_unstick_dir = (fwd.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0) - fwd * 0.6).normalized()
		_unstick_t = 0.45
		if state == S.CHASE:
			_go_to(player.global_position if can_see else last_seen)
			_chase_repath = 0.8
			_force_path = 1.5
		elif state == S.CHECK:
			# coincée : on considère être arrivée
			state = S.CHECK_OPEN
			wait_timer = 1.0
			if check_spot:
				check_spot.open_doors()
		else:
			_new_patrol()


# ---------------------------------------------------------------- états

func _enter_wait() -> void:
	state = S.WAIT
	wait_timer = randf_range(wait_min, wait_max)
	look_yaw = rotation.y + randf_range(-2.0, 2.0)


func _enter_look() -> void:
	state = S.LOOK
	wait_timer = 1.6
	_say("look")


func _enter_chase() -> void:
	if is_teen:
		_denounce(player.global_position if player else global_position, null)
		return
	var was_chasing := state == S.CHASE
	if check_spot:
		check_spot.close_doors()
		check_spot = null
	state = S.CHASE
	suspicion = 1.0
	if not was_chasing:
		_say("chase", true)
		chase_started.emit()


## Pilotée par un joueur : déplacement, course limitée par l'endurance, attrape au contact.
func _controlled_step(delta: float) -> void:
	var run := ctrl_sprint and stamina > 0.05 and ctrl_dir.length() > 0.1
	stamina = clampf(stamina + (-0.22 if run else 0.14) * delta, 0.0, 1.0)
	var spd := 4.4 if run else 2.5
	var b := Basis(Vector3.UP, ctrl_yaw)
	var dir := b * Vector3(ctrl_dir.x, 0, ctrl_dir.y)
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	rotation.y = ctrl_yaw
	state = S.CHASE if run else S.PATROL
	suspicion = 1.0 if run else 0.0
	_set_angry(run)
	_mark.text = ""
	move_and_slide()
	# attrape au contact (pas à travers les meubles)
	for t in targets:
		if _valid_target(t) and t.hidden_in == null and not t.ghost and _flat_dist(t.global_position) < 1.0:
			player = t
			can_see = true
			_catch()
			break
	_animate(delta)


## Le joueur-femme ouvre la cachette devant elle : si un daron est dedans, il est attrapé.
func controlled_open(spots: Array) -> String:
	var fwd := -Basis(Vector3.UP, ctrl_yaw).z
	var best: HidingSpot = null
	var bd := 2.0
	for sp in spots:
		var to: Vector3 = sp.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < bd and (d < 0.6 or rad_to_deg(fwd.angle_to(to.normalized())) < 60.0):
			bd = d
			best = sp
	if best == null:
		return ""
	best.peek_open(0.9)
	_creak.play()
	for t in targets:
		if _valid_target(t) and t.hidden_in == best:
			player = t
			can_see = true
			_catch()
			return "caught"
	return "empty"


func _denounce(pos: Vector3, spot) -> void:
	if _teen_cool > 0.0:
		return
	_say("chase", true)
	_teen_cool = 9.0
	_yell_t = 2.2
	suspicion = 0.0
	_enter_wait()
	wait_timer = 3.0
	denounced.emit(pos, spot)


## Alertée par quelqu'un d'autre (l'ado, le chien) : elle fonce voir.
func alerted(pos: Vector3) -> void:
	if not active or is_teen or controlled or state == S.CHASE:
		return
	suspicion = maxf(suspicion, 0.75)
	time_since_heard = 0.0
	_say("hear", true)
	_investigate(pos)


func _give_up() -> void:
	state = S.SEARCH
	wait_timer = 2.0
	suspicion = 0.45
	investigate_target = Vector3.INF
	path.clear()
	look_yaw = rotation.y + PI * 0.6
	_say("lost", true)
	lost_player.emit()


func _enter_search() -> void:
	state = S.SEARCH
	wait_timer = 2.5
	suspicion = maxf(suspicion, 0.5)
	investigate_target = Vector3.INF
	look_yaw = rotation.y + PI * 0.7
	_say("search")


func _investigate(pos: Vector3) -> void:
	investigate_target = pos
	_go_to(pos)
	state = S.INVESTIGATE


func _new_patrol() -> void:
	_checked.clear()
	var here := level.room_of(global_position)
	var target_room: String
	if randf() < intuition and player != null:
		target_room = level.room_of(player.global_position)
	else:
		target_room = level.random_room([here])
	_go_to(level.room_center(target_room))
	state = S.PATROL


## Va vérifier une cachette (armoire, placard, dessous du lit).
func check_hiding_spot(spot: HidingSpot, certain: bool) -> void:
	if not active or controlled:
		return
	if is_teen:
		if certain and _teen_cool <= 0.0:
			_say("check", true)
			_teen_cool = 9.0
			_yell_t = 2.0
			denounced.emit(spot.exit_position(), spot)
		return
	check_spot = spot
	_checked.append(spot)
	if certain:
		suspicion = 1.0
	_go_to(spot.exit_position())
	state = S.CHECK
	_say("check", certain)


func _maybe_check_nearby() -> bool:
	if randf() > check_prob:
		return false
	var best: HidingSpot = null
	var best_d := 6.0
	for s in level.active_hide_spots():
		var hs: HidingSpot = s
		if _checked.has(hs):
			continue
		var d := hs.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = hs
	if best == null:
		return false
	check_hiding_spot(best, false)
	return true


func _finish_check() -> void:
	var spot := check_spot
	check_spot = null
	if spot:
		var all_t: Array = targets if not targets.is_empty() else [player]
		for t in all_t:
			if _valid_target(t) and t.hidden_in == spot:
				player = t
				_catch()
				return
	if spot:
		spot.close_doors()
	_say("empty", true)
	suspicion = maxf(0.0, suspicion - 0.3)
	_enter_search()
	wait_timer = 1.2


func hear(pos: Vector3, radius: float) -> void:
	if not active or controlled:
		return
	if _flat_dist(pos) > radius * hear_mult:
		return
	if state == S.DISTRACT and (_distract_arrived or _flat_dist(pos) > radius * hear_mult * 0.4):
		return
	time_since_heard = 0.0
	if state == S.CHASE:
		# elle suit le bruit
		last_seen = pos
		return
	if state == S.CHECK or state == S.CHECK_OPEN:
		return
	if state == S.INVESTIGATE and investigate_target != Vector3.INF and investigate_target.distance_to(pos) < 2.0:
		return
	suspicion = maxf(suspicion, 0.3)
	if state != S.INVESTIGATE:
		_say("hear")
	_investigate(pos)


# ---------------------------------------------------------------- déplacement

func _go_to(target: Vector3) -> void:
	path.clear()
	# navmesh d'abord : contourne les meubles
	var np := level.nav_path(global_position, target)
	if np.size() >= 2:
		for i in range(1, np.size()):
			path.append(np[i])
		return
	var a := level.nearest_point(global_position)
	var b := level.nearest_point(target)
	var pts := level.astar.get_point_path(a, b)
	for p in pts:
		path.append(p)
	path.append(target)


func _follow_path(speed: float, delta: float) -> bool:
	while not path.is_empty():
		var to := path[0] - global_position
		var dy := absf(to.y)
		to.y = 0.0
		if to.length() < 0.25 and dy < 1.2:
			path.pop_front()
			continue
		if to.length() < 0.05:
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


func _face(dir: Vector3, delta: float, turn_speed: float = 8.0) -> void:
	if Vector2(dir.x, dir.z).length_squared() < 0.0001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _flat_dist(p: Vector3) -> float:
	# distance au sol, pénalisée quand on n'est pas au même niveau (escalier, étage)
	var dy := maxf(0.0, absf(p.y - global_position.y) - 0.6)
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() + dy * 3.0


# ---------------------------------------------------------------- visuel, son, dialogues

func _set_angry(on: bool) -> void:
	if on == _scared_mode:
		return
	_scared_mode = on
	rig.set_angry(on)


## Pose du jumpscare : bras levés, yeux rouges, bouche grande ouverte.
func jumpscare_pose() -> void:
	_jumpscare = true
	active = false
	_scared_mode = false
	_set_angry(true)
	rig.mode = "scare"
	rig.speed = 0.0
	var tw := create_tween()
	tw.tween_property(_model, "scale", Vector3.ONE * 1.18, 0.25).set_trans(Tween.TRANS_BACK)
	_mark.text = ""
	_bubble.visible = false


func _on_footstep(pos: Vector3, strength: float) -> void:
	var chasing := state == S.CHASE and active
	_steps.volume_db = 2.0 if chasing else -6.0
	_steps.pitch_scale = randf_range(0.85, 1.05) * (1.15 if chasing else 1.0)
	_steps.play()
	if chasing or strength > 1.4:
		FX.dust_puff(get_parent(), pos, strength)


func _animate(delta: float) -> void:
	if _jumpscare:
		rig.mode = "scare"
		rig.animate(delta)
		return
	var hs := Vector2(velocity.x, velocity.z).length()
	var chasing := state == S.CHASE and active
	rig.speed = hs
	if is_teen:
		_yell_t = maxf(0.0, _yell_t - delta)
		rig.run_override = 0.0
		rig.mode = "yell" if _yell_t > 0.0 else "phone"
		rig.animate(delta)
		if _bubble_timer > 0.0:
			_bubble_timer -= delta
			if _bubble_timer <= 0.0:
				_bubble.visible = false
		return
	rig.run_override = 1.0 if chasing and hs > 1.0 else clampf((hs - 2.4) / 2.0, 0.0, 0.4)
	if chasing:
		rig.mode = "chase"
	elif state == S.DISTRACT and _distract_arrived:
		rig.mode = "comfort"
		rig.bend = 0.35 if distract_kind == "baby" else 0.12
	elif (state == S.CHECK or state == S.CHECK_OPEN) and hs < 0.3:
		rig.mode = "search"
	else:
		rig.mode = "move"
	rig.animate(delta)
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			_bubble.visible = false


func _update_talk(delta: float) -> void:
	if controlled:
		return
	if state == S.PATROL or state == S.WAIT:
		idle_talk_timer -= delta
		if idle_talk_timer <= 0.0:
			idle_talk_timer = randf_range(10.0, 18.0)
			_say("idle")


func _say(kind: String, force: bool = false) -> void:
	if not force and _bubble_timer > 0.6:
		return
	var lines: Dictionary = LINES_TEEN if is_teen else (LINES_MIL if is_mother_in_law else LINES_WIFE)
	var arr: Array = lines[kind]
	var text := str(arr.pick_random())
	_bubble.text = text
	_bubble.modulate = Color(1, 0.3, 0.25) if kind == "chase" or kind == "caught" else Color.WHITE
	_bubble.visible = true
	_bubble_timer = 2.8
	said.emit(speaker_name(), text)



# ---------------------------------------------------------------- distractions

## Envoie la femme s'occuper de quelque chose (bébé qui pleure, réveil...). Renvoie false si elle est occupée à te chasser.
func distract(pos: Vector3, look_at_pos: Vector3, duration: float, kind: String) -> bool:
	if is_teen or controlled:
		return false
	if not active or state == S.CHASE or state == S.CHECK or state == S.CHECK_OPEN:
		return false
	if state == S.DISTRACT and distract_kind == "baby" and kind != "baby":
		return false
	distract_pos = pos
	distract_look = look_at_pos
	distract_timer = duration
	distract_kind = kind
	_distract_arrived = false
	_distract_travel = 0.0
	suspicion = minf(suspicion, 0.3)
	_go_to(pos)
	state = S.DISTRACT
	_say(kind, true)
	return true


func is_distracted_by(kind: String) -> bool:
	return state == S.DISTRACT and distract_kind == kind


func _end_distract() -> void:
	var k := distract_kind
	if k != "baby":
		_say("item_done", true)
	distract_kind = ""
	_enter_wait()
	wait_timer = 1.0
	distract_done.emit(self, k)



# ---------------------------------------------------------------- réseau

## Hôte : relance la traque après avoir attrapé un des darons (les autres sont encore en jeu).
func resume_hunt() -> void:
	_jumpscare = false
	_model.scale = Vector3.ONE * (0.96 if is_mother_in_law else 1.03)
	_set_angry(false)
	rig.mode = "move"
	suspicion = 0.0
	time_since_seen = 99.0
	active = true
	_enter_wait()


## Client : état reçu de l'hôte.
func net_apply(pos: Vector3, yaw: float, st: int, susp: float) -> void:
	_net_pos = pos
	_net_yaw = yaw
	if not frozen:
		state = st
		suspicion = susp
	if not _net_init:
		_net_init = true
		global_position = pos
		rotation.y = yaw


func show_line(text: String, red: bool) -> void:
	_bubble.text = text
	_bubble.modulate = Color(1, 0.3, 0.25) if red else Color.WHITE
	_bubble.visible = true
	_bubble_timer = 2.8


func _puppet_step(delta: float) -> void:
	if frozen:
		_animate(delta)
		return
	active = true
	var prev := global_position
	global_position = global_position.lerp(_net_pos, clampf(delta * 12.0, 0.0, 1.0))
	if global_position.distance_to(_net_pos) > 5.0:
		global_position = _net_pos
	rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 12.0, 0.0, 1.0))
	velocity = (global_position - prev) / maxf(delta, 0.001)
	var angry := state == S.CHASE or state == S.CHECK or state == S.CHECK_OPEN
	_set_angry(angry)
	if state == S.CHASE:
		_mark.text = "!"
		_mark.modulate = Color(1, 0.2, 0.15)
	elif suspicion > 0.05:
		_mark.text = "?"
		_mark.modulate = Color(1, 1, 0.3).lerp(Color(1, 0.5, 0.1), suspicion)
	else:
		_mark.text = ""
	_animate(delta)
