extends Node
## Réglages du joueur (autoload "Settings") : sensibilité, champ de vision,
## volume, inversion souris et touches. Sauvegardés dans user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"

const ACTIONS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "look_left", "look_right", "look_up", "look_down", "sprint", "crouch", "interact", "hide", "use_item", "use_perk", "flashlight", "photo", "talk", "pause"]

const LABELS := {
	"move_forward": "Avancer",
	"move_back": "Reculer",
	"move_left": "Aller à gauche",
	"move_right": "Aller à droite",
	"look_left": "Tourner la caméra à gauche",
	"look_right": "Tourner la caméra à droite",
	"look_up": "Regarder en haut",
	"look_down": "Regarder en bas",
	"sprint": "Courir",
	"crouch": "S'accroupir",
	"interact": "Fouiller",
	"hide": "Se cacher / sortir",
	"use_item": "Lancer un objet",
	"use_perk": "Activer un atout",
	"flashlight": "Lampe torche",
	"photo": "Mode photo",
	"talk": "Parler (chat vocal)",
	"pause": "Pause",
}

# Touches physiques (position QWERTY) : W = Z sur un clavier AZERTY
const DEFAULTS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"look_left": KEY_LEFT,
	"look_right": KEY_RIGHT,
	"look_up": KEY_UP,
	"look_down": KEY_DOWN,
	"sprint": KEY_SHIFT,
	"crouch": KEY_CTRL,
	"interact": KEY_E,
	"hide": KEY_F,
	"use_item": KEY_G,
	"use_perk": KEY_R,
	"flashlight": KEY_L,
	"photo": KEY_P,
	"talk": KEY_V,
	"pause": KEY_ESCAPE,
}

var sensitivity := 1.0
var fov := 75.0
var volume := 0.8
var invert_y := false
var key_look_speed := 1.0
var touchpad_sens := 1.0
var best_score := 0
var best_round := 0
var player_name := ""
var tutorial_done := false
var last_code := ""
var host_port := 7777
var bindings: Dictionary = {}
## Images/s : 0 = synchro écran (VSync), -1 = illimité, sinon plafond fixe
var fps_limit := 0
## Qualité : 0 = haute, 1 = moyenne, 2 = performance
var quality := 0
var show_fps := false
var sfx_volume := 1.0
var ambience_volume := 0.7
var colorblind := false
var subtitles := true
var text_scale := 1.0
var no_jumpscare := false
var random_furniture := true
var language := ""
var voice_mode := 0   # 0 = appuyer pour parler, 1 = micro ouvert, 2 = désactivé
var voice_volume := 1.0
const FPS_CHOICES := [0, 60, 120, 144, 165, 180, 240, -1]
const QUALITY_NAMES := ["Haute", "Moyenne", "Performance"]
const VOICE_NAMES := ["Appuyer pour parler", "Micro ouvert", "Désactivé"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	get_tree().node_added.connect(_route_audio)
	load_settings()
	apply_inputs()
	apply_video()
	apply_audio(false)
	var tw := create_tween()
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001))), 0.0, volume, 1.5)


func load_settings() -> void:
	bindings = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	sensitivity = float(cf.get_value("controls", "sensitivity", 1.0))
	fov = float(cf.get_value("video", "fov", 75.0))
	volume = float(cf.get_value("audio", "volume", 0.8))
	invert_y = bool(cf.get_value("controls", "invert_y", false))
	key_look_speed = float(cf.get_value("controls", "key_look_speed", 1.0))
	touchpad_sens = float(cf.get_value("controls", "touchpad_sens", 1.0))
	best_score = int(cf.get_value("stats", "best_score", 0))
	best_round = int(cf.get_value("stats", "best_round", 0))
	player_name = str(cf.get_value("online", "name", ""))
	tutorial_done = bool(cf.get_value("stats", "tutorial_done", false))
	last_code = str(cf.get_value("online", "last_code", ""))
	host_port = int(cf.get_value("online", "port", 7777))
	fps_limit = int(cf.get_value("video", "fps_limit", 0))
	quality = int(cf.get_value("video", "quality", 0))
	show_fps = bool(cf.get_value("video", "show_fps", false))
	sfx_volume = float(cf.get_value("audio", "sfx", 1.0))
	ambience_volume = float(cf.get_value("audio", "ambience", 0.7))
	colorblind = bool(cf.get_value("access", "colorblind", false))
	subtitles = bool(cf.get_value("access", "subtitles", true))
	text_scale = float(cf.get_value("access", "text_scale", 1.0))
	no_jumpscare = bool(cf.get_value("access", "no_jumpscare", false))
	random_furniture = bool(cf.get_value("game", "random_furniture", true))
	language = str(cf.get_value("game", "language", ""))
	voice_mode = int(cf.get_value("audio", "voice_mode", 0))
	voice_volume = float(cf.get_value("audio", "voice_volume", 1.0))
	for a in ACTIONS:
		bindings[a] = int(cf.get_value("keys", a, DEFAULTS[a]))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("controls", "sensitivity", sensitivity)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("controls", "key_look_speed", key_look_speed)
	cf.set_value("controls", "touchpad_sens", touchpad_sens)
	cf.set_value("stats", "best_score", best_score)
	cf.set_value("stats", "best_round", best_round)
	cf.set_value("video", "fov", fov)
	cf.set_value("video", "fps_limit", fps_limit)
	cf.set_value("video", "quality", quality)
	cf.set_value("video", "show_fps", show_fps)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "ambience", ambience_volume)
	cf.set_value("access", "colorblind", colorblind)
	cf.set_value("access", "subtitles", subtitles)
	cf.set_value("access", "text_scale", text_scale)
	cf.set_value("access", "no_jumpscare", no_jumpscare)
	cf.set_value("game", "random_furniture", random_furniture)
	cf.set_value("game", "language", language)
	cf.set_value("audio", "voice_mode", voice_mode)
	cf.set_value("audio", "voice_volume", voice_volume)
	cf.set_value("audio", "volume", volume)
	cf.set_value("online", "name", player_name)
	cf.set_value("stats", "tutorial_done", tutorial_done)
	cf.set_value("online", "last_code", last_code)
	cf.set_value("online", "port", host_port)
	for a in ACTIONS:
		cf.set_value("keys", a, bindings[a])
	cf.save(PATH)
	changed.emit()


func fps_limit_text() -> String:
	if fps_limit == 0:
		return "Synchro écran"
	if fps_limit < 0:
		return "Illimité"
	return "%d" % fps_limit


## Synchro verticale / plafond d'images par seconde / anticrénelage selon la qualité.
func apply_video() -> void:
	if fps_limit == 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		Engine.max_fps = 0
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = maxi(0, fps_limit)
	var vp := get_tree().root if is_inside_tree() else null
	if vp:
		vp.msaa_3d = Viewport.MSAA_2X if quality == 0 else Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if quality == 0 else Viewport.SCREEN_SPACE_AA_FXAA


func reset_keys() -> void:
	bindings = DEFAULTS.duplicate()
	apply_inputs()
	save_settings()


func set_binding(action: String, physical_key: int) -> void:
	bindings[action] = physical_key
	apply_inputs()
	save_settings()


func apply_inputs() -> void:
	for a in ACTIONS:
		_reset_action(a)
		_add_key(a, int(bindings[a]))
	# Raccourcis fixes en plus des touches choisies
	# Pavé numérique en secours pour la caméra
	_add_key("look_left", KEY_KP_4)
	_add_key("look_right", KEY_KP_6)
	_add_key("look_up", KEY_KP_8)
	_add_key("look_down", KEY_KP_2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("interact", click)
	var rclick := InputEventMouseButton.new()
	rclick.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("hide", rclick)
	_reset_action("confirm")
	for k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_add_key("confirm", k)
	_add_gamepad()


## Manette (Xbox / PlayStation / Steam Deck) : en plus du clavier, non modifiable pour l'instant.
func _add_gamepad() -> void:
	_add_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_add_axis("use_item", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_axis("sprint", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_button("sprint", JOY_BUTTON_LEFT_STICK)
	_add_button("crouch", JOY_BUTTON_B)
	_add_button("interact", JOY_BUTTON_A)
	_add_button("hide", JOY_BUTTON_X)
	_add_button("use_perk", JOY_BUTTON_Y)
	_add_button("flashlight", JOY_BUTTON_DPAD_UP)
	_add_button("photo", JOY_BUTTON_DPAD_DOWN)
	_add_button("talk", JOY_BUTTON_LEFT_SHOULDER)
	_add_button("pause", JOY_BUTTON_START)
	_add_button("confirm", JOY_BUTTON_A)
	_add_button("confirm", JOY_BUTTON_START)
	for a in ["move_forward", "move_back", "move_left", "move_right", "look_left", "look_right", "look_up", "look_down"]:
		InputMap.action_set_deadzone(a, 0.2)


func _add_axis(a: String, axis: int, dir: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = dir
	InputMap.action_add_event(a, ev)


func _add_button(a: String, b: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b as JoyButton
	InputMap.action_add_event(a, ev)


func _reset_action(a: String) -> void:
	if InputMap.has_action(a):
		InputMap.action_erase_events(a)
	else:
		InputMap.add_action(a)


func _add_key(a: String, physical: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = physical as Key
	InputMap.action_add_event(a, ev)


func apply_audio(master: bool = true) -> void:
	if master:
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	var fx := AudioServer.get_bus_index("Effets")
	if fx >= 0:
		AudioServer.set_bus_volume_db(fx, linear_to_db(maxf(sfx_volume, 0.0001)))
	var amb := AudioServer.get_bus_index("Ambiance")
	if amb >= 0:
		AudioServer.set_bus_volume_db(amb, linear_to_db(maxf(ambience_volume, 0.0001)))


## Deux bus audio sous le principal : « Effets » (tout le jeu) et « Ambiance » (le match à la télé).
func _make_buses() -> void:
	# limiteur sur la sortie : plus aucun son ne peut « exploser » les oreilles
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.5
		lim.pre_gain_db = -2.0
		AudioServer.add_bus_effect(0, lim)
	# au lancement, le son monte en douceur
	AudioServer.set_bus_volume_db(0, -60.0)
	for nm in ["Effets", "Ambiance"]:
		if AudioServer.get_bus_index(nm) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Master")


## Tout son créé par le jeu passe par « Effets » (sauf ceux déjà rangés ailleurs).
func _route_audio(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D:
		if n.bus == &"Master":
			n.bus = &"Effets"


## Nom lisible de la touche (adapté à la disposition du clavier, ex. "Z" en AZERTY).
func key_name(action: String) -> String:
	if not bindings.has(action):
		return "?"
	var pc: int = bindings[action]
	var kc := DisplayServer.keyboard_get_keycode_from_physical(pc as Key)
	var s := OS.get_keycode_string(kc)
	if s == "":
		s = OS.get_keycode_string(pc as Key)
	return s.to_upper()
