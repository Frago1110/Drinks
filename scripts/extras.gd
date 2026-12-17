extends Node3D
## Bonus de gameplay : objets de diversion (tous les 5 rounds), bébé (dès le round 10),
## objectif du round et atouts (de plus en plus puissants au fil des rounds).

const MU = preload("res://scripts/mesh_util.gd")
const SFX = preload("res://scripts/sfx.gd")
const Pickup = preload("res://scripts/pickup.gd")
const Baby = preload("res://scripts/baby.gd")
const HidingSpot = preload("res://scripts/hiding_spot.gd")
const Wife = preload("res://scripts/wife.gd")

const ITEMS := {
	"reveil": {"name": "Réveil", "radius": 13.0, "ring": 7.0, "stay": 7.0, "fuse": 0.5},
	"petard": {"name": "Pétard", "radius": 22.0, "ring": 0.0, "stay": 5.0, "fuse": 1.8},
	"radio": {"name": "Radio", "radius": 10.0, "ring": 12.0, "stay": 11.0, "fuse": 0.5},
}

const PERKS := {
	"fantome": {"name": "Mode fantôme", "desc": "elle ne peut plus te voir ni t'entendre", "color": Color(0.55, 0.75, 1.0)},
	"endurance": {"name": "Endurance illimitée", "desc": "tu cours sans t'essouffler", "color": Color(0.4, 0.95, 1.0)},
	"velours": {"name": "Pas de velours", "desc": "tu ne fais presque plus de bruit", "color": Color(0.6, 1.0, 0.6)},
	"flair": {"name": "Flair à bière", "desc": "les cachettes à bière brillent autour de toi", "color": Color(1.0, 0.85, 0.3)},
	"ralenti": {"name": "Temps mort", "desc": "les femmes avancent au ralenti", "color": Color(0.85, 0.6, 1.0)},
}

const BABY_ACT := {
	"salle de bain": "bain", "salle de bain de l'étage": "bain",
	"salon": "tele", "home cinéma": "tele",
	"cuisine": "chaise_haute", "salle à manger": "chaise_haute",
	"chambre": "cubes", "chambre du petit": "cubes", "chambre d'amis": "cubes", "chambre de la belle-mère": "cubes",
	"salle de jeux": "ballon", "salle de sport": "ballon",
	"bureau": "livre", "bureau de madame": "livre", "bibliothèque": "livre",
	"garage": "voiture", "atelier": "voiture",
	"salle de musique": "tambour",
	"buanderie": "chaussettes", "lingerie": "chaussettes", "dressing": "chaussettes",
	"salle d'eau": "bain", "salle de bain des invités": "bain",
	"chambre des jumeaux": "cubes", "chambre de bébé": "cubes", "véranda": "cubes", "cellier": "cubes",
	"chambre de l'ado": "livre", "salle de billard": "ballon", "salle de yoga": "ballon",
	"atelier de couture": "chaussettes", "salle de repassage": "chaussettes", "grenier": "voiture",
}

const MAX_ITEMS := 3
const MAX_PERKS := 3

var main: Node
var level
var player
var hud

var round_num := 1
var inventory: Array = []
var perks: Array = []
var active_perk := ""
var perk_t := 0.0
var perk_dur := 0.0
var pickups: Array = []
var thrown: Array = []
var baby: Node3D = null
var obj: Dictionary = {}

var _baby_retry := 0.0
var _flair_radius := 0.0
var _flair_t := 0.0
var _flair_marks: Array = []
var _hidden_t := 0.0
var _snd_pick: AudioStreamPlayer
var _snd_power: AudioStreamPlayer


func setup(m: Node, lv, pl, h) -> void:
	main = m
	level = lv
	player = pl
	hud = h
	_snd_pick = AudioStreamPlayer.new()
	_snd_pick.stream = SFX.pickup()
	add_child(_snd_pick)
	_snd_power = AudioStreamPlayer.new()
	_snd_power.stream = SFX.power()
	_snd_power.volume_db = -4.0
	add_child(_snd_power)


func reset_run() -> void:
	inventory.clear()
	perks.clear()
	obj = {}
	end_round()


# ---------------------------------------------------------------- rounds

## Lignes de l'écran d'intro (choisit aussi l'objectif du round) : [icône, texte(, couleur)].
func intro_lines(r: int) -> Array:
	round_num = r
	obj = _new_objective(r)
	var out: Array = []
	var bonus := "Bonus : %s  →  gagne un atout [%s]" % [_obj_label(), Settings.key_name("use_perk")]
	if r == 1:
		bonus += " (faibles au début, de plus en plus puissants)"
	out.append(["target", bonus])
	if r % 5 == 0:
		out.append(["reveil", "Des objets de diversion traînent dans la maison : [%s] ramasser, [%s] lancer pour l'envoyer ailleurs." % [Settings.key_name("interact"), Settings.key_name("use_item")]])
	if r == 10:
		out.append(["star", "LE BÉBÉ EST LÀ ! Vole-lui sa tutute [%s] : il hurle et sa mère accourt le consoler." % Settings.key_name("interact"), Color(1, 0.8, 0.5)])
	elif r > 10:
		out.append(["star", "Le bébé joue quelque part... sa tutute peut te sauver la mise."])
	return out


## Hôte (ou solo) : décide où apparaissent les objets et le bébé. Le plan est envoyé aux clients.
func plan_round(r: int) -> Dictionary:
	var plan := {"pickups": [], "baby": {}}
	if r % 5 == 0:
		plan["pickups"] = _plan_pickups(1 + int(r / 5.0))
	if r >= 10:
		plan["baby"] = _plan_baby()
	return plan


func start_round(r: int, plan: Dictionary = {}) -> void:
	round_num = r
	_cleanup_world()
	if obj.is_empty():
		obj = _new_objective(r)
	_hidden_t = 0.0
	if plan.is_empty():
		plan = plan_round(r)
	for pk_d in plan.get("pickups", []):
		var pk := Pickup.new()
		pk.kind = str(pk_d[0])
		add_child(pk)
		pk.global_position = pk_d[1]
		level.set_layers(pk, 3)
		pickups.append(pk)
	var bd: Dictionary = plan.get("baby", {})
	if not bd.is_empty():
		baby = Baby.new()
		baby.setup(str(bd["act"]), bd["approach"], str(bd["room"]))
		add_child(baby)
		baby.global_position = bd["pos"]
		baby.rotation.y = float(bd["rot"])
		level.set_layers(baby, 3)
		baby.stolen.connect(_on_baby_stolen)
	if OS.get_cmdline_user_args().has("objets"):
		inventory = ["reveil", "petard", "radio"]
		perks = ["flair", "fantome", "ralenti"]
	_refresh_hud()


func end_round() -> void:
	_cleanup_world()


func _cleanup_world() -> void:
	_stop_perk()
	for p in pickups:
		if is_instance_valid(p):
			p.queue_free()
	pickups.clear()
	for th in thrown:
		if is_instance_valid(th["node"]):
			th["node"].queue_free()
	thrown.clear()
	if baby and is_instance_valid(baby):
		baby.queue_free()
	baby = null


# ---------------------------------------------------------------- boucle

func update(delta: float) -> void:
	if player.enabled:
		if Input.is_action_just_pressed("use_item") and player.hidden_in == null:
			_throw()
		if Input.is_action_just_pressed("use_perk"):
			_activate_perk()
	_update_perk(delta)
	_update_thrown(delta)
	_update_baby(delta)
	if not obj.is_empty() and not obj["done"] and obj["type"] == "cache":
		if player.hidden_in:
			_hidden_t += delta
			obj["progress"] = int(_hidden_t)
			if _hidden_t >= float(obj["target"]):
				_complete_objective()
		else:
			_hidden_t = 0.0
			obj["progress"] = 0
	_refresh_hud()


func _refresh_hud() -> void:
	if obj.is_empty():
		hud.set_objective("", false)
	elif obj["done"]:
		hud.set_objective("Bonus accompli !", true)
	else:
		hud.set_objective("%s  (%d/%d)" % [_obj_label().substr(0, 1).to_upper() + _obj_label().substr(1), obj["progress"], obj["target"]], false)
	var pk: Array = []
	for k in perks:
		pk.append([PERKS[k]["name"], PERKS[k]["color"]])
	hud.set_items(inventory, pk, Settings.key_name("use_item"), Settings.key_name("use_perk"), int(round(perk_duration())))


# ---------------------------------------------------------------- interactions

func on_interact(o: Node) -> void:
	if o == null or not is_instance_valid(o):
		return
	if o.has_method("pet"):
		o.pet()
		return
	if o.has_method("steal"):
		o.steal()
		return
	if "kind" in o and "taken" in o:
		if inventory.size() >= MAX_ITEMS:
			hud.flash_msg("Tes poches sont pleines (%d objets max)." % MAX_ITEMS, Color(0.9, 0.9, 0.9), 1.8)
			return
		o.taken = true
		inventory.append(o.kind)
		var idx := pickups.find(o)
		if idx >= 0:
			pickups[idx] = null
			if Net.is_online():
				main._net_pickup_taken.rpc(idx)
		o.queue_free()
		_snd_pick.play()
		hud.flash_msg("Tu as ramassé : %s  —  [%s] pour le lancer" % [ITEMS[o.kind]["name"], Settings.key_name("use_item")], Color(1, 0.85, 0.3), 2.5)


func _plan_pickups(n: int) -> Array:
	var out: Array = []
	var rooms: Array = []
	for k in level.unlocked.keys():
		if k != "cage d'escalier" and level.rooms.has(k):
			rooms.append(k)
	var kinds := ITEMS.keys()
	for i in n:
		rooms.shuffle()
		for room in rooms:
			var p: Vector3 = level.find_free_point(room, 0.25, 0.0)
			if p == Vector3.INF:
				continue
			out.append([kinds[i % kinds.size()] if i < kinds.size() else kinds.pick_random(), p])
			break
	return out


## Un autre joueur a ramassé l'objet n° idx.
func remove_pickup(idx: int) -> void:
	if idx < 0 or idx >= pickups.size():
		return
	var pk = pickups[idx]
	if pk and is_instance_valid(pk):
		pk.taken = true
		pk.queue_free()
	pickups[idx] = null


# ---------------------------------------------------------------- objets lancés

func _throw() -> void:
	if inventory.is_empty():
		hud.flash_msg("Tu n'as aucun objet à lancer.", Color(0.85, 0.85, 0.85), 1.4)
		return
	var k: String = inventory.pop_front()
	var cam: Camera3D = player.camera
	var fwd := -cam.global_transform.basis.z
	var pos := cam.global_position + fwd * 0.45 - Vector3(0, 0.15, 0)
	var vel := fwd * 7.5 + Vector3(0, 2.0, 0)
	spawn_thrown(k, pos, vel, Net.my_id())
	if Net.is_online():
		main._net_throw.rpc(k, pos, vel)
	hud.flash_msg("%s lancé !" % ITEMS[k]["name"], Color(1, 0.85, 0.3), 1.2)


func spawn_thrown(k: String, pos: Vector3, vel: Vector3, owner_id: int) -> void:
	var node := Node3D.new()
	add_child(node)
	Pickup.build_model(node, k)
	level.set_layers(node, 3)
	node.global_position = pos
	var th := {"node": node, "kind": k, "vel": vel, "landed": false, "t": 0.0, "phase": "fly", "pt": 0.0, "snd": null, "owner": owner_id}
	thrown.append(th)


func _update_thrown(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for th in thrown.duplicate():
		var n: Node3D = th["node"]
		if not is_instance_valid(n):
			thrown.erase(th)
			continue
		th["t"] += delta
		if th["phase"] == "fly":
			var v: Vector3 = th["vel"]
			v.y -= 15.0 * delta
			var from := n.global_position
			var to := from + v * delta
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var nrm: Vector3 = hit["normal"]
				n.global_position = hit["position"] + nrm * 0.03
				if nrm.y > 0.6 or th["t"] > 3.0:
					n.rotation = Vector3(0, randf() * TAU, 0)
					th["phase"] = "fuse"
					th["pt"] = 0.0
					_on_land(th)
				else:
					v = v.bounce(nrm) * 0.35
			else:
				n.global_position = to
				n.rotation.x += delta * 9.0
			th["vel"] = v
			continue
		th["pt"] += delta
		var d: Dictionary = ITEMS[th["kind"]]
		match th["phase"]:
			"fuse":
				if th["pt"] >= float(d["fuse"]):
					th["phase"] = "ring"
					th["pt"] = 0.0
					_trigger(th)
			"ring":
				n.rotation.z = sin(th["pt"] * 60.0) * 0.12
				if th["pt"] >= float(d["ring"]):
					_silence(th)
			"silent":
				if th["pt"] >= float(d["stay"]) + 4.0:
					n.queue_free()
					thrown.erase(th)


func _on_land(th: Dictionary) -> void:
	var snd := AudioStreamPlayer3D.new()
	snd.unit_size = 5.0
	snd.max_distance = 40.0
	th["node"].add_child(snd)
	th["snd"] = snd
	if th["kind"] == "petard":
		snd.stream = SFX.fuse()
		snd.play()


func _trigger(th: Dictionary) -> void:
	var k: String = th["kind"]
	var d: Dictionary = ITEMS[k]
	var n: Node3D = th["node"]
	var snd: AudioStreamPlayer3D = th["snd"]
	match k:
		"reveil":
			snd.stream = SFX.alarm()
			snd.play()
		"radio":
			snd.stream = SFX.radio()
			snd.play()
		"petard":
			snd.stream = SFX.bang()
			snd.unit_size = 10.0
			snd.play()
			for c in n.get_children():
				if c is MeshInstance3D:
					c.visible = false
			var fl := OmniLight3D.new()
			fl.light_color = Color(1.0, 0.7, 0.3)
			fl.light_energy = 6.0
			fl.omni_range = 5.0
			fl.position.y = 0.3
			n.add_child(fl)
			var tw := create_tween()
			tw.tween_property(fl, "light_energy", 0.0, 0.5)
	var stay: float = float(d["stay"]) * (1.0 + 0.04 * maxf(0.0, round_num - 5.0))
	if Net.is_host():
		_alert_wives(n.global_position, float(d["radius"]), stay, k == "petard", int(th.get("owner", 1)))
	if float(d["ring"]) <= 0.0:
		th["phase"] = "silent"
		th["pt"] = 0.0


func _silence(th: Dictionary) -> void:
	var snd: AudioStreamPlayer3D = th["snd"]
	if snd and th["kind"] != "petard":
		snd.stop()
	th["node"].rotation.z = 0.0
	th["phase"] = "silent"
	th["pt"] = 0.0


func _alert_wives(pos: Vector3, radius: float, stay: float, all: bool, owner_id: int = 1) -> void:
	var cand: Array = []
	for w in main.wives:
		if not w.active or w.state == Wife.S.CHASE:
			continue
		var dist: float = w._flat_dist(pos)
		if dist <= radius * maxf(w.hear_mult, 0.8):
			cand.append([dist, w])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var any := false
	for i in cand.size():
		var w: Wife = cand[i][1]
		if w.distract(pos, pos, stay, "item"):
			any = true
			if not all:
				break
	if owner_id != Net.my_id():
		if any:
			main._net_item_worked.rpc_id(owner_id)
		return
	item_result(any)


## Résultat d'un objet lancé par ce joueur.
func item_result(any: bool) -> void:
	if any:
		hud.flash_msg("Ça marche : elle va voir ce qui se passe...", Color(0.5, 1.0, 0.6), 2.2)
		_obj_event("objet")
	else:
		hud.flash_msg("Personne ne l'a entendu...", Color(0.8, 0.8, 0.8), 1.8)


func on_distract_arrived(w) -> void:
	if w.distract_kind != "item":
		return
	# elle coupe le réveil / la radio
	for th in thrown:
		if th["phase"] == "ring" and is_instance_valid(th["node"]) and th["node"].global_position.distance_to(w.global_position) < 2.8:
			_silence(th)


func on_distract_done(_w, kind: String) -> void:
	if kind == "baby" and baby and is_instance_valid(baby):
		baby.calm()
		if Net.is_online():
			main._net_baby_calm.rpc()


# ---------------------------------------------------------------- bébé

func _plan_baby() -> Dictionary:
	var rooms: Array = []
	for k in BABY_ACT.keys():
		if level.is_unlocked(k):
			rooms.append(k)
	rooms.shuffle()
	for room in rooms:
		var act: String = BABY_ACT[room]
		var pos := Vector3.INF
		var center: Vector3 = level.room_center(room)
		if act == "bain":
			var tub: HidingSpot = level.spot_in_room(room, "baignoire")
			if tub == null:
				continue
			pos = tub.global_position + Vector3(0, 0.08, 0)
		else:
			pos = level.find_free_point(room, 0.42, 1.0)
		if pos == Vector3.INF:
			continue
		var to_c := Vector3(center.x - pos.x, 0, center.z - pos.z)
		if to_c.length() < 0.05:
			to_c = Vector3(0, 0, 1)
		to_c = to_c.normalized()
		var face := to_c
		if act == "tele":
			face = Vector3(0, 0, -1)
		var approach := pos + to_c * (1.25 if act == "bain" else 0.95)
		approach.y = center.y
		return {"act": act, "room": room, "pos": pos, "rot": atan2(-face.x, -face.z), "approach": approach}
	return {}


func _on_baby_stolen(_b) -> void:
	Progress.add_stat("tututes")
	hud.flash_msg("Le bébé hurle ! Sa mère va rappliquer... file !", Color(1.0, 0.6, 0.3), 2.8)
	_obj_event("tutute")
	if Net.is_online():
		main._net_baby_steal.rpc()
	if Net.is_host():
		main.score += 50
		_send_wife_to_baby()
		_baby_retry = 1.0


## Un autre joueur a volé la tutute.
func remote_steal() -> void:
	if baby == null or not is_instance_valid(baby):
		return
	baby.steal(false)
	if Net.is_host():
		main.score += 50
		_send_wife_to_baby()
		_baby_retry = 1.0


func remote_calm() -> void:
	if baby and is_instance_valid(baby):
		baby.calm()


func _send_wife_to_baby() -> bool:
	if baby == null or not is_instance_valid(baby):
		return false
	var best: Wife = null
	var bd := INF
	for w in main.wives:
		if not w.active or w.state == Wife.S.CHASE or w.state == Wife.S.CHECK or w.state == Wife.S.CHECK_OPEN:
			continue
		var d: float = w.global_position.distance_to(baby.global_position)
		if not w.is_mother_in_law:
			d *= 0.6
		if d < bd:
			bd = d
			best = w
	if best == null:
		return false
	var comfort := 8.0 + 0.8 * maxf(0.0, round_num - 10.0)
	return best.distract(baby.approach_pos, baby.focus_point(), comfort, "baby")


func _update_baby(delta: float) -> void:
	if not Net.is_host():
		return
	if baby == null or not is_instance_valid(baby) or not baby.crying:
		return
	for w in main.wives:
		if w.is_distracted_by("baby"):
			return
	_baby_retry -= delta
	if _baby_retry <= 0.0:
		_baby_retry = 1.0
		_send_wife_to_baby()


# ---------------------------------------------------------------- atouts

## 0 au round 1, 1 au round 15 et après.
func _power() -> float:
	return clampf((round_num - 1) / 14.0, 0.0, 1.0)


func perk_duration() -> float:
	return lerpf(1.5, 25.0, _power())


func _activate_perk() -> void:
	if active_perk != "":
		hud.flash_msg("Un atout est déjà actif.", Color(0.85, 0.85, 0.85), 1.2)
		return
	if perks.is_empty():
		hud.flash_msg("Aucun atout : remplis l'objectif bonus du round pour en gagner un.", Color(0.85, 0.85, 0.85), 2.0)
		return
	active_perk = perks.pop_front()
	perk_dur = perk_duration()
	perk_t = perk_dur
	var p := _power()
	match active_perk:
		"fantome":
			player.ghost = true
		"endurance":
			player.inf_stamina = true
			player.stamina = 1.0
			player.exhausted = false
		"velours":
			player.noise_mult = lerpf(0.75, 0.05, p)
		"ralenti":
			main.apply_slow(lerpf(0.9, 0.3, p), perk_dur)
		"flair":
			_flair_radius = lerpf(1.5, 14.0, p)
			_flair_t = 0.0
	_snd_power.play()
	var info: Dictionary = PERKS[active_perk]
	hud.flash_msg("%s : %s  (%d s)" % [info["name"], info["desc"], int(round(perk_dur))], info["color"], 2.5)


func _update_perk(delta: float) -> void:
	if active_perk == "":
		return
	perk_t -= delta
	var info: Dictionary = PERKS[active_perk]
	hud.set_perk("%s  %.1f s" % [info["name"], maxf(perk_t, 0.0)], perk_t / maxf(perk_dur, 0.01), info["color"])
	if active_perk == "endurance":
		player.stamina = 1.0
	if active_perk == "flair":
		_flair_t -= delta
		if _flair_t <= 0.0:
			_flair_t = 0.4
			_refresh_flair()
		for mk in _flair_marks:
			if is_instance_valid(mk):
				mk.position.y += sin(Time.get_ticks_msec() * 0.006) * 0.002
	if perk_t <= 0.0:
		_stop_perk()


func _stop_perk() -> void:
	if player:
		player.ghost = false
		player.inf_stamina = false
		player.noise_mult = 1.0
	_clear_flair()
	active_perk = ""
	if hud:
		hud.set_perk("", 0.0, Color.WHITE)


func _refresh_flair() -> void:
	_clear_flair()
	var pp: Vector3 = player.global_position
	for sp in level.spots:
		if sp.has_beer and not sp.searched and sp.global_position.distance_to(pp) < _flair_radius:
			var mk := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.11
			sm.height = 0.22
			mk.mesh = sm
			mk.material_override = MU.mat(Color(1.0, 0.8, 0.2), 0.3, 4.0)
			add_child(mk)
			mk.global_position = sp.global_position + Vector3(0, sp.size.y + 0.35, 0)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.8, 0.3)
			l.light_energy = 1.2
			l.omni_range = 1.6
			mk.add_child(l)
			level.set_layers(mk, 3)
			_flair_marks.append(mk)


func _clear_flair() -> void:
	for mk in _flair_marks:
		if is_instance_valid(mk):
			mk.queue_free()
	_flair_marks.clear()


# ---------------------------------------------------------------- objectifs

func _new_objective(r: int) -> Dictionary:
	var pool: Array = ["fouille", "piece", "cache", "discret", "accroupi"]
	if r >= 2:
		pool.append("semer")
	if r >= 10:
		pool.append("tutute")
		pool.append("tutute")
	if r % 5 == 0 or not inventory.is_empty():
		pool.append("objet")
	if load("res://scripts/director.gd").round_type_for(r) == "or":
		# une seule bière ce round : pas d'objectif « X bières »
		pool.erase("discret")
		pool.erase("accroupi")
	var o := {"type": str(pool.pick_random()), "progress": 0, "target": 1, "done": false, "room": ""}
	match o["type"]:
		"fouille":
			o["target"] = mini(3 + int(r / 2.0), 9)
		"piece":
			var cands: Array = []
			for k in level.unlocked.keys():
				if k == "couloir" or k == "palier" or k == "cage d'escalier":
					continue
				var n := 0
				for sp in level.spots:
					if sp.room == k:
						n += 1
				if n >= 3:
					cands.append(k)
			if cands.is_empty():
				o["type"] = "fouille"
				o["target"] = 3
			else:
				o["room"] = cands.pick_random()
				o["target"] = 2
		"cache":
			o["target"] = 6 + mini(r, 10)
		"discret":
			o["target"] = mini(2 + int(r / 4.0), 4)
		"accroupi":
			o["target"] = 2 if r >= 4 else 1
	return o


func _obj_label() -> String:
	if obj.is_empty():
		return ""
	match obj["type"]:
		"fouille":
			return "fouille %d meubles" % obj["target"]
		"piece":
			return "fouille %d meubles dans la pièce « %s »" % [obj["target"], obj["room"]]
		"cache":
			return "reste caché %d s d'affilée" % obj["target"]
		"discret":
			return "trouve %d bières sans te faire repérer" % obj["target"]
		"accroupi":
			return "trouve %d bière%s en étant accroupi" % [obj["target"], "s" if int(obj["target"]) > 1 else ""]
		"semer":
			return "sème ta femme pendant une poursuite"
		"tutute":
			return "vole la tutute du bébé"
		"objet":
			return "distrais ta femme avec un objet lancé"
	return ""


func _obj_event(type: String, amount: int = 1) -> void:
	if obj.is_empty() or obj["done"] or obj["type"] != type:
		return
	obj["progress"] = int(obj["progress"]) + amount
	if int(obj["progress"]) >= int(obj["target"]):
		_complete_objective()


func _complete_objective() -> void:
	obj["done"] = true
	obj["progress"] = obj["target"]
	main.add_score(100)
	_snd_power.play()
	var k: String = PERKS.keys().pick_random()
	if perks.size() < MAX_PERKS:
		perks.append(k)
		hud.flash_msg("Objectif accompli ! Atout gagné : %s  —  [%s] pour l'activer" % [PERKS[k]["name"], Settings.key_name("use_perk")], Color(0.6, 1.0, 0.7), 3.5)
	else:
		hud.flash_msg("Objectif accompli ! (+100 points, atouts déjà pleins)", Color(0.6, 1.0, 0.7), 3.0)


func on_searched(spot: HidingSpot, found: bool) -> void:
	_obj_event("fouille")
	if not obj.is_empty() and obj["type"] == "piece" and spot.room == obj["room"]:
		_obj_event("piece")
	if found:
		_obj_event("discret")
		if player.crouching:
			_obj_event("accroupi")


func on_chase_started() -> void:
	if not obj.is_empty() and not obj["done"] and obj["type"] == "discret" and int(obj["progress"]) > 0:
		obj["progress"] = 0
		hud.flash_msg("Repéré ! L'objectif « sans te faire repérer » repart de zéro.", Color(1, 0.6, 0.4), 2.2)


func on_lost_player() -> void:
	Progress.add_stat("evasions")
	_obj_event("semer")
