extends Node
## Autoload « Reporter » : journal des erreurs, détection des plantages et rapports de bug.
##
## - Toutes les erreurs du moteur et des scripts sont gardées en mémoire (Logger Godot).
## - Au démarrage, si la session précédente ne s'est pas fermée proprement (plantage, fenêtre tuée),
##   un rapport est créé automatiquement dans le dossier « rapports » du jeu.
## - Le menu pause propose « Signaler un bug » : rapport avec l'état de la partie.
## - Envoi automatique optionnel vers un webhook Discord (gratuit) si REPORT_WEBHOOK est renseigné.

signal report_saved(path: String)

## Coller ici l'URL d'un webhook Discord (Paramètres du salon > Intégrations > Webhooks) pour recevoir
## les rapports automatiquement. Vide = rapports seulement enregistrés sur le PC du joueur.
const REPORT_WEBHOOK := ""

const DIR := "user://rapports"
const LOCK := "user://session.lock"
const MAX_ERRORS := 200

var errors: Array[String] = []
var crashed_last_time := false
var last_crash_report := ""
var game_state_provider: Callable

var _mutex := Mutex.new()
var _logger: Logger


class ErrorCatcher extends Logger:
	var owner_ref: WeakRef

	func _log_error(function: String, file: String, line: int, _code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var o = owner_ref.get_ref()
		if o == null:
			return
		var kind := "ERREUR"
		if error_type == Logger.ERROR_TYPE_WARNING:
			kind = "AVERTISSEMENT"
		elif error_type == Logger.ERROR_TYPE_SCRIPT:
			kind = "ERREUR SCRIPT"
		elif error_type == Logger.ERROR_TYPE_SHADER:
			kind = "ERREUR SHADER"
		o._push("%s %s : %s (%s:%d dans %s)" % [Time.get_time_string_from_system(), kind, rationale, file.get_file(), line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	DirAccess.make_dir_recursive_absolute(DIR)
	_logger = ErrorCatcher.new()
	_logger.owner_ref = weakref(self)
	OS.add_logger(_logger)
	if FileAccess.file_exists(LOCK):
		crashed_last_time = true
		last_crash_report = _write_report("plantage", "La session précédente ne s'est pas fermée normalement.", _previous_log())
	var f := FileAccess.open(LOCK, FileAccess.WRITE)
	if f:
		f.store_string(Time.get_datetime_string_from_system())
		f.close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		clean_quit()


## Fermeture propre : efface le marqueur de session puis quitte.
func clean_quit() -> void:
	if FileAccess.file_exists(LOCK):
		DirAccess.remove_absolute(LOCK)
	if _logger:
		OS.remove_logger(_logger)
	get_tree().quit()


func _push(line: String) -> void:
	_mutex.lock()
	errors.append(line)
	if errors.size() > MAX_ERRORS:
		errors.remove_at(0)
	_mutex.unlock()


func error_count() -> int:
	return errors.size()


## Rapport demandé par le joueur (menu pause).
func report_bug(note: String = "") -> String:
	var path := _write_report("bug", note, "")
	return path


func open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(DIR))


func _write_report(kind: String, note: String, extra_log: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/%s_%s.txt" % [DIR, kind, stamp]
	var t := PackedStringArray()
	t.append("=== Le Daron à la Mi-Temps — rapport (%s) ===" % kind)
	t.append("Date : %s" % Time.get_datetime_string_from_system())
	t.append("Version du jeu : %s   Godot : %s" % [ProjectSettings.get_setting("application/config/version", "dev"), Engine.get_version_info()["string"]])
	t.append("Système : %s %s   Processeur : %s (%d cœurs)" % [OS.get_name(), OS.get_version(), OS.get_processor_name(), OS.get_processor_count()])
	t.append("Carte graphique : %s — %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	t.append("Écran : %s   Fenêtre : %s" % [DisplayServer.screen_get_size(), DisplayServer.window_get_size()])
	t.append("Mémoire statique : %.1f Mo   FPS : %d" % [OS.get_static_memory_usage() / 1048576.0, Engine.get_frames_per_second()])
	if note != "":
		t.append("Note : " + note)
	if game_state_provider.is_valid():
		t.append("")
		t.append("--- État de la partie ---")
		t.append(str(game_state_provider.call()))
	t.append("")
	t.append("--- Erreurs de cette session (%d) ---" % errors.size())
	_mutex.lock()
	for e in errors:
		t.append(e)
	_mutex.unlock()
	if extra_log != "":
		t.append("")
		t.append("--- Fin du journal de la session précédente ---")
		t.append(extra_log)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(t))
		f.close()
	_send(path, "\n".join(t))
	report_saved.emit(path)
	return path


## Les 150 dernières lignes du journal de la session précédente (Godot en garde un par lancement).
func _previous_log() -> String:
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return "(pas de journal)"
	var files: Array = []
	for fn in dir.get_files():
		if fn.ends_with(".log"):
			files.append(fn)
	files.sort()
	# le plus récent horodaté = la session précédente (godot.log est celle qui commence)
	var prev := ""
	for i in range(files.size() - 1, -1, -1):
		if files[i] != "godot.log":
			prev = files[i]
			break
	if prev == "":
		return "(pas de journal précédent)"
	var txt := FileAccess.get_file_as_string("user://logs/" + prev)
	var lines := txt.split("\n")
	return "\n".join(lines.slice(maxi(0, lines.size() - 150)))


func _send(path: String, content: String) -> void:
	if REPORT_WEBHOOK == "" or not is_inside_tree():
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, _c, _h, _b): http.queue_free())
	var body := JSON.stringify({"content": "Rapport : %s\n```%s```" % [path.get_file(), content.substr(0, 1800)]})
	http.request(REPORT_WEBHOOK, ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
