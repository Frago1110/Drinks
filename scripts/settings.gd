extends Node
## Réglages du joueur (autoload "Settings") : sensibilité, champ de vision,
## volume, inversion souris et touches. Sauvegardés dans user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"

const ACTIONS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "look_left", "look_right", "look_up", "look_down", "sprint", "crouch", "interact", "hide", "use_item", "use_perk", "pause"]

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
const FPS_CHOICES := [0, 60, 120, 144, 165, 180, 240, -1]
const QUALITY_NAMES := ["Haute", "Moyenne", "Performance"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_inputs()
	apply_audio()
	apply_video()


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


func _reset_action(a: String) -> void:
	if InputMap.has_action(a):
		InputMap.action_erase_events(a)
	else:
		InputMap.add_action(a)


func _add_key(a: String, physical: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = physical as Key
	InputMap.action_add_event(a, ev)


func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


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
