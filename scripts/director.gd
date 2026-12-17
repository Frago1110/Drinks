extends Node
## Le « réalisateur » de la partie : types de rounds spéciaux, événements aléatoires
## (livreur, téléphone, chien du voisin, coupure de courant), lampe torche,
## suivi des succès et capsules gagnées.

const SFX = preload("res://scripts/sfx.gd")
const Wife = preload("res://scripts/wife.gd")

const TYPES := {
	"or": {"name": "La bière en or", "icon": "star", "desc": "Une seule bière, EN OR, cachée tout au fond de la maison. Elle rapporte gros."},
	"chrono": {"name": "Contre la montre", "icon": "clock", "desc": "Beaucoup moins de temps... mais le bonus de temps compte double."},
	"nul": {"name": "Match nul", "icon": "beer", "desc": "Très peu de temps au départ : chaque bière trouvée rajoute 20 secondes au chrono."},
	"prolongations": {"name": "Prolongations", "icon": "clock", "desc": "Si le temps est écoulé : une minute de rab ! Mais elles accélèrent."},
}

const EVENTS := {
	"livreur": "Ding dong ! Un livreur sonne à la porte : elle va ouvrir.",
	"telephone": "Le téléphone sonne : elle est pendue au bout du fil.",
	"chien": "Le chien du voisin aboie : elles t'entendent beaucoup moins !",
	"coupure": "COUPURE DE COURANT ! [%s] pour la lampe torche (mais elle te verra).",
}

var main
var level
var player
var hud

var round_num := 1
var round_type := ""
var sprinted := false
var spotted := false
var prolong := false
var can_events := false
var event_t := 0.0
var events_done := 0
var active: Dictionary = {}
var flashlight: SpotLight3D
var _base: Dictionary = {}
var _snd_bell: AudioStreamPlayer3D
var _snd_phone: AudioStreamPlayer3D
var _snd_dog: AudioStreamPlayer
var _snd_power: AudioStreamPlayer
var _snd_special: AudioStreamPlayer
var _snd_ach: AudioStreamPlayer
var _env_ambient := 0.42


func setup(m, lv, pl, h) -> void:
	main = m
	level = lv
	player = pl
	hud = h
	_snd_bell = AudioStreamPlayer3D.new()
	_snd_bell.stream = SFX.doorbell()
	_snd_bell.unit_size = 12.0
	_snd_bell.volume_db = -3.0
	add_child(_snd_bell)
	_snd_phone = AudioStreamPlayer3D.new()
	_snd_phone.stream = SFX.phone_ring()
	_snd_phone.unit_size = 8.0
	add_child(_snd_phone)
	_snd_dog = AudioStreamPlayer.new()
	_snd_dog.stream = SFX.dog_bark()
	_snd_dog.volume_db = -12.0
	add_child(_snd_dog)
	_snd_power = AudioStreamPlayer.new()
	_snd_power.stream = SFX.power_down()
	_snd_power.volume_db = -6.0
	add_child(_snd_power)
	_snd_special = AudioStreamPlayer.new()
	_snd_special.volume_db = -6.0
	add_child(_snd_special)
	_snd_ach = AudioStreamPlayer.new()
	_snd_ach.stream = SFX.achievement()
	_snd_ach.volume_db = -8.0
	_snd_ach.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_snd_ach)
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 15.0
	flashlight.spot_angle = 26.0
	flashlight.light_energy = 3.0
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.shadow_enabled = true
	flashlight.light_cull_mask = 3
	flashlight.position = Vector3(0.18, -0.12, -0.1)
	flashlight.visible = false
	player.camera.add_child(flashlight)
	Progress.achievement_unlocked.connect(_on_achievement)


func set_level(lv) -> void:
	level = lv


# ---------------------------------------------------------------- types de rounds

## Un round spécial tous les 3 rounds à partir du 4e (même résultat chez tous les joueurs).
static func round_type_for(r: int) -> String:
	if r < 4 or (r - 4) % 3 != 0:
		return ""
	return ["chrono", "or", "nul", "prolongations"][int((r - 4) / 3) % 4]


static func time_mult(t: String) -> float:
	match t:
		"chrono":
			return 0.55
		"nul":
			return 0.45
		"or":
			return 0.8
	return 1.0


func start_round(r: int, t: String, tutorial: bool) -> void:
	round_num = r
	round_type = t
	sprinted = false
	spotted = false
	prolong = false
	events_done = 0
	_end_all()
	can_events = r >= 3 and not tutorial
	event_t = randf_range(30.0, 55.0)
	flashlight.visible = false


func end_round() -> void:
	_end_all()
	flashlight.visible = false


# ---------------------------------------------------------------- boucle

func update(delta: float, host: bool) -> void:
	if player.sprinting:
		sprinted = true
	for w in main.wives:
		if w.state == Wife.S.CHASE or w.suspicion > 0.6:
			spotted = true
	if Input.is_action_just_pressed("flashlight") and player.enabled and Engine.get_process_frames() > 2:
		flashlight.visible = not flashlight.visible
	for k in active.keys():
		active[k] -= delta
		if active[k] <= 0.0 and host:
			main.trigger_event(k, false)
	if active.has("coupure") and host:
		for w in main.wives:
			var b = _base.get(w.get_instance_id())
			if b:
				w.view_dist = b["view"] * (1.15 if flashlight.visible else 0.45)
	if host and can_events and events_done < 2 and main.is_playing():
		event_t -= delta
		if event_t <= 0.0:
			event_t = randf_range(40.0, 70.0)
			var kinds := ["livreur", "telephone", "chien"]
			if round_num >= 5:
				kinds.append("coupure")
			for k in active:
				kinds.erase(k)
			if not kinds.is_empty():
				events_done += 1
				main.trigger_event(kinds.pick_random(), true)


## Démarre / arrête un événement (appelé chez tous les joueurs ; l'IA n'est gérée que par l'hôte).
func apply_event(kind: String, on: bool, host: bool) -> void:
	if kind == "denonce":
		hud.flash_msg("Ta fille t'a dénoncé ! Ta femme arrive...", Color(1, 0.5, 0.4), 2.8)
		return
	if kind == "prolongations":
		hud.flash_msg("PROLONGATIONS ! Une minute de rab... et elles accélèrent !", Color(1, 0.6, 0.3), 4.0)
		level.set_tv_halftime(true, "PROLONGATIONS")
		return
	if on:
		if active.has(kind):
			return
		active[kind] = {"livreur": 13.0, "telephone": 16.0, "chien": 16.0, "coupure": 24.0}.get(kind, 12.0)
		var msg: String = EVENTS[kind]
		if kind == "coupure":
			msg = msg % Settings.key_name("flashlight")
		hud.flash_msg(msg, Color(1, 0.85, 0.5), 4.0)
		match kind:
			"livreur":
				_snd_bell.global_position = level.front_door_pos() + Vector3(0, 1.5, 0)
				_snd_bell.play()
				if host:
					var w = _nearest_free_wife(level.front_door_pos())
					if w:
						w.distract(level.front_door_pos(), level.front_door_pos() + Vector3(0, 1.6, -2.0), 11.0, "livreur")
			"telephone":
				var w = main.wives[0] if not main.wives.is_empty() else null
				if w:
					_snd_phone.global_position = w.global_position + Vector3(0, 1.0, 0)
					_snd_phone.play()
					get_tree().create_timer(2.2).timeout.connect(_snd_phone.stop)
					if host and w.state != Wife.S.CHASE:
						var look: Vector3 = w.global_position - w.global_transform.basis.z * 2.0
						w.distract(w.global_position, look + Vector3(0, 1.5, 0), 14.0, "telephone")
			"chien":
				_snd_dog.play()
				if host:
					for w in main.wives:
						_save_base(w)
						w.hear_mult = _base[w.get_instance_id()]["hear"] * 0.3
			"coupure":
				_snd_power.play()
				level.set_power(false)
				if main._env:
					_env_ambient = main._env.ambient_light_energy
					main._env.ambient_light_energy = 0.1
				if host:
					for w in main.wives:
						_save_base(w)
	else:
		if not active.has(kind):
			return
		active.erase(kind)
		match kind:
			"chien":
				_snd_dog.stop()
				if host:
					for w in main.wives:
						var b = _base.get(w.get_instance_id())
						if b:
							w.hear_mult = b["hear"]
			"coupure":
				level.set_power(true)
				if main._env:
					main._env.ambient_light_energy = _env_ambient
				flashlight.visible = false
				hud.flash_msg("Le courant est revenu.", Color(0.8, 0.9, 1.0), 2.0)
				if host:
					for w in main.wives:
						var b = _base.get(w.get_instance_id())
						if b:
							w.view_dist = b["view"]


func _save_base(w) -> void:
	var id: int = w.get_instance_id()
	if not _base.has(id):
		_base[id] = {"view": w.view_dist, "hear": w.hear_mult}


func _nearest_free_wife(pos: Vector3):
	var best = null
	var bd := INF
	for w in main.wives:
		if w.state == Wife.S.CHASE or not w.active or w.is_teen:
			continue
		var d: float = w.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = w
	return best


func _end_all() -> void:
	if level and not level.power_on:
		level.set_power(true)
	if main and main._env and active.has("coupure"):
		main._env.ambient_light_energy = _env_ambient
	active.clear()
	_base.clear()
	if _snd_dog:
		_snd_dog.stop()
		_snd_phone.stop()


func blackout() -> bool:
	return active.has("coupure")


# ---------------------------------------------------------------- bières, temps, victoire

func on_beer_found(spot) -> void:
	Progress.add_stat("bieres")
	if spot.golden:
		hud.flash_msg("LA BIÈRE EN OR ! Retourne au canapé !", Color(1, 0.85, 0.2), 3.5)
		Progress.unlock("biere_or")
	elif spot.special == "froid":
		_snd_special.stream = SFX.ice()
		_snd_special.play()
		Progress.unlock("glacee")
	elif spot.special == "chasse":
		_snd_special.stream = SFX.flush()
		_snd_special.play()
		Progress.unlock("chasse_eau")
	if round_type == "nul" and main.is_playing():
		main.time_left += 20.0
		hud.flash_msg("+20 secondes !", Color(0.5, 1, 0.6), 1.6)


## Fin du chrono : renvoie true si les prolongations prennent le relais (hôte).
func on_time_up() -> bool:
	if round_type != "prolongations" or prolong:
		return false
	prolong = true
	main.time_left = 60.0
	for w in main.wives:
		w.speed_patrol *= 1.25
		w.speed_chase *= 1.2
		w.detect_rate *= 1.3
	main.trigger_event("prolongations", true)
	return true


## Round gagné : succès + capsules. Renvoie les capsules gagnées.
func on_round_won(beers: int, online: bool, bonus_done: bool) -> int:
	Progress.unlock("premier_round")
	if not sprinted:
		Progress.unlock("sans_courir")
	if not spotted:
		Progress.unlock("invisible")
	if round_num >= 10:
		Progress.unlock("round_10")
	if round_num >= 20:
		Progress.unlock("round_20")
	if blackout():
		Progress.unlock("coupure")
	if prolong:
		Progress.unlock("prolongations")
	if online:
		Progress.unlock("multi")
	var caps := 15 + beers * 4 + (10 if bonus_done else 0) + (60 if round_type == "or" else 0) + (20 if round_type == "chrono" else 0)
	Progress.add_capsules(caps)
	return caps


func _on_achievement(_id: String, title: String, reward: int) -> void:
	_snd_ach.play()
	hud.toast("star", "Succès débloqué : " + title, "+%d capsules" % reward)
