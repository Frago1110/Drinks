extends Node
## Réseau (autoload « Net ») : multijoueur en ligne Hôte / Client avec ENetMultiplayerPeer.
##
## - L'hôte héberge la partie depuis son PC (listen server) : aucun serveur payant.
## - Le port est ouvert automatiquement sur la box via UPnP (intégré à Godot) quand c'est possible.
## - Les amis rejoignent avec un code d'invitation (IP + port encodés) ou directement « ip:port ».
## - Connexions directes uniquement, aucun relais.

signal lobby_changed
signal hosted(ok: bool, message: String)
signal upnp_finished(ok: bool, message: String)
signal joined
signal join_failed(reason: String)
signal session_ended(reason: String)
signal peer_left(id: int, player_name: String)

const VERSION := "1.0"
const DEFAULT_PORT := 7777
const MAX_CLIENTS := 3
const CODE_PREFIX := "DARON-"
const JOIN_TIMEOUT := 10.0

var players: Dictionary = {}   # id réseau -> {"name": String}
var local_name := "Daron"
var port := DEFAULT_PORT
var public_ip := ""
var lan_ip := ""
var invite_code := ""
var lan_code := ""
var upnp_ok := false
var upnp_running := false
var upnp_message := ""
var in_game := false

var _upnp: UPNP = null
var _upnp_thread: Thread = null
var _joining := false
var _join_t := 0.0
var _joined_emitted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	lan_ip = _find_lan_ip()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_remove_port_mapping()


func _process(delta: float) -> void:
	if _joining:
		_join_t += delta
		if _join_t > JOIN_TIMEOUT:
			_joining = false
			close()
			join_failed.emit("Pas de réponse de l'hôte. Vérifie le code et que son port est bien ouvert (UPnP ou redirection).")


# ---------------------------------------------------------------- état

func is_online() -> bool:
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer:
		return false
	return mp.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return not is_online() or multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1


func player_ids() -> Array:
	var ids := players.keys()
	ids.sort()
	return ids


func player_name(id: int) -> String:
	if players.has(id):
		return str(players[id]["name"])
	return "Joueur %d" % id


func player_index(id: int) -> int:
	var ids := player_ids()
	var i := ids.find(id)
	return maxi(i, 0)


# ---------------------------------------------------------------- héberger

func host(name: String, p: int = DEFAULT_PORT) -> void:
	close()
	local_name = _clean(name)
	port = clampi(p, 1024, 65535)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		hosted.emit(false, "Impossible d'ouvrir le port %d sur ce PC (déjà utilisé ?)." % port)
		return
	peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	players = {1: {"name": local_name, "outfit": Progress.outfit()}}
	lan_code = make_code(lan_ip, port)
	invite_code = lan_code
	hosted.emit(true, "")
	lobby_changed.emit()
	_start_upnp()


func _start_upnp() -> void:
	upnp_ok = false
	upnp_running = true
	public_ip = ""
	upnp_message = "Ouverture automatique du port sur ta box (UPnP)..."
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_work.bind(port))


## Tourne dans un thread : la découverte UPnP peut prendre quelques secondes.
func _upnp_work(p: int) -> void:
	var u := UPNP.new()
	var ok := false
	var ip := ""
	var msg := ""
	var res := u.discover(2500, 2, "InternetGatewayDevice")
	if res == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
		var r := u.add_port_mapping(p, p, "Le Daron a la Mi-Temps", "UDP", 0)
		if r == UPNP.UPNP_RESULT_SUCCESS:
			ip = u.query_external_address()
			ok = ip != ""
			if not ok:
				msg = "la box n'a pas donné son adresse publique"
		else:
			msg = "la box a refusé l'ouverture du port (UPnP désactivé ?)"
	else:
		msg = "aucune box compatible UPnP trouvée"
	call_deferred("_upnp_done", ok, ip, msg, u)


func _upnp_done(ok: bool, ip: String, msg: String, u: UPNP) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	upnp_running = false
	if not is_online() or not multiplayer.is_server():
		# la partie a été fermée pendant la recherche
		if ok:
			u.delete_port_mapping(port, "UDP")
		return
	if ok:
		_upnp = u
		upnp_ok = true
		public_ip = ip
		invite_code = make_code(ip, port)
		if _is_private(ip):
			upnp_message = "Ta box est derrière un CGNAT : tes amis hors de chez toi ne pourront pas se connecter. Demande une IPv4 publique à ton opérateur (souvent gratuit)."
			upnp_finished.emit(false, upnp_message)
		else:
			upnp_message = "Port %d ouvert automatiquement : ton code marche via Internet." % port
			upnp_finished.emit(true, upnp_message)
	else:
		upnp_ok = false
		upnp_message = "Ta box n'a pas ouvert le port toute seule : le code marche chez toi (même Wi-Fi). Pour jouer via Internet, redirige le port UDP %d vers ce PC (%s) dans ta box, puis entre ton IP publique." % [port, lan_ip]
		upnp_finished.emit(false, upnp_message)
	lobby_changed.emit()


## Pour l'hôte dont la box ne gère pas l'UPnP : il saisit son IP publique (port redirigé à la main).
func set_public_ip(ip: String) -> bool:
	ip = ip.strip_edges()
	if not ip.is_valid_ip_address() or ip.contains(":"):
		return false
	public_ip = ip
	invite_code = make_code(ip, port)
	lobby_changed.emit()
	return true


func _remove_port_mapping() -> void:
	if _upnp:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null
	upnp_ok = false


# ---------------------------------------------------------------- rejoindre

func join(code_or_ip: String, name: String) -> void:
	close()
	local_name = _clean(name)
	var addr := parse_code(code_or_ip)
	if addr.is_empty():
		join_failed.emit("Code d'invitation invalide.")
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(str(addr[0]), int(addr[1]))
	if err != OK:
		join_failed.emit("Impossible de lancer la connexion (%d)." % err)
		return
	peer.get_host().compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = peer
	_joining = true
	_join_t = 0.0
	_joined_emitted = false


func _on_connected() -> void:
	_register.rpc_id(1, local_name, VERSION)
	_set_outfit.rpc_id(1, Progress.outfit())


func _on_connection_failed() -> void:
	_joining = false
	close()
	join_failed.emit("Connexion impossible : vérifie le code et que l'hôte a bien ouvert son port.")


@rpc("any_peer", "call_remote", "reliable")
func _register(name: String, version: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_kick(id, "Ta version du jeu est différente de celle de l'hôte.")
		return
	if in_game:
		_kick(id, "La partie a déjà commencé. Attends la fin pour la rejoindre.")
		return
	if players.size() >= MAX_CLIENTS + 1:
		_kick(id, "La partie est pleine (%d joueurs max)." % (MAX_CLIENTS + 1))
		return
	players[id] = {"name": _unique_name(_clean(name))}
	_sync_players()


@rpc("any_peer", "call_remote", "reliable")
func _set_outfit(o: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id):
		players[id]["outfit"] = o
		_sync_players()


func outfit_of(id: int) -> Dictionary:
	if players.has(id) and players[id].has("outfit"):
		return players[id]["outfit"]
	return {}


func _kick(id: int, reason: String) -> void:
	_kicked.rpc_id(id, reason)
	get_tree().create_timer(0.4).timeout.connect(_drop_peer.bind(id))


func _drop_peer(id: int) -> void:
	if is_online() and multiplayer.is_server():
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("authority", "call_remote", "reliable")
func _kicked(reason: String) -> void:
	_joining = false
	close()
	join_failed.emit(reason)


func _sync_players() -> void:
	_set_players.rpc(players)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _set_players(p: Dictionary) -> void:
	players = p
	if not _joined_emitted:
		_joined_emitted = true
		_joining = false
		joined.emit()
	lobby_changed.emit()


# ---------------------------------------------------------------- connexions / déconnexions

func _on_peer_connected(_id: int) -> void:
	pass   # l'hôte attend que le joueur s'annonce (_register)


func _on_peer_disconnected(id: int) -> void:
	if not players.has(id):
		return
	var n := player_name(id)
	players.erase(id)
	if multiplayer.is_server():
		_sync_players()
	else:
		lobby_changed.emit()
	peer_left.emit(id, n)


func _on_server_disconnected() -> void:
	_end_session("L'hôte a fermé la partie (ou la connexion a été perdue).")


func _end_session(reason: String) -> void:
	close()
	session_ended.emit(reason)


## Ferme la partie (hôte) ou quitte la partie (client).
func close() -> void:
	_joining = false
	_remove_port_mapping()
	var mp := multiplayer.multiplayer_peer
	if mp and not (mp is OfflineMultiplayerPeer):
		mp.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	in_game = false
	invite_code = ""
	public_ip = ""
	upnp_message = ""
	lobby_changed.emit()


# ---------------------------------------------------------------- codes d'invitation

## Code compact « DARON-xxxxxxxx » : 4 octets d'IPv4 + 2 octets de port, en base64.
func make_code(ip: String, p: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return "%s:%d" % [ip, p]
	var b := PackedByteArray()
	for s in parts:
		b.append(int(s) & 255)
	b.append((p >> 8) & 255)
	b.append(p & 255)
	var s64 := Marshalls.raw_to_base64(b).replace("=", "").replace("+", "-").replace("/", "_")
	return CODE_PREFIX + s64


## Accepte un code « DARON-... », « ip:port » ou juste « ip ». Renvoie [ip, port] ou [].
func parse_code(text: String) -> Array:
	var t := text.strip_edges()
	if t.to_upper().begins_with(CODE_PREFIX):
		var s := t.substr(CODE_PREFIX.length()).replace("-", "+").replace("_", "/")
		while s.length() % 4 != 0:
			s += "="
		var b := Marshalls.base64_to_raw(s)
		if b.size() != 6:
			return []
		return ["%d.%d.%d.%d" % [b[0], b[1], b[2], b[3]], (b[4] << 8) | b[5]]
	var p := DEFAULT_PORT
	var ip := t
	if t.count(":") == 1:
		ip = t.get_slice(":", 0)
		p = int(t.get_slice(":", 1))
	if ip == "" or p <= 0:
		return []
	if not ip.is_valid_ip_address():
		# nom d'hôte (ex. DNS dynamique gratuit)
		var resolved := IP.resolve_hostname(ip, IP.TYPE_IPV4)
		if resolved == "":
			return []
		ip = resolved
	return [ip, p]


# ---------------------------------------------------------------- outils

func _find_lan_ip() -> String:
	var best := ""
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			if best == "" or a.begins_with("192.168."):
				best = a
	return best if best != "" else "127.0.0.1"


func _is_private(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4:
		return false
	var a := int(p[0])
	var b := int(p[1])
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 100 and b >= 64 and b <= 127)


func _clean(n: String) -> String:
	n = n.strip_edges().replace("\n", " ")
	if n == "":
		n = "Daron"
	return n.substr(0, 16)


func _unique_name(n: String) -> String:
	var names: Array = []
	for id in players:
		names.append(str(players[id]["name"]))
	var out := n
	var k := 2
	while names.has(out):
		out = "%s %d" % [n, k]
		k += 1
	return out
