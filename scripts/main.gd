extends Node3D
## Le Daron à la Mi-Temps — boucle de jeu principale.

const Level = preload("res://scripts/level.gd")
const Player = preload("res://scripts/player.gd")
const Wife = preload("res://scripts/wife.gd")
const Hud = preload("res://scripts/hud.gd")
const Menu = preload("res://scripts/menu.gd")
const SFX = preload("res://scripts/sfx.gd")
const HidingSpot = preload("res://scripts/hiding_spot.gd")
const Extras = preload("res://scripts/extras.gd")
const RemotePlayer = preload("res://scripts/remote_player.gd")
const Director = preload("res://scripts/director.gd")
const PhotoMode = preload("res://scripts/photo_mode.gd")
const Dog = preload("res://scripts/dog.gd")
const Replay = preload("res://scripts/replay.gd")
const Voice = preload("res://scripts/voice.gd")

enum GS { TITLE, INTRO, PLAYING, PAUSED, JUMPSCARE, CAUGHT, WON, GAME_OVER }


var _debug_run := false
var level: Level
var player: Player
var hud: Hud
var menu: Menu
var wives: Array[Wife] = []
var extras: Extras
var director: Director
var photo: PhotoMode
var round_type := ""
var _layout_seed := 0
var dog: Dog = null
## Mode « un contre tous » : id du joueur qui incarne la femme (0 = l'ordinateur)
var wife_pid := 0
var wife_cam: Camera3D
var _wife_yaw := 0.0
var _wife_pitch := 0.0
var _wife_send_t := 0.0
var _wife_stamina := 1.0
var replay: Replay
var voice: Voice
var _go_args: Array = []
var _beers_by: Dictionary = {}

# ---- multijoueur
var puppets: Dictionary = {}      # id réseau -> RemotePlayer
var alive: Dictionary = {}        # id réseau -> bool (encore en jeu ce round)
var _counted: Dictionary = {}     # cachettes déjà comptées (hôte)
var _net_t := 0.0
var _tick_t := 0.0
var _local_dead := false
var _menu_open := false
var spec_cam: Camera3D
var _spec_idx := 0
var _slow_t := 0.0

# ---- didacticiel (round 1 en solo)
var _tuto := -1
var _tuto_t := 0.0
var _tuto_acc := 0.0
var _tuto_fwd := Vector3.ZERO
var _tuto_start := Vector3.ZERO
var _tuto_searched := false
var _tuto_was_hidden := false

var gs: int = GS.TITLE
var round_num := 1
var total_beers := 0
var run_time := 0.0
var _heard_flag := false
var score := 0
var time_left := 0.0
var beers_total := 0
var beers_found := 0
var _noise_timer := 0.0
var _heart_timer := 0.0
var _heart_pulse := 0.0
var _danger := 0.0
var _resume_frame := -1

var snd_heart: AudioStreamPlayer
var snd_stinger: AudioStreamPlayer
var snd_scream: AudioStreamPlayer
var snd_found: AudioStreamPlayer
var snd_rummage: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	_build_environment()

	level = Level.new()
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	level.build()
	Settings.changed.connect(_apply_quality)
	_apply_quality()

	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.searched_spot.connect(_on_searched)
	player.hid.connect(_on_player_hid)
	player.unhid.connect(_on_player_unhid)
	level.player_ref = player
	level.set_layers(player, 3)
	extras = Extras.new()
	extras.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(extras)

	hud = Hud.new()
	add_child(hud)
	extras.setup(self, level, player, hud)
	player.interacted.connect(extras.on_interact)
	director = Director.new()
	director.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(director)
	director.setup(self, level, player, hud)
	photo = PhotoMode.new()
	add_child(photo)
	photo.setup(self)
	wife_cam = Camera3D.new()
	wife_cam.fov = Settings.fov
	add_child(wife_cam)
	replay = Replay.new()
	add_child(replay)
	replay.setup(self)
	voice = Voice.new()
	voice.name = "Voice"
	add_child(voice)
	voice.setup(self)
	_build_crowd()

	menu = Menu.new()
	add_child(menu)
	menu.play_pressed.connect(_on_solo)
	menu.resume_pressed.connect(_resume)
	menu.main_menu_pressed.connect(_on_main_menu)
	menu.retry_pressed.connect(_on_retry)
	menu.mp_launch_pressed.connect(_on_mp_launch)
	menu.replay_pressed.connect(_on_replay)
	Net.peer_left.connect(_on_peer_left)
	Net.session_ended.connect(_on_session_ended)
	spec_cam = Camera3D.new()
	spec_cam.fov = 70.0
	add_child(spec_cam)

	snd_heart = _audio(SFX.heartbeat(), 0.0)
	snd_stinger = _audio(SFX.stinger(), -2.0)
	snd_scream = _audio(SFX.scream(), 0.0)
	snd_found = _audio(SFX.found(), -4.0)
	snd_rummage = _audio(SFX.rummage(), -6.0)

	_show_title()
	# Tests : deux instances sur le même PC
	var args := OS.get_cmdline_user_args()
	Reporter.game_state_provider = _debug_state
	if Reporter.crashed_last_time:
		menu.show_notice("Le jeu s'est mal fermé la dernière fois. Un rapport a été enregistré :\n%s" % ProjectSettings.globalize_path(Reporter.last_crash_report))
	if args.has("iatest"):
		get_tree().create_timer(1.0).timeout.connect(_start_ai_test)
	if args.has("autotest"):
		get_tree().create_timer(1.5).timeout.connect(_autotest)
	if args.has("bench"):
		get_tree().create_timer(1.5).timeout.connect(_start_bench)
	if args.has("grande"):
		_set_map(true)
		_show_title()
	if args.has("autohost"):
		menu.show_multi()
		Net.host("Hote", 7777)
		Net.lobby_changed.connect(_debug_autolaunch)
	elif args.has("autojoin"):
		menu.show_multi()
		get_tree().create_timer(1.5).timeout.connect(Net.join.bind("127.0.0.1:7777", "Client"))


func _audio(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	return p


var _env: Environment


## Qualité graphique (options) : effets d'écran et nombre de lampes qui projettent des ombres.
func _apply_quality() -> void:
	var q := Settings.quality
	if _env:
		_env.ssao_enabled = q <= 1
		_env.ssil_enabled = q == 0
		_env.glow_enabled = q <= 1
	if level:
		level.max_shadow_lights = [2, 1, 0][clampi(q, 0, 2)]
		level.motes_visible(q <= 1)


func _build_environment() -> void:
	# Ambiance de soirée de match : ciel de crépuscule, soleil bas orangé, intérieur chaleureux
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.13, 0.16, 0.38)
	sky_mat.sky_horizon_color = Color(0.95, 0.56, 0.36)
	sky_mat.ground_horizon_color = Color(0.55, 0.38, 0.3)
	sky_mat.ground_bottom_color = Color(0.12, 0.1, 0.12)
	sky_mat.sun_angle_max = 20.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.66, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.92
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.7
	env.ssao_detail = 0.7
	env.ssil_enabled = true
	env.ssil_intensity = 0.45
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 2.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-14, 60, 0)
	sun.light_color = Color(1.0, 0.62, 0.38)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	# ombres du soleil : 2 cascades sur une distance courte (on est en intérieur)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 24.0
	add_child(sun)


# ---------------------------------------------------------------- écrans

func _show_title() -> void:
	gs = GS.TITLE
	get_tree().paused = false
	_clear_wives()
	level.set_unlocked(1)
	level.reset_spots()
	level.set_tv_halftime(false)
	player.sit_on_couch(level.couch_sit_pos + _seat_off())
	player.clear_beers()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_gameplay_visible(false)
	hud.hide_overlay()
	hud.set_hide_overlay("")
	hud.set_danger(0.0, 0.0)
	menu.show_main()


func _on_play() -> void:
	round_num = 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("round"):
			round_num = maxi(1, int(a.substr(5)))
			_debug_run = true
		if a == "fixrecord" and Settings.best_round == 10:
			Settings.best_round = 0
			Settings.save_settings()
	score = 0
	extras.reset_run()
	_layout_seed = (randi() % 900000 + 1) if Settings.random_furniture else 0
	var sp := Progress.start_perk()
	if sp != "" and not Net.is_online():
		extras.perks.append(sp)
	total_beers = 0
	run_time = 0.0
	menu.hide_all()
	_show_intro()


func _on_main_menu() -> void:
	get_tree().paused = false
	_menu_open = false
	if Net.is_online():
		if Net.is_host() and gs == GS.GAME_OVER:
			# l'hôte ramène tout le monde dans le salon
			_net_to_lobby.rpc()
			return
		Net.close()
		_clear_puppets()
	_show_title()


func _on_solo() -> void:
	wife_pid = 0
	if Net.is_online():
		Net.close()
	_clear_puppets()
	_set_map(OS.get_cmdline_user_args().has("grande") or Progress.solo_big_map())
	_on_play()


func _on_retry() -> void:
	if Net.is_online():
		if Net.is_host():
			_on_mp_launch()
		return
	_on_play()


func _show_intro() -> void:
	gs = GS.INTRO
	_restore_cam()
	_clear_wives()
	level.set_tv_halftime(true, "MI-TEMPS\nROUND %d" % round_num)
	_leave_spectator()
	player.sit_on_couch(level.couch_sit_pos + _seat_off())
	player.clear_beers()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_gameplay_visible(false)
	hud.set_hide_overlay("")
	hud.set_danger(0.0, 0.0)
	var newly: Array = level.set_unlocked(round_num)
	var n := _beers_for_round(round_num)
	var t := int(_time_for_round(round_num))
	var two := round_num >= _mil_round()
	var chips: Array = [["beer", "%d bières" % n], ["clock", "%d:%02d" % [int(t / 60.0), t % 60]], ["wife", ("Ta femme + ta belle-mère" if two else "Ta femme") + (" + ta fille" if round_num >= _teen_round() else "")], ["eye", _vigilance_text(round_num)]]
	if round_num >= _dog_round():
		chips.append(["star", "Le chien"])
	if Net.is_online():
		chips.append(["team", "%d darons" % Net.players.size()])
	var lines: Array = []
	var rt := Director.round_type_for(round_num)
	if rt != "" and not _tutorial_round():
		var td: Dictionary = Director.TYPES[rt]
		chips.insert(0, [td["icon"], str(td["name"])])
		if rt == "or":
			chips[1] = ["beer", "1 bière en or"]
		lines.append([td["icon"], "ROUND SPÉCIAL — %s : %s" % [td["name"], td["desc"]], Color(1, 0.85, 0.4)])
	if round_num == 3:
		lines.append(["alert", "À partir de maintenant, il peut se passer des choses : livreur, téléphone, chien du voisin, coupure de courant..."])
	if round_num == 1:
		lines.append(["eye", "Elle patrouille dans la maison. Si elle te repère : cours, ou cache-toi dans une armoire, un placard ou sous un lit."])
		if _tutorial_round():
			lines.append(["star", "Ce round est un DIDACTICIEL : suis les consignes à l'écran. Le chrono et ta femme attendent que tu aies appris les bases.", Color(1, 0.85, 0.4)])
		lines.append(["clock", "Aux rounds suivants, elle finit d'abord ce qu'elle faisait (quelques secondes de répit) : profites-en pour fouiller."])
		var open_txt := "salon, salle à manger, chambre, salle de bain"
		if level.big_map:
			open_txt += ", véranda et atelier de couture (au bout du couloir côté entrée)"
		lines.append(["key", "Pièces ouvertes : %s. Les autres s'ouvriront au fil des rounds." % open_txt])
	elif round_num == _mil_round():
		lines.append(["wife", "Ta belle-mère est venue pour le week-end : elles sont deux maintenant.", Color(1, 0.6, 0.5)])
	if round_num == _dog_round():
		lines.append(["star", "LE CHIEN est dans la maison : il renifle les cachettes où il y a des bières (suis-le !)... mais si tu portes des bières, il te suit en aboyant. Une caresse [%s] le calme." % Settings.key_name("interact"), Color(1, 0.8, 0.5)])
	if round_num == _teen_round():
		lines.append(["wife", "TA FILLE ADO est rentrée : elle ne t'attrape pas, mais si elle te voit, elle te dénonce à sa mère !", Color(1, 0.6, 0.5)])
	elif round_num == 2:
		lines.append(["eye", "Elle devient un peu plus attentive à chaque round : plus rapide, meilleure vue, meilleure oreille."])
	if not newly.is_empty():
		var names: Array = []
		for k in newly:
			if k != "palier" and k != "cage d'escalier":
				names.append(str(k))
		if newly.has("palier"):
			lines.append(["house", "L'ÉTAGE EST OUVERT ! La porte au bout du couloir mène à l'escalier. Nouvelles pièces : %s" % ", ".join(names), Color(1, 0.85, 0.4)])
		else:
			lines.append(["key", "Nouvelle%s pièce%s : %s" % ["s" if names.size() > 1 else "", "s" if names.size() > 1 else "", ", ".join(names)]])
	lines.append_array(extras.intro_lines(round_num))
	if Net.is_online():
		lines.append(["team", "Celui qui se fait attraper regarde les autres. Le round est gagné quand tous les survivants sont au canapé."])
	if Net.is_online() and wife_pid != 0:
		if Net.my_id() == wife_pid:
			lines.insert(0, ["wife", "C'EST TOI LA FEMME ! Attrape tous les darons (au contact, ou en ouvrant leur cachette) avant qu'ils aient bu leurs bières.", Color(1, 0.5, 0.45)])
		else:
			lines.insert(0, ["wife", "%s joue ta femme ce soir... Méfie-toi, elle réfléchit !" % Net.player_name(wife_pid), Color(1, 0.5, 0.45)])
	if round_num == 9:
		lines.append(["house", "Au prochain round, l'étage s'ouvre..."])
	lines.append(["alert", "Une seule vie : si elle t'attrape, c'est fini.", Color(1, 0.55, 0.5)])
	var keys := "[%s] fouiller  ·  [%s] se cacher  ·  [%s] courir  ·  [%s] s'accroupir  ·  [%s] lancer un objet  ·  [%s] atout  ·  caméra : souris, flèches ou pavé tactile" % [Settings.key_name("interact"), Settings.key_name("hide"), Settings.key_name("sprint"), Settings.key_name("crouch"), Settings.key_name("use_item"), Settings.key_name("use_perk")]
	hud.show_screen("ROUND %d" % round_num, chips, lines, "", keys,
		_confirm_hint("Appuie sur ENTRÉE quand t'es prêt", "Appuie sur ENTRÉE quand toute l'équipe est prête"))


func _teen_round() -> int:
	if Net.is_online() and Net.players.size() > 1:
		return 7
	return 12


func _dog_round() -> int:
	if Net.is_online() and Net.players.size() > 1:
		return 4
	return 6


## L'ado t'a vu : elle appelle sa mère (et sa grand-mère) là où tu es, ou devant ta cachette.
func _on_denounced(pos: Vector3, spot) -> void:
	trigger_event("denonce", true)
	for w in wives:
		if w.is_teen:
			continue
		if spot != null and is_instance_valid(spot):
			w.check_hiding_spot(spot, false)
		else:
			w.alerted(pos)


## Le chien flaire les darons qui portent des bières.
func dog_targets() -> Array:
	var out: Array = []
	if not _local_dead and player.enabled and dog_has_beers(player):
		out.append(player)
	if Net.is_online():
		for id in puppets:
			var p = puppets[id]
			if p.alive and dog_has_beers(p):
				out.append(p)
	return out


func dog_has_beers(t) -> bool:
	if t == player:
		return player.beer_count > 0
	if "peer_id" in t:
		return int(_beers_by.get(t.peer_id, 0)) > 0
	return false


@rpc("authority", "call_remote", "unreliable_ordered")
func _net_dog(pos: Vector3, yaw: float, st: int) -> void:
	if dog and is_instance_valid(dog):
		dog.net_apply(pos, yaw, st)


@rpc("any_peer", "call_remote", "reliable")
func _net_dog_pet() -> void:
	if Net.is_host() and dog and is_instance_valid(dog):
		dog._calm()


func _mil_round() -> int:
	if Net.is_online() and Net.players.size() > 1:
		return 5 if Net.players.size() >= 3 else 6
	return 8


func _beers_for_round(r: int) -> int:
	if Director.round_type_for(r) == "or":
		return 1
	# 3 bières aux deux premiers rounds, puis environ une de plus par round (12 max)
	var n := clampi(3 + int((r - 1) * 0.8), 3, 12)
	if Net.is_online() and Net.players.size() > 1:
		# plus de darons -> plus de bières à trouver
		n = mini(n + 2 * (Net.players.size() - 1), 18)
	return clampi(n, 1, maxi(1, level.available_spot_count() - 2))


func _next_unlock(r: int) -> String:
	if r < 9:
		return ""
	if r == 9:
		return "Au prochain round : l'étage se débloque..."
	return ""


func _time_for_round(r: int) -> float:
	# 5 minutes au début, puis un peu moins à chaque round (3 min 30 minimum)
	return maxf(210.0, 300.0 - 8.0 * (r - 1)) * Director.time_mult(Director.round_type_for(r))


# ---------------------------------------------------------------- round

## Hôte / solo : tirage du round (bières, femmes, objets, bébé) — envoyé tel quel aux clients.
func _make_round_data() -> Dictionary:
	level.shuffle_layout(_layout_seed)
	level.reset_spots()
	var rtype := Director.round_type_for(round_num) if not _tutorial_round() else ""
	if rtype == "or":
		level.hide_golden()
	else:
		level.hide_beers(_beers_for_round(round_num))
	var beer_idx: Array = []
	var golden := -1
	for i in level.spots.size():
		if level.spots[i].has_beer:
			beer_idx.append(i)
			if level.spots[i].golden:
				golden = i
	var wd: Array = []
	var r1 := level.random_room(["salon"])
	wd.append([false, level.room_center(r1)])
	if round_num >= _mil_round():
		wd.append([true, level.room_center(level.random_room(["salon", r1]))])
	if round_num >= _teen_round():
		wd.append([false, level.room_center(level.random_room(["salon", r1])), true])
	return {"round": round_num, "beers": beer_idx, "wives": wd, "time": _time_for_round(round_num), "extras": extras.plan_round(round_num), "type": rtype, "golden": golden, "layout": _layout_seed, "dog": level.room_center(level.random_room(["salon"])) if round_num >= _dog_round() else Vector3.INF}


func _begin_round(d: Dictionary) -> void:
	round_num = int(d["round"])
	_clear_wives()
	level.shuffle_layout(int(d.get("layout", 0)))
	level.reset_spots()
	for i in d["beers"]:
		level.spots[int(i)].has_beer = true
	var gi := int(d.get("golden", -1))
	if gi >= 0 and gi < level.spots.size():
		level.spots[gi].golden = true
	round_type = str(d.get("type", ""))
	beers_total = d["beers"].size()
	beers_found = 0
	_counted.clear()
	time_left = float(d["time"])
	level.set_tv_halftime(true, "MI-TEMPS\n1 - 1")
	_local_dead = false
	_menu_open = false
	alive.clear()
	for id in Net.player_ids():
		if id != wife_pid:
			alive[id] = true
	for id in puppets:
		puppets[id].set_alive(id != wife_pid)
	_leave_spectator()

	player.stand_at(level.couch_return_pos + _seat_off(), 0.0)
	if OS.get_cmdline_user_args().has("sdb"):
		player.stand_at(level.debug_spawn, PI)
	if OS.get_cmdline_user_args().has("haut"):
		player.stand_at(Vector3(27.0, 2.85, 10.1), PI * 0.5)
	if OS.get_cmdline_user_args().has("ouest"):
		player.stand_at(Vector3(1.5, 0, 10.1), PI * 0.5)
	if OS.get_cmdline_user_args().has("escalier"):
		player.stand_at(Vector3(21.5, 0, 9.0), -PI * 0.5)
	if OS.get_cmdline_user_args().has("armoire"):
		player.stand_at(level.debug_spawn_armoire, PI * 0.5)
	player.clear_beers()
	player.enabled = true

	for w_d in d["wives"]:
		_spawn_wife(bool(w_d[0]), w_d[1], w_d.size() > 2 and bool(w_d[2]))
	_beers_by.clear()
	replay.clear()
	if wife_pid != 0 and not wives.is_empty():
		var cw: Wife = wives[0]
		cw.controlled = true
		if Net.is_host():
			get_tree().create_timer(8.0, false).timeout.connect(_activate_wife.bind(cw))
		if is_wife_local():
			_start_wife_player(cw)
		print("FEMMETEST moi=%d femme_jouée_par=%d contrôlée=%s locale=%s" % [Net.my_id(), wife_pid, cw.controlled, is_wife_local()])
		if is_wife_local() and OS.get_cmdline_user_args().has("autojoin"):
			_femme_test(cw)
	var dp: Vector3 = d.get("dog", Vector3.INF)
	if dp != Vector3.INF:
		dog = Dog.new()
		dog.main = self
		dog.level = level
		dog.process_mode = Node.PROCESS_MODE_PAUSABLE
		dog.puppet = Net.is_online() and not Net.is_host()
		add_child(dog)
		dog.global_position = dp
		level.set_layers(dog, 3)
	_refresh_targets()
	extras.start_round(round_num, d["extras"])
	if OS.get_cmdline_user_args().has("coffre"):
		var car: HidingSpot = level.spot_in_room("garage", "voiture")
		if car:
			var ep := car.exit_position()
			var dc := Vector3(car.global_position.x - ep.x, 0, car.global_position.z - ep.z).normalized()
			player.stand_at(ep, atan2(-dc.x, -dc.z))
	if OS.get_cmdline_user_args().has("bebe") and extras.baby:
		var bp: Vector3 = extras.baby.global_position
		var ap: Vector3 = extras.baby.approach_pos
		var dirb := Vector3(bp.x - ap.x, 0, bp.z - ap.z).normalized()
		player.stand_at(ap - dirb * 0.5, atan2(-dirb.x, -dirb.z))

	if OS.get_cmdline_user_args().has("vitrine"):
		_vitrine()
	if OS.get_cmdline_user_args().has("ceinture"):
		for i in 8:
			get_tree().create_timer(2.0 + i * 1.6).timeout.connect(func():
				player.add_beer()
				if i >= 3:
					player.head.rotation.x = -1.05)

	gs = GS.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.hide_overlay()
	hud.set_gameplay_visible(true)
	hud.set_round(round_num, score)
	hud.set_lives(0)
	_tuto = -1
	hud.hide_tutorial()
	director.start_round(round_num, round_type, _tutorial_round())
	if _tutorial_round():
		_start_tutorial()
	_update_team_label()
	hud.set_beers(beers_found, beers_total)
	if round_type == "or":
		hud.flash_msg("Trouve LA BIÈRE EN OR !", Color(1, 0.85, 0.2))
	else:
		hud.flash_msg("Trouve les %d bières !" % beers_total, Color(1, 0.85, 0.3))
	if _crowd:
		# la foule de la télé arrive en fondu, discrète
		_crowd.volume_db = -60.0
		_crowd.play()
		create_tween().tween_property(_crowd, "volume_db", -19.0, 2.5)


func _spawn_wife(mil: bool, pos: Vector3, teen: bool = false) -> Wife:
	var w: Wife = Wife.new()
	w.name = "Wife%d" % wives.size()
	w.is_mother_in_law = mil
	w.is_teen = teen
	w.player = player
	w.level = level
	# Difficulté progressive : d = 0 au round 1, 1 vers le round 16 (montée lente au début)
	var d := _difficulty(round_num)
	if mil:
		# la belle-mère : plus lente mais l'oreille fine
		w.speed_patrol = lerpf(1.1, 2.2, d)
		w.speed_chase = lerpf(2.6, 4.3, d)
		w.view_dist = lerpf(5.0, 10.0, d)
		w.view_angle = lerpf(40.0, 65.0, d)
		w.detect_rate = lerpf(0.45, 1.8, d)
		w.hear_mult = lerpf(1.0, 1.8, d)
		w.intuition = lerpf(0.0, 0.3, d)
		w.check_prob = lerpf(0.15, 0.5, d)
		w.calm_delay = lerpf(2.5, 5.0, d)
	else:
		w.speed_patrol = lerpf(1.15, 2.7, d)
		w.speed_chase = lerpf(2.7, 5.1, d)
		w.view_dist = lerpf(4.5, 11.5, d)
		w.view_angle = lerpf(36.0, 72.0, d)
		w.detect_rate = lerpf(0.35, 2.5, d)
		w.hear_mult = lerpf(0.5, 2.3, d)
		w.intuition = lerpf(0.0, 0.5, d)
		w.wait_min = lerpf(2.5, 0.6, d)
		w.wait_max = lerpf(5.0, 1.5, d)
		w.check_prob = lerpf(0.05, 0.8, d)
		w.calm_delay = lerpf(2.0, 6.0, d)
	if teen:
		# l'ado : lente, un casque sur les oreilles, mais de bons yeux... et une grande bouche
		var dt := _difficulty(round_num)
		w.speed_patrol = lerpf(0.9, 1.4, dt)
		w.speed_chase = w.speed_patrol
		w.view_dist = lerpf(5.5, 9.0, dt)
		w.view_angle = lerpf(40.0, 60.0, dt)
		w.detect_rate = lerpf(0.7, 1.6, dt)
		w.hear_mult = 0.5
		w.intuition = 0.0
		w.check_prob = 0.0
		w.wait_min = 3.0
		w.wait_max = 7.0
	w.position = pos
	w.process_mode = Node.PROCESS_MODE_PAUSABLE
	if Net.is_online() and not Net.is_host():
		# client : marionnette pilotée par l'hôte
		w.puppet = true
		add_child(w)
		level.set_layers(w, 3)
		wives.append(w)
		return w
	add_child(w)
	level.set_layers(w, 3)
	if OS.get_cmdline_user_args().has("lent"):
		w.view_dist = 2.0
		w.speed_chase = 1.8
		w.detect_rate = 0.2
		w.position = level.room_center("garage") + Vector3(randf_range(-1, 1), 0, 0)
	if OS.get_cmdline_user_args().has("nowife"):
		w.position = Vector3(28.0, 0, 3.0)
		w.view_dist = 0.1
		w.hear_mult = 0.0
		w.speed_patrol = 0.0
		w.speed_chase = 0.0
	w.rotation.y = randf() * TAU
	w.caught_player.connect(_on_caught.bind(w))
	w.said.connect(_on_said.bind(w))
	w.said.connect(_on_said_net.bind(w))
	w.chase_started.connect(_on_chase_started)
	w.lost_player.connect(_on_lost_player)
	w.distract_arrived.connect(extras.on_distract_arrived)
	w.distract_done.connect(extras.on_distract_done)
	w.denounced.connect(_on_denounced)
	# au début du round, elle finit d'abord ce qu'elle faisait : répit plus long aux premiers rounds
	if not _tutorial_round():
		var grace := lerpf(20.0, 3.0, _difficulty(round_num))
		if mil:
			grace += 4.0
		get_tree().create_timer(grace, false).timeout.connect(_activate_wife.bind(w))
	wives.append(w)
	return w


func _activate_wife(w: Wife) -> void:
	if is_instance_valid(w) and gs == GS.PLAYING and not w.active:
		w.activate()


## 0 au round 1 → 1 au round 16 ; courbe douce (les premiers rounds restent faciles).
func _difficulty(r: int) -> float:
	return pow(clampf((r - 1) / 15.0, 0.0, 1.0), 1.35)


func _vigilance_text(r: int) -> String:
	var d := _difficulty(r)
	if d < 0.12:
		return "Vigilance : faible"
	if d < 0.35:
		return "Vigilance : moyenne"
	if d < 0.65:
		return "Vigilance : élevée"
	return "Vigilance : extrême"


func _clear_wives() -> void:
	if extras:
		extras.end_round()
	if dog and is_instance_valid(dog):
		dog.queue_free()
	dog = null
	for w in wives:
		w.queue_free()
	wives.clear()


# ---------------------------------------------------------------- boucle

func _process(delta: float) -> void:
	if (photo and photo.active) or (replay and replay.active):
		return
	_vitrine_step(delta)
	if _bench_on:
		_bench_step(delta)
	match gs:
		GS.PLAYING:
			if Input.is_action_just_pressed("pause") and Engine.get_process_frames() != _resume_frame:
				if Net.is_online():
					_toggle_online_menu()
				else:
					_pause()
					return
			_update_playing(delta)
		GS.INTRO, GS.WON:
			if Input.is_action_just_pressed("confirm"):
				_on_confirm()
		GS.GAME_OVER:
			if Input.is_action_just_pressed("confirm") and get_viewport().gui_get_focus_owner() == null:
				_on_retry()
	if Net.is_online() and Net.in_game:
		_net_send(delta)
	if gs != GS.PLAYING:
		snd_rummage.stop()


func _update_playing(delta: float) -> void:
	if _ai_test:
		_ai_test_step(delta)
	if _slow_t > 0.0:
		_slow_t -= delta
		if _slow_t <= 0.0:
			for w in wives:
				w.slow_mult = 1.0
	if _local_dead:
		_update_spectator()
	if _tuto >= 0:
		_tutorial_update(delta)
	else:
		time_left -= delta
	run_time += delta
	hud.set_timer(time_left)
	hud.set_stamina(player.stamina, player.exhausted)
	if not _local_dead:
		hud.set_prompt(player.get_prompt_text(), player.search_progress)

	if player.search_progress > 0.0:
		if not snd_rummage.playing:
			snd_rummage.play()
	else:
		snd_rummage.stop()

	# Bruit : plus tu fais de bruit, plus tu l'attires
	var radius := player.get_noise_radius()
	_noise_timer -= delta
	if _noise_timer <= 0.0:
		_noise_timer = 0.25
		_heard_flag = false
		if radius > 0.3 and not _local_dead:
			for w in wives:
				if w.active and w.state != Wife.S.CHASE and w.global_position.distance_to(player.global_position) <= radius * w.hear_mult:
					_heard_flag = true
				if not w.puppet:
					w.hear(player.global_position, radius)
		if Net.is_host():
			for id in puppets:
				var pup = puppets[id]
				var pr: float = pup.get_noise_radius()
				if pr > 0.3 and pup.alive:
					for w in wives:
						w.hear(pup.global_position, pr)
	hud.set_noise(radius / Player.NOISE_MAX, _heard_flag)

	# Danger : proximité + poursuite -> battements de coeur + vignette rouge
	var max_susp := 0.0
	var chasing := false
	var danger := 0.0
	for w in wives:
		max_susp = maxf(max_susp, w.suspicion)
		var d := w.global_position.distance_to(player.global_position)
		var near := clampf(1.0 - (d - 1.5) / 9.0, 0.0, 1.0)
		var dg := near * 0.6
		if w.state == Wife.S.CHASE:
			chasing = true
			dg = maxf(dg, 0.55 + near * 0.45)
		elif w.state == Wife.S.CHECK or w.state == Wife.S.CHECK_OPEN:
			dg = maxf(dg, 0.4 + near * 0.6)
		danger = maxf(danger, dg)
	_danger = lerpf(_danger, danger, clampf(delta * 3.0, 0.0, 1.0))
	hud.set_alert(max_susp, chasing)

	_heart_timer -= delta
	_heart_pulse = maxf(0.0, _heart_pulse - delta * 3.0)
	if _danger > 0.18 and _heart_timer <= 0.0:
		_heart_timer = lerpf(1.2, 0.42, _danger)
		snd_heart.volume_db = lerpf(-14.0, 2.0, _danger)
		snd_heart.pitch_scale = lerpf(0.9, 1.15, _danger)
		snd_heart.play()
		_heart_pulse = 1.0
	hud.set_danger(_danger, _heart_pulse)
	extras.update(delta)
	if is_wife_local():
		_wife_local_update(delta)
	if _tuto < 0 and not _local_dead:
		director.update(delta, Net.is_host())
		replay.record(delta)
	if Input.is_action_just_pressed("photo") and not Net.is_online() and _tuto < 0 and Engine.get_process_frames() > photo.left_frame + 1:
		photo.enter()
		return
	hud.set_round(round_num, score)

	if not Net.is_host():
		return
	if beers_found >= beers_total and _team_on_couch():
		if Net.is_online():
			var bonus := int(time_left) * 10 * (2 if round_type == "chrono" else 1)
			_net_round_won.rpc(score + beers_total * 100 + bonus + 250 * round_num, bonus)
		else:
			_round_won()
		return

	if time_left <= 0.0 and director.on_time_up():
		return
	if time_left <= 0.0:
		var t_title := "COUP DE SIFFLET !"
		var t_body := "La deuxième mi-temps a commencé... et toi t'es toujours en train de fouiller la maison."
		if Net.is_online():
			_net_fail.rpc(t_title, "La deuxième mi-temps a commencé... et l'équipe est toujours en train de fouiller la maison.")
		else:
			_fail(t_title, t_body)


func _on_searched(spot: Node, found: bool) -> void:
	var hs := spot as HidingSpot
	_tuto_searched = true
	extras.on_searched(hs, found)
	if found:
		director.on_beer_found(hs)
	if Net.is_online():
		var idx := level.spots.find(hs)
		if found:
			snd_found.play()
			get_tree().create_timer(0.85).timeout.connect(player.add_beer)
			hud.flash_msg("Une bière dans %s !" % hs.display_name, Color(1, 0.85, 0.3))
		else:
			hud.flash_msg("Rien dans %s..." % hs.display_name, Color(0.8, 0.8, 0.8), 1.6)
		if Net.is_host():
			_register_search(idx, found, 1)
		else:
			_net_search_done.rpc_id(1, idx, found)
		return
	if found:
		beers_found += 1
		total_beers += 1
		snd_found.play()
		get_tree().create_timer(0.85).timeout.connect(player.add_beer)
		hud.set_beers(beers_found, beers_total)
		if beers_found >= beers_total:
			hud.flash_msg("Toutes les bières ! Retourne vite au canapé !", Color(0.5, 1, 0.5), 3.5)
		else:
			hud.flash_msg("Une bière dans %s !  (%d/%d)" % [hs.display_name, beers_found, beers_total], Color(1, 0.85, 0.3))
	else:
		hud.flash_msg("Rien dans %s..." % hs.display_name, Color(0.8, 0.8, 0.8), 1.6)


func _on_player_hid(spot: Node) -> void:
	var hs := spot as HidingSpot
	hud.set_hide_overlay("lit" if hs.hide_kind == "lit" or hs.hide_kind == "coffre" else "armoire")
	# Si elle t'a vu te cacher (ou te suivait de près), elle vient ouvrir...
	if not Net.is_host():
		return
	_wives_saw_hide(player, hs)


func _on_player_unhid(_spot: Node) -> void:
	hud.set_hide_overlay("")


func _on_chase_started() -> void:
	snd_stinger.play()
	extras.on_chase_started()


func _on_lost_player() -> void:
	extras.on_lost_player()
	if gs == GS.PLAYING:
		hud.flash_msg("Elle t'a perdu de vue... respire.", Color(0.5, 1.0, 0.6), 2.5)


func _on_said(speaker: String, text: String, w: Wife) -> void:
	if gs != GS.PLAYING and gs != GS.JUMPSCARE:
		return
	if w.global_position.distance_to(player.global_position) < 13.0:
		hud.subtitle("%s : « %s »" % [speaker, text])


func _on_caught(w: Wife) -> void:
	if gs != GS.PLAYING:
		return
	if Net.is_online():
		var victim = w.player
		var vid := 1
		if victim != player:
			if victim == null or not ("peer_id" in victim):
				w.resume_hunt()
				return
			vid = victim.peer_id
		_net_caught.rpc(vid, wives.find(w), victim.hidden_in != null)
		return
	gs = GS.JUMPSCARE
	snd_rummage.stop()
	var was_hidden := player.hidden_in != null
	player.force_unhide()
	player.enabled = false
	hud.set_hide_overlay("")
	hud.set_gameplay_visible(false)
	for other in wives:
		other.active = false
	# Elle surgit juste devant toi
	var fwd := w.global_position - player.global_position
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = -player.global_transform.basis.z
	fwd = fwd.normalized()
	w.global_position = player.global_position + fwd * 0.75
	w.look_at(Vector3(player.global_position.x, w.global_position.y, player.global_position.z), Vector3.UP)
	if Settings.no_jumpscare:
		# accessibilité : pas de visage en gros plan ni de cri, juste un fondu
		w.visible = false
		hud.set_danger(0.6, 0.0)
	else:
		w.jumpscare_pose()
		player.look_at_point(w.head_position() - Vector3(0, 0.05, 0))
		player.fov_override = 42.0
		snd_scream.play()
		hud.red_flash()
		hud.set_danger(1.0, 1.0)
		# ralenti dramatique sur l'attrape
		Engine.time_scale = 0.3
		get_tree().create_timer(0.9, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
	var who := w.speaker_name()
	var body := ("%s a ouvert ta cachette... et t'a trouvé." if was_hidden else "%s t'a attrapé en pleine chasse au trésor.") % who
	get_tree().create_timer(1.6).timeout.connect(_fail.bind("GRILLÉ !", body, true))


func _fail(title: String, body: String, from_jumpscare: bool = false) -> void:
	if from_jumpscare:
		if gs != GS.JUMPSCARE:
			return
	elif gs != GS.PLAYING:
		return
	gs = GS.GAME_OVER
	_restore_cam()
	if is_wife_local():
		title = "VICTOIRE, MADAME !"
		body = "Les darons n'auront pas leurs bières ce soir. Le match continue... sans eux."
	_tuto = -1
	hud.hide_tutorial()
	extras.end_round()
	director.end_round()
	if _crowd:
		_crowd.stop()
	Engine.time_scale = 1.0
	Progress.add_stat("parties")
	player.force_unhide()
	player.enabled = false
	player.fov_override = -1.0
	for w in wives:
		w.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_gameplay_visible(false)
	hud.set_hide_overlay("")
	hud.set_danger(0.0, 0.0)
	hud.hide_overlay()
	# Records
	var record := ""
	if _debug_run:
		pass
	elif score > Settings.best_score:
		Settings.best_score = score
		record = "NOUVEAU RECORD !"
	if not _debug_run and round_num > Settings.best_round:
		Settings.best_round = round_num
		if record == "":
			record = "Nouveau record de survie !"
	Settings.save_settings()
	var mins := int(run_time / 60.0)
	var secs := int(run_time) % 60
	var stats: Array = [
		["Round atteint", str(round_num)],
		["Bières trouvées", str(total_beers)],
		["Dans ce round", "%d / %d" % [beers_found, beers_total]],
		["Temps survécu", "%d:%02d" % [mins, secs]],
		["Score", str(score)],
		["Meilleur score", str(Settings.best_score)],
	]
	_go_args = [title, body + ("" if Net.is_online() else "\nCe soir, c'est jus de pomme."), stats, record, from_jumpscare and replay.has_replay()]
	menu.show_game_over(_go_args[0], _go_args[1], _go_args[2], _go_args[3], _go_args[4])
	menu.set_online_client(Net.is_online() and not Net.is_host())


func _round_won() -> void:
	var bonus := int(time_left) * 10 * (2 if round_type == "chrono" else 1)
	if round_type == "or":
		bonus += 1500
	score += beers_total * 100 + bonus + 250 * round_num
	_round_won_screen(bonus)


func _restore_cam() -> void:
	if wife_cam and wife_cam.current:
		player.camera.make_current()
	hud.set_prompt("", 0.0)


func _round_won_screen(bonus: int) -> void:
	_restore_cam()
	var caps := director.on_round_won(beers_total, Net.is_online(), not extras.obj.is_empty() and extras.obj.get("done", false))
	director.end_round()
	if _crowd:
		_crowd.stop()
	gs = GS.WON
	_tuto = -1
	hud.hide_tutorial()
	_local_dead = false
	_leave_spectator()
	player.enabled = false
	player.fov_override = -1.0
	_clear_wives()
	player.sit_on_couch(level.couch_sit_pos + _seat_off())
	level.set_tv_halftime(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_gameplay_visible(false)
	hud.set_danger(0.0, 0.0)
	hud.show_overlay("RATÉ... ILS ONT LEURS BIÈRES" if is_wife_local() else "SANTÉ !",
		"Toutes les bières sont sur la table basse et le match reprend.\n\nBières : %d x 100\nBonus temps : %d\nBonus round : %d\n\nScore : %d\n\n+%d capsules  (total : %d)" % [beers_total, bonus, 250 * round_num, score, caps, Progress.capsules],
		_confirm_hint("Appuie sur ENTRÉE pour la mi-temps suivante", "Appuie sur ENTRÉE pour la mi-temps suivante (toute l'équipe)"))


func _on_confirm() -> void:
	if Net.is_online() and not Net.is_host():
		return
	match gs:
		GS.INTRO:
			var d := _make_round_data()
			if Net.is_online():
				_net_begin_round.rpc(d)
			else:
				_begin_round(d)
		GS.WON:
			if Net.is_online():
				_net_intro.rpc(round_num + 1)
			else:
				round_num += 1
				_show_intro()


func _pause() -> void:
	gs = GS.PAUSED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_pause()


func _resume() -> void:
	if Net.is_online():
		_resume_online()
		return
	if gs != GS.PAUSED:
		return
	menu.hide_all()
	gs = GS.PLAYING
	_resume_frame = Engine.get_process_frames()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



# ================================================================ MULTIJOUEUR
# L'hôte fait tourner la vraie partie (IA, bières, chrono). Les clients envoient la position
# de leur daron et reçoivent l'état des femmes, des fouilles et du round.

func _seat_off() -> Vector3:
	if not Net.is_online():
		return Vector3.ZERO
	var n := maxi(1, Net.players.size())
	var i := Net.player_index(Net.my_id())
	return Vector3((i - (n - 1) * 0.5) * 0.75, 0, 0)


func _confirm_hint(solo: String, host_txt: String) -> String:
	if not Net.is_online():
		return solo
	if Net.is_host():
		return host_txt
	return "En attente de l'hôte (%s)..." % Net.player_name(1)


func _refresh_targets() -> void:
	var t: Array = [player]
	for id in puppets:
		t.append(puppets[id])
	for w in wives:
		w.targets = t


func _alive_count() -> int:
	var n := 0
	for id in alive:
		if alive[id]:
			n += 1
	return n


func _team_on_couch() -> bool:
	var c := level.couch_return_pos
	if not _local_dead and not is_wife_local():
		if player.hidden_in != null or Vector2(player.global_position.x - c.x, player.global_position.z - c.z).length() > 2.4:
			return false
	for id in puppets:
		var pup = puppets[id]
		if not pup.alive:
			continue
		if pup.hidden_in != null or Vector2(pup.global_position.x - c.x, pup.global_position.z - c.z).length() > 2.4:
			return false
	return true


func _update_team_label() -> void:
	if not Net.is_online():
		return
	var names: Array = []
	for id in Net.player_ids():
		var ok: bool = alive.get(id, true)
		names.append(Net.player_name(id) + ("" if ok else " (attrapé)"))
	hud.lbl_lives.text = "Équipe : " + ", ".join(names)


func add_score(n: int) -> void:
	if Net.is_host():
		score += n
	else:
		_net_add_score.rpc_id(1, n)


func apply_slow(mult: float, dur: float) -> void:
	if Net.is_host():
		for w in wives:
			w.slow_mult = mult
		_slow_t = dur
	else:
		_net_slow.rpc_id(1, mult, dur)


func _wives_saw_hide(who, hs: HidingSpot) -> void:
	for w in wives:
		if w.puppet or w.player != who:
			continue
		var close := w.global_position.distance_to(who.global_position) < 9.0
		var saw := w.can_see or (w.state == Wife.S.CHASE and w.time_since_seen < 1.0 and close)
		if saw:
			w.check_hiding_spot(hs, true)


# ---------------------------------------------------------------- avatars

func _build_puppets() -> void:
	_clear_puppets()
	for id in Net.player_ids():
		if id == Net.my_id():
			continue
		var pup := RemotePlayer.new()
		pup.peer_id = id
		pup.name = "Daron%d" % id
		pup.level = level
		pup.display_name = Net.player_name(id)
		pup.outfit = Net.outfit_of(id)
		pup.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(pup)
		level.set_layers(pup, 3)
		pup.global_position = level.couch_return_pos
		puppets[id] = pup
	_refresh_targets()


func _clear_puppets() -> void:
	if voice:
		voice.clear()
	for id in puppets:
		if is_instance_valid(puppets[id]):
			puppets[id].queue_free()
	puppets.clear()
	_refresh_targets()


func _on_peer_left(id: int, pname: String) -> void:
	if puppets.has(id):
		puppets[id].queue_free()
		puppets.erase(id)
	alive.erase(id)
	_refresh_targets()
	_update_team_label()
	if Net.in_game:
		hud.flash_msg("%s a quitté la partie." % pname, Color(1, 0.7, 0.4), 2.5)
	if Net.is_host() and gs == GS.PLAYING and _alive_count() == 0:
		_net_fail.rpc("GRILLÉS !", "Plus personne en jeu...")


func _on_session_ended(reason: String) -> void:
	_clear_puppets()
	_menu_open = false
	get_tree().paused = false
	_show_title()
	menu.show_notice(reason)


# ---------------------------------------------------------------- lancement

func _on_mp_launch() -> void:
	if not Net.is_online() or not Net.is_host():
		return
	Net.in_game = true
	var r := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("round"):
			r = maxi(1, int(a.substr(5)))
	_net_start_run.rpc(r, Net.players.size() > 1, menu.wife_choice if Net.players.has(menu.wife_choice) else 0)


@rpc("authority", "call_local", "reliable")
func _net_start_run(start_round: int, big: bool, wpid: int = 0) -> void:
	Net.in_game = true
	wife_pid = wpid
	_set_map(big)
	_build_puppets()
	_on_play()
	if start_round != round_num:
		round_num = start_round
		_debug_run = true
		_show_intro()


@rpc("authority", "call_local", "reliable")
func _net_to_lobby() -> void:
	Net.in_game = false
	_clear_puppets()
	_show_title()
	menu.show_multi()


@rpc("authority", "call_local", "reliable")
func _net_begin_round(d: Dictionary) -> void:
	_begin_round(d)


@rpc("authority", "call_local", "reliable")
func _net_intro(r: int) -> void:
	round_num = r
	_show_intro()


@rpc("authority", "call_local", "reliable")
func _net_round_won(new_score: int, bonus: int) -> void:
	score = new_score
	_round_won_screen(bonus)


@rpc("authority", "call_local", "reliable")
func _net_fail(title: String, body: String) -> void:
	_local_dead = false
	_leave_spectator()
	_fail(title, body)


# ---------------------------------------------------------------- synchro continue

func _net_send(delta: float) -> void:
	_net_t -= delta
	if _net_t > 0.0:
		return
	_net_t = 0.05
	var flags := 0
	if player.crouching:
		flags |= RemotePlayer.F_CROUCH
	if player.sprinting:
		flags |= RemotePlayer.F_SPRINT
	if player.ghost:
		flags |= RemotePlayer.F_GHOST
	if player.search_progress > 0.0:
		flags |= RemotePlayer.F_SEARCH
	if not _local_dead:
		flags |= RemotePlayer.F_ALIVE
	if player.sitting:
		flags |= RemotePlayer.F_SIT
	var hide_idx := level.spots.find(player.hidden_in) if player.hidden_in else -1
	var nz := 0.0 if _local_dead else player.get_noise_radius()
	_net_pstate.rpc(player.global_position, player.rotation.y, flags, hide_idx, nz)
	if Net.is_host() and gs == GS.PLAYING:
		var wd: Array = []
		for w in wives:
			wd.append([w.global_position, w.rotation.y, w.state, w.suspicion])
		_net_wives.rpc(wd)
		if dog and is_instance_valid(dog):
			_net_dog.rpc(dog.global_position, dog.rotation.y, dog.state)
		_tick_t -= 0.05
		if _tick_t <= 0.0:
			_tick_t = 0.5
			_net_tick.rpc(time_left, score, beers_found, beers_total)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _net_pstate(pos: Vector3, yaw: float, flags: int, hide_idx: int, nz: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not puppets.has(id):
		return
	var pup = puppets[id]
	var was_hidden = pup.hidden_in
	pup.apply_state(pos, yaw, flags, hide_idx, nz)
	if Net.is_host() and gs == GS.PLAYING and was_hidden == null and pup.hidden_in != null:
		_wives_saw_hide(pup, pup.hidden_in)


@rpc("authority", "call_remote", "unreliable_ordered")
func _net_wives(data: Array) -> void:
	for i in mini(data.size(), wives.size()):
		var d: Array = data[i]
		wives[i].net_apply(d[0], d[1], int(d[2]), float(d[3]))


@rpc("authority", "call_remote", "unreliable_ordered")
func _net_tick(t: float, sc: int, bf: int, bt: int) -> void:
	time_left = t
	score = sc
	beers_found = bf
	beers_total = bt
	hud.set_beers(beers_found, beers_total)


func _on_said_net(speaker: String, text: String, w: Wife) -> void:
	if Net.is_online() and Net.is_host():
		_net_wife_said.rpc(wives.find(w), speaker, text, w.state == Wife.S.CHASE)


@rpc("authority", "call_remote", "reliable")
func _net_wife_said(idx: int, speaker: String, text: String, red: bool) -> void:
	if idx < 0 or idx >= wives.size():
		return
	var w := wives[idx]
	w.show_line(text, red)
	_on_said(speaker, text, w)


# ---------------------------------------------------------------- fouilles et bières

@rpc("any_peer", "call_remote", "reliable")
func _net_search_done(idx: int, found: bool) -> void:
	if Net.is_host():
		_register_search(idx, found, multiplayer.get_remote_sender_id())


## Hôte : enregistre une fouille (une seule fois par cachette), compte les bières de l'équipe.
func _register_search(idx: int, found: bool, from_id: int) -> void:
	if idx < 0 or idx >= level.spots.size() or _counted.has(idx):
		return
	_counted[idx] = true
	var sp: HidingSpot = level.spots[idx]
	if from_id != 1 and not sp.searched:
		sp.search()
	_net_spot_mark.rpc(idx, from_id)
	if found and sp.has_beer:
		_beers_by[from_id] = int(_beers_by.get(from_id, 0)) + 1
		beers_found += 1
		total_beers += 1
		_net_beers.rpc(beers_found, beers_total, total_beers, Net.player_name(from_id))


@rpc("authority", "call_remote", "reliable")
func _net_spot_mark(idx: int, from_id: int) -> void:
	if from_id == Net.my_id() or idx < 0 or idx >= level.spots.size():
		return
	var sp: HidingSpot = level.spots[idx]
	if not sp.searched:
		sp.search()


@rpc("authority", "call_local", "reliable")
func _net_beers(found: int, total: int, run_total: int, who: String) -> void:
	beers_found = found
	beers_total = total
	total_beers = run_total
	hud.set_beers(found, total)
	if found >= total:
		hud.flash_msg("Toutes les bières ! Tout le monde au canapé !", Color(0.5, 1, 0.5), 3.5)
	elif who != Net.local_name:
		hud.flash_msg("%s a trouvé une bière !  (%d/%d)" % [who, found, total], Color(1, 0.85, 0.3), 2.0)


@rpc("any_peer", "call_remote", "reliable")
func _net_add_score(n: int) -> void:
	if Net.is_host():
		score += clampi(n, 0, 500)


@rpc("any_peer", "call_remote", "reliable")
func _net_slow(mult: float, dur: float) -> void:
	if Net.is_host():
		apply_slow(clampf(mult, 0.2, 1.0), clampf(dur, 0.0, 30.0))


# ---------------------------------------------------------------- objets, bébé

@rpc("any_peer", "call_remote", "reliable")
func _net_pickup_taken(idx: int) -> void:
	extras.remove_pickup(idx)


@rpc("any_peer", "call_remote", "reliable")
func _net_throw(kind: String, pos: Vector3, vel: Vector3) -> void:
	extras.spawn_thrown(kind, pos, vel, multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _net_item_worked() -> void:
	extras.item_result(true)


@rpc("any_peer", "call_remote", "reliable")
func _net_baby_steal() -> void:
	extras.remote_steal()


@rpc("authority", "call_remote", "reliable")
func _net_baby_calm() -> void:
	extras.remote_calm()


# ---------------------------------------------------------------- attrapé / spectateur

@rpc("authority", "call_local", "reliable")
func _net_caught(vid: int, wife_idx: int, was_hidden: bool) -> void:
	alive[vid] = false
	_update_team_label()
	var w: Wife = wives[wife_idx] if wife_idx >= 0 and wife_idx < wives.size() else null
	if vid == Net.my_id():
		_local_jumpscare(w, was_hidden)
	else:
		if puppets.has(vid):
			puppets[vid].set_alive(false)
		hud.flash_msg("%s s'est fait attraper !" % Net.player_name(vid), Color(1, 0.4, 0.3), 2.5)
	if Net.is_host():
		if _alive_count() == 0:
			get_tree().create_timer(1.8).timeout.connect(_all_caught)
		elif w and not w.puppet:
			get_tree().create_timer(2.2).timeout.connect(_resume_wife.bind(w))


func _all_caught() -> void:
	if gs == GS.PLAYING:
		_net_fail.rpc("GRILLÉS !", "Toute l'équipe s'est fait attraper... Ce soir, c'est jus de pomme pour tout le monde.")


func _resume_wife(w: Wife) -> void:
	if is_instance_valid(w) and gs == GS.PLAYING:
		w.resume_hunt()


func _local_jumpscare(w: Wife, was_hidden: bool) -> void:
	_local_dead = true
	snd_rummage.stop()
	player.force_unhide()
	player.enabled = false
	hud.set_hide_overlay("")
	if w:
		var fwd := w.global_position - player.global_position
		fwd.y = 0.0
		if fwd.length() < 0.01:
			fwd = -player.global_transform.basis.z
		fwd = fwd.normalized()
		if w.puppet:
			w.frozen = true
		w.global_position = player.global_position + fwd * 0.75
		w.look_at(Vector3(player.global_position.x, w.global_position.y, player.global_position.z), Vector3.UP)
		w.jumpscare_pose()
		player.look_at_point(w.head_position() - Vector3(0, 0.05, 0))
	player.fov_override = 42.0
	snd_scream.play()
	hud.red_flash()
	hud.set_danger(1.0, 1.0)
	var who := w.speaker_name() if w else "Ta femme"
	hud.flash_msg(("%s a ouvert ta cachette !" if was_hidden else "%s t'a attrapé !") % who, Color(1, 0.35, 0.3), 2.5)
	get_tree().create_timer(1.6).timeout.connect(_after_jumpscare.bind(w))


func _after_jumpscare(w: Wife) -> void:
	player.fov_override = -1.0
	if w and is_instance_valid(w) and w.puppet:
		w.frozen = false
		w.resume_hunt()
	if gs == GS.PLAYING and _local_dead:
		player.sit_on_couch(level.couch_sit_pos + Vector3(0, -30.0, 0))
		_enter_spectator()


func _enter_spectator() -> void:
	_spec_idx = 0
	spec_cam.make_current()
	hud.flash_msg("Éliminé... tu regardes tes potes. Ils peuvent encore gagner le round !", Color(1, 0.8, 0.5), 3.5)


func _leave_spectator() -> void:
	if spec_cam and spec_cam.current:
		player.camera.make_current()


func _update_spectator() -> void:
	var ids: Array = []
	for id in puppets:
		if puppets[id].alive:
			ids.append(id)
	if ids.is_empty():
		hud.set_prompt("Éliminé", 0.0)
		return
	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("hide"):
		_spec_idx += 1
	var t = puppets[ids[_spec_idx % ids.size()]]
	var b := Basis(Vector3.UP, t.yaw)
	var want: Vector3 = t.global_position + b * Vector3(0, 2.3, 2.8)
	spec_cam.global_position = spec_cam.global_position.lerp(want, 0.15)
	spec_cam.look_at(t.global_position + Vector3(0, 1.3, 0), Vector3.UP)
	hud.set_prompt("Éliminé — tu regardes %s   [%s] changer" % [t.display_name, Settings.key_name("interact")], 0.0)


# ---------------------------------------------------------------- menu en ligne (sans pause)

func _toggle_online_menu() -> void:
	_menu_open = not _menu_open
	if _menu_open:
		player.enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		menu.show_pause()
	else:
		_resume_online()


func _resume_online() -> void:
	_menu_open = false
	menu.hide_all()
	_resume_frame = Engine.get_process_frames()
	if not _local_dead:
		player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



func _debug_autolaunch() -> void:
	if Net.is_online() and Net.is_host() and Net.players.size() >= 2 and not Net.in_game:
		Net.lobby_changed.disconnect(_debug_autolaunch)
		if OS.get_cmdline_user_args().has("femme"):
			for id in Net.player_ids():
				if id != 1:
					menu.wife_choice = id
		get_tree().create_timer(1.5).timeout.connect(_on_mp_launch)
		get_tree().create_timer(4.0).timeout.connect(_on_confirm)



# ================================================================ CARTES
# Solo : la maison actuelle (25 pièces). Multijoueur : la grande maison (37 pièces,
# même principe mais une aile en plus) pour que 4 darons ne se marchent pas dessus.

func _set_map(big: bool) -> void:
	if level and level.big_map == big:
		return
	_clear_wives()
	extras.end_round()
	var old := level
	if old:
		remove_child(old)
		old.queue_free()
	level = Level.new()
	level.big_map = big
	level.name = "Level"
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	move_child(level, 0)
	level.build()
	_apply_quality()
	level.player_ref = player
	player.aimed_spot = null
	extras.level = level
	if director:
		director.set_level(level)
	_place_crowd()
	for id in puppets:
		puppets[id].level = level


# ================================================================ souris
# Si la fenêtre perd le focus (autre écran, Alt+Tab, Discord...), Windows libère la souris :
# on la recapture dès qu'on clique dans le jeu ou qu'il reprend le focus.

func _input(event: InputEvent) -> void:
	if gs != GS.PLAYING or _menu_open or menu.is_open():
		return
	if is_wife_local():
		var mm := event as InputEventMouseMotion
		if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var sens := 0.0022 * Settings.sensitivity
			_wife_yaw -= mm.relative.x * sens
			_wife_pitch = clampf(_wife_pitch - mm.relative.y * sens * (-1.0 if Settings.invert_y else 1.0), -1.2, 1.0)
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if gs == GS.PLAYING and not _menu_open and menu and not menu.is_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



# ================================================================ diagnostic

func _debug_state() -> String:
	var t := PackedStringArray()
	t.append("état=%s round=%d carte=%s score=%d bières=%d/%d temps=%.0f" % [GS.keys()[gs], round_num, "grande" if level.big_map else "normale", score, beers_found, beers_total, time_left])
	t.append("en ligne=%s hôte=%s joueurs=%s" % [Net.is_online(), Net.is_host(), Net.players])
	t.append("joueur pos=%s pièce=%s caché=%s mort=%s" % [player.global_position.snapped(Vector3.ONE * 0.01), level.room_of(player.global_position), player.hidden_in != null, _local_dead])
	for w in wives:
		t.append("%s pos=%s pièce=%s état=%s susp=%.2f chemin=%d" % [w.speaker_name(), w.global_position.snapped(Vector3.ONE * 0.01), level.room_of(w.global_position), Wife.S.keys()[w.state], w.suspicion, w.path.size()])
	return "\n".join(t)


# ---------------------------------------------------------------- test automatique de l'IA
# Lancement avec l'argument « iatest » (+ « grande » pour la grande maison) : toutes les pièces
# ouvertes, le joueur est mis hors-jeu, les femmes enchaînent des trajets vers des points
# au hasard (entre les meubles, dans les escaliers...). Chaque blocage est écrit dans
# user://rapports/ia_test.txt, puis le jeu se ferme tout seul.

var _ai_test := false
var _ai_t := 0.0
var _ai_dur := 240.0
var _ai_log: PackedStringArray = []
var _ai_track: Dictionary = {}
var _ai_goals := 0
var _ai_stucks := 0


func _start_ai_test() -> void:
	_ai_test = true
	_set_map(OS.get_cmdline_user_args().has("grande"))
	_on_play()
	round_num = 16
	_debug_run = true
	_show_intro()
	_on_confirm()
	player.ghost = true
	player.sit_on_couch(level.couch_sit_pos + Vector3(0, -30, 0))
	if wives.size() < 2:
		_spawn_wife(true, level.room_center("cuisine"))
	for w in wives:
		w.hear_mult = 0.0
		w.view_dist = 0.1
		w.speed_patrol = 2.2
	_ai_log.append("Test IA — carte %s — %s" % ["grande" if level.big_map else "normale", Time.get_datetime_string_from_system()])
	Engine.time_scale = 2.0


func _ai_test_step(delta: float) -> void:
	_ai_t += delta
	time_left = 999.0
	for w in wives:
		var k := w.get_instance_id()
		if not _ai_track.has(k):
			_ai_track[k] = {"pos": w.global_position, "t": 0.0, "goal": Vector3.ZERO, "goal_t": 0.0}
		var tr: Dictionary = _ai_track[k]
		tr["goal_t"] -= delta
		var arrived: bool = w.path.is_empty() or w.global_position.distance_to(tr["goal"]) < 0.8
		if tr["goal_t"] <= 0.0 or (arrived and tr["goal_t"] < 14.0):
			if arrived and tr["goal"] != Vector3.ZERO:
				_ai_goals += 1
			var keys: Array = level.unlocked.keys()
			keys.shuffle()
			for room in keys:
				if room == "cage d'escalier" or not level.rooms.has(room):
					continue
				var p: Vector3 = level.find_free_point(room, 0.35, 0.0)
				if p != Vector3.INF:
					tr["goal"] = p
					tr["goal_t"] = 20.0
					w.state = Wife.S.INVESTIGATE
					w.investigate_target = p
					w._go_to(p)
					break
		# blocage : moins de 15 cm parcourus en 3 s alors qu'elle a un chemin
		tr["t"] += delta
		if tr["t"] >= 3.0:
			var moved: float = w.global_position.distance_to(tr["pos"])
			if moved < 0.15 and not w.path.is_empty():
				_ai_stucks += 1
				_ai_log.append("BLOCAGE %s à %s (pièce %s) vers %s (pièce %s) état=%s" % [w.speaker_name(), w.global_position.snapped(Vector3.ONE * 0.1), level.room_of(w.global_position), tr["goal"].snapped(Vector3.ONE * 0.1), level.room_of(tr["goal"]), Wife.S.keys()[w.state]])
				tr["goal_t"] = 0.0
			tr["t"] = 0.0
			tr["pos"] = w.global_position
	if _ai_t >= _ai_dur:
		_ai_test = false
		Engine.time_scale = 1.0
		_ai_log.append("Fin : %d trajets réussis, %d blocages." % [_ai_goals, _ai_stucks])
		var nm := "ia_test_%s.txt" % ("grande" if level.big_map else "normale")
		for dest in ["user://rapports/" + nm, "res://" + nm]:
			var f := FileAccess.open(dest, FileAccess.WRITE)
			if f:
				f.store_string("\n".join(_ai_log))
				f.close()
		print("\n".join(_ai_log))
		Reporter.clean_quit()



# ================================================================ DIDACTICIEL (round 1, solo)
# Le round 1 guide le joueur pas à pas. Le chrono ne tourne pas et ta femme ne bouge pas
# tant que les bases ne sont pas apprises. [Entrée] pour passer.

func _tutorial_round() -> bool:
	return round_num == 1 and not Net.is_online() and not _ai_test


func _tutorial_steps() -> Array:
	var mv := "%s %s %s %s" % [Settings.key_name("move_forward"), Settings.key_name("move_left"), Settings.key_name("move_back"), Settings.key_name("move_right")]
	return [
		["eye", "Regarde autour de toi avec la souris (ou les flèches)."],
		["house", "Déplace-toi avec %s." % mv],
		["beer", "Approche-toi d'un meuble, vise-le et MAINTIENS [%s] pour le fouiller. Les bières sont cachées dans les meubles." % Settings.key_name("interact")],
		["noise", "Maintiens [%s] pour t'accroupir : tu avances lentement mais sans bruit. Regarde la jauge de bruit en bas à gauche." % Settings.key_name("crouch")],
		["wind", "Maintiens [%s] en avançant pour courir : rapide, mais très bruyant et fatigant." % Settings.key_name("sprint")],
		["key", "Vise une armoire, un placard ou un lit et appuie sur [%s] pour t'y cacher." % Settings.key_name("hide")],
		["key", "Parfait. Appuie à nouveau sur [%s] pour sortir de ta cachette." % Settings.key_name("hide")],
		["wife", "Attention, ta femme se met à patrouiller ! Si un « ? » apparaît au-dessus d'elle, elle se doute de quelque chose ; un « ! », elle te poursuit : fuis ou cache-toi."],
		["beer", "Trouve toutes les bières (compteur en haut à droite)... le chrono démarre !"],
	]


func _start_tutorial() -> void:
	_tuto = 0
	_tuto_t = 0.0
	_tuto_acc = 0.0
	_tuto_searched = false
	_tuto_was_hidden = false
	_tuto_fwd = -player.camera.global_transform.basis.z
	_tuto_start = player.global_position
	_tutorial_show()


func _tutorial_show() -> void:
	var steps := _tutorial_steps()
	var st: Array = steps[_tuto]
	hud.show_tutorial(st[0], _tuto + 1, steps.size(), st[1], "[Entrée] passer le didacticiel")


func _tutorial_next() -> void:
	_tuto += 1
	_tuto_t = 0.0
	if _tuto >= _tutorial_steps().size():
		_end_tutorial()
		return
	snd_found.pitch_scale = 1.4
	snd_found.play()
	if _tuto == 7:
		for w in wives:
			_activate_wife(w)
	_tutorial_show()


func _end_tutorial() -> void:
	_tuto = -1
	hud.hide_tutorial()
	snd_found.pitch_scale = 1.0
	Settings.tutorial_done = true
	Settings.save_settings()
	for w in wives:
		_activate_wife(w)


func _tutorial_update(delta: float) -> void:
	_tuto_t += delta
	if Input.is_action_just_pressed("confirm"):
		_end_tutorial()
		hud.flash_msg("Didacticiel passé : le chrono démarre !", Color(1, 0.85, 0.4), 2.0)
		return
	var done := false
	match _tuto:
		0:
			var f := -player.camera.global_transform.basis.z
			_tuto_acc += f.angle_to(_tuto_fwd)
			_tuto_fwd = f
			done = _tuto_acc > 1.4
		1:
			done = Vector2(player.global_position.x - _tuto_start.x, player.global_position.z - _tuto_start.z).length() > 2.5
		2:
			done = _tuto_searched
		3:
			_tuto_acc = _tuto_acc + delta if player.crouching else 0.0
			done = _tuto_acc > 1.2
		4:
			_tuto_acc = _tuto_acc + delta if player.sprinting else 0.0
			done = _tuto_acc > 1.2
		5:
			done = player.hidden_in != null
		6:
			done = player.hidden_in == null
		7:
			done = _tuto_t > 9.0
		8:
			done = _tuto_t > 5.0
	if done:
		if _tuto == 2 or _tuto == 3 or _tuto == 4:
			_tuto_acc = 0.0
		hud.flash_msg("Bien joué !", Color(0.5, 1.0, 0.6), 1.0)
		_tutorial_next()


# ---------------------------------------------------------------- test visuel des personnages

var _vit_rigs: Array = []
var _vit_t := 0.0
var _vit_i := 0
const VIT_MODES := ["idle", "move", "run", "search", "crouch", "chase", "comfort", "sit", "scare"]


func _vitrine() -> void:
	var Rig = load("res://scripts/character_rig.gd")
	var base: Vector3 = player.global_position
	var kinds := [[Rig.K.WIFE, Color(0.82, 0.22, 0.27)], [Rig.K.DARON, Color(0.2, 0.45, 0.85)], [Rig.K.MIL, Color(0.52, 0.27, 0.6)]]
	for i in kinds.size():
		var r = Rig.new()
		add_child(r)
		r.setup(kinds[i][0], kinds[i][1])
		r.global_position = base + Vector3(-0.9 + i * 0.9, 0, -1.9)
		r.rotation.y = 0.35 * (i - 1) + PI
		_vit_rigs.append(r)


func _vitrine_step(delta: float) -> void:
	if _vit_rigs.is_empty():
		return
	_vit_t += delta
	if _vit_t > 3.0:
		_vit_t = 0.0
		_vit_i = (_vit_i + 1) % VIT_MODES.size()
		hud.flash_msg("Anim : " + VIT_MODES[_vit_i], Color(1, 1, 1), 2.5)
	var m: String = VIT_MODES[_vit_i]
	for r in _vit_rigs:
		r.mode = m
		r.speed = 0.0
		r.run_override = -1.0
		if m == "move" or m == "chase":
			r.mode = "move" if m == "move" else "chase"
			r.speed = 1.4 if m == "move" else 4.5
			r.run_override = 0.0 if m == "move" else 1.0
		elif m == "run":
			r.mode = "move"
			r.speed = 4.5
			r.run_override = 1.0
		r.set_angry(m == "chase" or m == "scare")
		r.animate(delta)


# ---------------------------------------------------------------- mesure des performances (argument « bench »)

var _bench_on := false
var _bench_rooms: Array = []
var _bench_i := -1
var _bench_t := 0.0
var _bench_frames: Array = []
var _bench_all: Array = []
var _bench_log: Array = []
var _bench_stats := {}
const BENCH_ROOM_TIME := 2.5


func _start_bench() -> void:
	_set_map(OS.get_cmdline_user_args().has("grande"))
	_on_play()
	round_num = 16
	_debug_run = true
	_show_intro()
	_on_confirm()
	player.ghost = true
	for w in wives:
		w.view_dist = 0.1
		w.hear_mult = 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("q="):
			Settings.quality = int(a.substr(2))
			Settings.apply_video()
			_apply_quality()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_bench_rooms = level.node3.keys()
	_bench_log.append("Qualité : %s" % Settings.QUALITY_NAMES[Settings.quality])
	_bench_log.append("Bench — carte %s — %s — %s" % ["grande" if level.big_map else "normale", Time.get_datetime_string_from_system(), OS.get_cmdline_user_args()])
	_bench_log.append("%-22s %7s %7s %7s  %6s %6s %6s  %5s %7s %5s" % ["piece", "fps", "1%bas", "min", "cpu", "gpu", "script", "draws", "prims", "objs"])
	_bench_on = true
	_bench_next()


func _bench_next() -> void:
	_bench_i += 1
	_bench_t = 0.0
	_bench_frames.clear()
	_bench_stats = {"cpu": 0.0, "gpu": 0.0, "scr": 0.0, "draws": 0, "prims": 0, "objs": 0, "n": 0}
	if _bench_i >= _bench_rooms.size():
		_bench_finish()
		return
	var p: Vector3 = level.room_center(_bench_rooms[_bench_i])
	player.stand_at(p, 0.0)
	player.ghost = true


func _bench_step(delta: float) -> void:
	if _bench_i < 0 or _bench_i >= _bench_rooms.size():
		return
	_bench_t += delta
	player.rotation.y += delta * TAU / BENCH_ROOM_TIME
	time_left = 999.0
	if _bench_t < 0.35:
		return  # laisse le temps à la scène de se stabiliser
	_bench_frames.append(delta)
	_bench_all.append(delta)
	var vp := get_viewport().get_viewport_rid()
	_bench_stats["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	_bench_stats["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_bench_stats["scr"] += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	_bench_stats["draws"] = maxi(_bench_stats["draws"], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_bench_stats["prims"] = maxi(_bench_stats["prims"], int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	_bench_stats["objs"] = maxi(_bench_stats["objs"], int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	_bench_stats["n"] += 1
	if _bench_t >= BENCH_ROOM_TIME:
		var r := _fps_summary(_bench_frames)
		var n := maxi(1, int(_bench_stats["n"]))
		_bench_log.append("%-22s %7.0f %7.0f %7.0f  %6.2f %6.2f %6.2f  %5d %7d %5d" % [str(_bench_rooms[_bench_i]).left(22), r[0], r[1], r[2], _bench_stats["cpu"] / n, _bench_stats["gpu"] / n, _bench_stats["scr"] / n, _bench_stats["draws"], _bench_stats["prims"], _bench_stats["objs"]])
		_bench_next()


func _fps_summary(frames: Array) -> Array:
	if frames.is_empty():
		return [0.0, 0.0, 0.0]
	var tot := 0.0
	for f in frames:
		tot += f
	var sorted := frames.duplicate()
	sorted.sort()
	var worst: float = sorted[sorted.size() - 1]
	var k := maxi(1, int(sorted.size() * 0.01))
	var lo := 0.0
	for i in k:
		lo += sorted[sorted.size() - 1 - i]
	return [frames.size() / tot, k / lo, 1.0 / worst]


func _bench_finish() -> void:
	_bench_on = false
	var r := _fps_summary(_bench_all)
	_bench_log.append("")
	_bench_log.append("TOTAL : %.0f fps de moyenne, 1%% bas %.0f, pire image %.0f fps" % [r[0], r[1], r[2]])
	_bench_log.append("Noeuds : %d — objets : %d — mémoire vidéo : %.0f Mo" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var tag := "grande" if level.big_map else "normale"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag += "_" + a.substr(4)
	var txt := "\n".join(_bench_log)
	for path in ["user://bench_%s.txt" % tag, "res://bench_%s.txt" % tag]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(txt)
	print(txt)
	Reporter.clean_quit()


# ---------------------------------------------------------------- événements aléatoires

## Hôte / solo : lance ou arrête un événement chez tout le monde.
func _on_replay() -> void:
	if gs != GS.GAME_OVER:
		return
	replay.play(func(): menu.show_game_over(_go_args[0], _go_args[1], _go_args[2], _go_args[3], _go_args[4]))


func is_wife_local() -> bool:
	return Net.is_online() and wife_pid != 0 and Net.my_id() == wife_pid


func _start_wife_player(w: Wife) -> void:
	player.enabled = false
	player.sit_on_couch(level.couch_sit_pos + Vector3(0, -30.0, 0))
	player.enabled = false
	_wife_yaw = w.rotation.y
	_wife_pitch = 0.0
	_wife_stamina = 1.0
	w.rig.neck.visible = false
	wife_cam.fov = Settings.fov
	wife_cam.make_current()
	hud.flash_msg("TU ES LA FEMME ! Attrape les darons avant qu'ils boivent leurs bières.  [%s] courir · [%s] ouvrir une cachette · tu bouges dans 8 s" % [Settings.key_name("sprint"), Settings.key_name("interact")], Color(1, 0.5, 0.45), 6.0)


func _wife_local_update(delta: float) -> void:
	if wives.is_empty():
		return
	var w: Wife = wives[0]
	if not is_instance_valid(w):
		return
	var kx := Input.get_axis("look_left", "look_right")
	var ky := Input.get_axis("look_up", "look_down")
	_wife_yaw -= kx * 2.4 * Settings.key_look_speed * delta
	_wife_pitch = clampf(_wife_pitch - ky * 1.8 * Settings.key_look_speed * delta, -1.2, 1.0)
	var dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var sprint := Input.is_action_pressed("sprint")
	var run := sprint and _wife_stamina > 0.05 and dir.length() > 0.1
	_wife_stamina = clampf(_wife_stamina + (-0.22 if run else 0.14) * delta, 0.0, 1.0)
	hud.set_stamina(_wife_stamina, _wife_stamina < 0.05)
	if Net.is_host():
		w.ctrl_dir = dir
		w.ctrl_yaw = _wife_yaw
		w.ctrl_sprint = sprint
	else:
		_wife_send_t -= delta
		if _wife_send_t <= 0.0:
			_wife_send_t = 0.05
			_net_wife_input.rpc_id(1, dir, _wife_yaw, sprint)
	if Input.is_action_just_pressed("interact"):
		if Net.is_host():
			_wife_open()
		else:
			_net_wife_open.rpc_id(1)
	wife_cam.global_position = w.head_position() + Vector3(0, 0.02, 0) - Basis(Vector3.UP, _wife_yaw).z * 0.12
	wife_cam.rotation = Vector3(_wife_pitch, _wife_yaw, 0)
	hud.set_prompt("Tu es la femme — %s : courir · %s : ouvrir la cachette devant toi" % [Settings.key_name("sprint"), Settings.key_name("interact")], 0.0)


func _wife_open() -> void:
	if wives.is_empty() or not wives[0].controlled or not wives[0].active:
		return
	var res: String = wives[0].controlled_open(level.spots)
	if res == "empty":
		if wife_pid == Net.my_id():
			hud.flash_msg("Personne là-dedans...", Color(0.85, 0.85, 0.9), 1.4)
		else:
			_net_wife_msg.rpc_id(wife_pid, "Personne là-dedans...")


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _net_wife_input(dir: Vector2, yaw: float, sprint: bool) -> void:
	if not Net.is_host() or multiplayer.get_remote_sender_id() != wife_pid or wives.is_empty():
		return
	var w: Wife = wives[0]
	w.ctrl_dir = dir
	w.ctrl_yaw = yaw
	w.ctrl_sprint = sprint


@rpc("any_peer", "call_remote", "reliable")
func _net_wife_open() -> void:
	if Net.is_host() and multiplayer.get_remote_sender_id() == wife_pid:
		_wife_open()


@rpc("authority", "call_remote", "reliable")
func _net_wife_msg(text: String) -> void:
	hud.flash_msg(text, Color(0.85, 0.85, 0.9), 1.4)


func is_playing() -> bool:
	return gs == GS.PLAYING


func trigger_event(kind: String, on: bool) -> void:
	if Net.is_online():
		_net_event.rpc(kind, on)
	else:
		director.apply_event(kind, on, true)


@rpc("authority", "call_local", "reliable")
func _net_event(kind: String, on: bool) -> void:
	director.apply_event(kind, on, Net.is_host())


# ---------------------------------------------------------------- ambiance : le match à la télé

var _crowd: AudioStreamPlayer3D


func _build_crowd() -> void:
	_crowd = AudioStreamPlayer3D.new()
	_crowd.stream = SFX.crowd()
	_crowd.bus = &"Ambiance"
	_crowd.unit_size = 4.0
	_crowd.max_distance = 30.0
	_crowd.volume_db = -60.0
	_crowd.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_crowd)
	_place_crowd()


func _place_crowd() -> void:
	if _crowd and level and level.tv_glow:
		_crowd.global_position = level.tv_glow.global_position


# ---------------------------------------------------------------- test automatique (argument « autotest »)

var _at_log: Array = []
var _at_denounced := false


func _femme_test(w: Wife) -> void:
	await get_tree().create_timer(9.0).timeout
	var p0 := w.global_position
	for i in 40:
		if Net.is_host():
			break
		_net_wife_input.rpc_id(1, Vector2(0, -1), _wife_yaw, true)
		await get_tree().create_timer(0.05).timeout
	await get_tree().create_timer(0.5).timeout
	print("FEMMETEST déplacement de la femme pilotée : %.2f m" % w.global_position.distance_to(p0))


func _at(msg: String) -> void:
	_at_log.append(msg)
	print("AUTOTEST ", msg)


func _at_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## Vrai clic souris sur le bouton « Langue » des options.
func _at_lang_click() -> void:
	menu.show_options(false)
	await _at_wait(0.4)
	var btn: Button = null
	for n in menu.options_panel.find_children("*", "Button", true, false):
		var b := n as Button
		if b.text == Lang.lang_name() or b.text == Lang.t(Lang.lang_name()):
			btn = b
			break
	if btn == null:
		_at("Bouton langue introuvable")
		return
	var pos := get_viewport().get_final_transform() * (btn.get_global_transform_with_canvas() * (btn.size * 0.5))
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	var hov := get_viewport().gui_get_hovered_control()
	var before := Lang.lang
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame
	await _at_wait(0.3)
	var chain := ""
	var h: Node = hov
	while h and h is Control:
		chain += "%s(%s,f%d) < " % [h.get_class(), str((h as Control).get_global_rect()), (h as Control).mouse_filter]
		h = h.get_parent()
	_at("Clic options langue : %s -> %s / bouton=%s rect=%s / survol: %s" % [before, Lang.lang, btn.text, str(btn.get_global_rect()), chain])
	menu.hide_all()


func _autotest() -> void:
	_at("Lang : " + Lang.lang)
	await _at_lang_click()
	await _at_lang_click()
	var old_lang := Lang.lang
	Lang.lang = "en"
	_at("EN1 " + Lang.t("Capsules : 0   ·   Succès : 0 / 16"))
	_at("EN2 " + Lang.t("Trouve les 3 bières !"))
	_at("EN3 " + Lang.t("Une bière dans la commode !  (1/3)"))
	_at("EN4 " + Lang.t("Toutes les bières sont sur la table basse et le match reprend.\n\nBières : 3 x 100\nBonus temps : 2000\nBonus round : 250\n\nScore : 2550\n\n+30 capsules  (total : 30)"))
	Lang.lang = old_lang
	_set_map(false)
	_on_play()
	round_num = 12
	_debug_run = true
	_show_intro()
	_on_confirm()
	await _at_wait(1.0)
	var teen: Wife = null
	for w in wives:
		if w.is_teen:
			teen = w
	_at("Round 12 : femmes=%d ado=%s chien=%s" % [wives.size(), teen != null, dog != null])
	var moved := 0
	for sp in level.spots:
		if level._orig_xf.has(sp) and sp.global_transform.origin.distance_to(level._orig_xf[sp].origin) > 0.05:
			moved += 1
	_at("Meubles déplacés : %d (graine %d)" % [moved, _layout_seed])
	# l'ado voit le daron
	for w in wives:
		w.active = false
	if teen:
		teen.denounced.connect(func(_p, _s): _at_denounced = true)
		teen.activate()
		var fwd := -teen.global_transform.basis.z
		fwd.y = 0.0
		player.stand_at(teen.global_position + fwd.normalized() * 2.0, 0.0)
		player.look_at_point(teen.head_position())
		await _at_wait(4.0)
		_at("Ado a dénoncé : %s" % _at_denounced)
		teen.active = false
	# le chien flaire les bières
	if dog:
		player.beer_count = 2
		var dp := dog.global_position
		player.stand_at(dp + Vector3(2.5, 0, 0), 0.0)
		await _at_wait(4.0)
		_at("Chien : état=%d (2=suit, 3=aboie) distance=%.1f" % [dog.state, dog.global_position.distance_to(player.global_position)])
	# attrape -> replay
	var w0: Wife = wives[0]
	w0.active = true
	w0.player = player
	w0.global_position = player.global_position + Vector3(0.8, 0, 0)
	w0._catch()
	await _at_wait(3.0)
	_at("Game over : %s, replay dispo : %s" % [gs == GS.GAME_OVER, replay.has_replay()])
	_on_replay()
	await _at_wait(2.0)
	_at("Replay en cours : %s" % replay.active)
	await _at_wait(10.0)
	_at("Replay fini : %s" % (not replay.active))
	var f := FileAccess.open("res://autotest.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_at_log))
	Reporter.clean_quit()
