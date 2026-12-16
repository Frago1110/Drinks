extends Node
## Progression entre les parties (autoload "Progress") : capsules (monnaie), boutique,
## tenue équipée, succès et compteurs. Sauvegardé dans user://progression.cfg.
## Si le module GodotSteam est présent, les succès sont aussi envoyés à Steam.

signal achievement_unlocked(id: String, title: String, reward: int)
signal capsules_changed(total: int)
signal outfit_changed

const PATH := "user://progression.cfg"

## Boutique : catégorie, nom, prix, valeur (couleur / style / atout)
const SHOP := {
	# maillots
	"maillot_bleu": {"cat": "maillot", "name": "Maillot bleu", "price": 0, "color": Color(0.3, 0.6, 0.85)},
	"maillot_rouge": {"cat": "maillot", "name": "Maillot rouge", "price": 120, "color": Color(0.85, 0.2, 0.22)},
	"maillot_vert": {"cat": "maillot", "name": "Maillot vert", "price": 120, "color": Color(0.2, 0.62, 0.32)},
	"maillot_blanc": {"cat": "maillot", "name": "Maillot blanc", "price": 180, "color": Color(0.94, 0.94, 0.92)},
	"maillot_noir": {"cat": "maillot", "name": "Maillot noir", "price": 250, "color": Color(0.12, 0.12, 0.14)},
	"maillot_ciel": {"cat": "maillot", "name": "Maillot ciel et blanc", "price": 300, "color": Color(0.45, 0.75, 0.95)},
	"maillot_or": {"cat": "maillot", "name": "Maillot doré de légende", "price": 1500, "color": Color(0.95, 0.75, 0.2)},
	# moustaches
	"moustache_classique": {"cat": "moustache", "name": "Moustache classique", "price": 0, "style": 0},
	"moustache_guidon": {"cat": "moustache", "name": "Moustache en guidon", "price": 150, "style": 1},
	"moustache_fer": {"cat": "moustache", "name": "Fer à cheval", "price": 200, "style": 2},
	"moustache_barbe": {"cat": "moustache", "name": "Barbe de supporter", "price": 300, "style": 3},
	"moustache_rase": {"cat": "moustache", "name": "Rasé de près", "price": 80, "style": 4},
	# pantoufles
	"pantoufles_claquettes": {"cat": "pantoufles", "name": "Claquettes-chaussettes", "price": 0, "color": Color(0.28, 0.2, 0.16)},
	"pantoufles_charentaises": {"cat": "pantoufles", "name": "Charentaises à carreaux", "price": 100, "color": Color(0.55, 0.2, 0.2)},
	"pantoufles_lapin": {"cat": "pantoufles", "name": "Pantoufles lapin", "price": 220, "color": Color(0.98, 0.75, 0.85)},
	"pantoufles_or": {"cat": "pantoufles", "name": "Pantoufles en or", "price": 900, "color": Color(1.0, 0.8, 0.25)},
	# atouts de départ (un seul équipé : tu commences chaque partie avec)
	"atout_aucun": {"cat": "atout", "name": "Aucun atout de départ", "price": 0, "perk": ""},
	"atout_velours": {"cat": "atout", "name": "Départ : Pas de velours", "price": 400, "perk": "velours"},
	"atout_endurance": {"cat": "atout", "name": "Départ : Endurance illimitée", "price": 400, "perk": "endurance"},
	"atout_flair": {"cat": "atout", "name": "Départ : Flair à bière", "price": 550, "perk": "flair"},
	"atout_fantome": {"cat": "atout", "name": "Départ : Mode fantôme", "price": 800, "perk": "fantome"},
	# cartes
	"carte_maison": {"cat": "carte", "name": "La maison", "price": 0, "map": "normale"},
	"carte_grande": {"cat": "carte", "name": "La grande maison (en solo)", "price": 1000, "map": "grande"},
}
const CATEGORIES := [["maillot", "Maillots"], ["moustache", "Moustaches"], ["pantoufles", "Pantoufles"], ["atout", "Atouts de départ"], ["carte", "Cartes"]]
const DEFAULT_EQUIP := {"maillot": "maillot_bleu", "moustache": "moustache_classique", "pantoufles": "pantoufles_claquettes", "atout": "atout_aucun", "carte": "carte_maison"}

## Succès : titre, description, récompense en capsules
const ACHIEVEMENTS := {
	"premier_round": ["Première mi-temps", "Finir ton premier round", 50],
	"sans_courir": ["Pépère", "Finir un round sans jamais courir", 100],
	"invisible": ["Ni vu ni connu", "Finir un round sans te faire repérer une seule fois", 150],
	"tututes_10": ["Voleur de tututes", "Voler 10 tututes au bébé", 150],
	"round_10": ["Supporter fidèle", "Atteindre le round 10", 150],
	"round_20": ["Abonné au stade", "Atteindre le round 20", 300],
	"biere_or": ["La bière en or", "Trouver la bière en or", 200],
	"glacee": ["Bien fraîche", "Trouver une bière cachée dans le frigo ou le congélateur", 60],
	"chasse_eau": ["Chasse au trésor", "Trouver une bière dans la chasse d'eau", 60],
	"evasion_10": ["Insaisissable", "Semer ta femme 10 fois", 150],
	"bieres_100": ["Cave personnelle", "Trouver 100 bières au total", 250],
	"coupure": ["Panne de courant", "Finir un round pendant une coupure de courant", 120],
	"prolongations": ["But en or", "Gagner un round pendant les prolongations", 120],
	"multi": ["Entre darons", "Gagner un round en multijoueur", 100],
	"riche": ["Bas de laine", "Posséder 1000 capsules", 100],
	"collection": ["Fashion daron", "Acheter 5 articles dans la boutique", 150],
}

var capsules := 0
var owned: Dictionary = {}
var equipped: Dictionary = DEFAULT_EQUIP.duplicate()
var unlocked: Dictionary = {}
var stats := {"tututes": 0, "evasions": 0, "bieres": 0, "parties": 0, "achats": 0}
var daily_best: Dictionary = {}

var _steam = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_progress()
	if Engine.has_singleton("Steam"):
		_steam = Engine.get_singleton("Steam")


func load_progress() -> void:
	for k in SHOP:
		if int(SHOP[k]["price"]) == 0:
			owned[k] = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	capsules = int(cf.get_value("p", "capsules", 0))
	for k in cf.get_value("p", "owned", []):
		owned[str(k)] = true
	var eq: Dictionary = cf.get_value("p", "equipped", {})
	for c in eq:
		if SHOP.has(eq[c]) and owned.has(eq[c]):
			equipped[c] = eq[c]
	for k in cf.get_value("p", "achievements", []):
		unlocked[str(k)] = true
	var st: Dictionary = cf.get_value("p", "stats", {})
	for k in st:
		stats[k] = st[k]
	daily_best = cf.get_value("p", "daily", {})


func save_progress() -> void:
	var cf := ConfigFile.new()
	cf.set_value("p", "capsules", capsules)
	cf.set_value("p", "owned", owned.keys())
	cf.set_value("p", "equipped", equipped)
	cf.set_value("p", "achievements", unlocked.keys())
	cf.set_value("p", "stats", stats)
	cf.set_value("p", "daily", daily_best)
	cf.save(PATH)


# ---------------------------------------------------------------- capsules et boutique

func add_capsules(n: int) -> void:
	if n <= 0:
		return
	capsules += n
	save_progress()
	capsules_changed.emit(capsules)
	if capsules >= 1000:
		unlock("riche")


func buy(id: String) -> bool:
	if not SHOP.has(id) or owned.has(id):
		return false
	var price := int(SHOP[id]["price"])
	if capsules < price:
		return false
	capsules -= price
	owned[id] = true
	stats["achats"] = int(stats["achats"]) + 1
	equip(id)
	save_progress()
	capsules_changed.emit(capsules)
	if int(stats["achats"]) >= 5:
		unlock("collection")
	return true


func equip(id: String) -> void:
	if not owned.has(id):
		return
	equipped[SHOP[id]["cat"]] = id
	save_progress()
	outfit_changed.emit()


## Tenue actuelle, envoyée aussi aux autres joueurs en ligne.
func outfit() -> Dictionary:
	return {
		"shirt": SHOP[equipped["maillot"]]["color"],
		"mustache": int(SHOP[equipped["moustache"]]["style"]),
		"slippers": SHOP[equipped["pantoufles"]]["color"],
		"bunny": equipped["pantoufles"] == "pantoufles_lapin",
	}


func start_perk() -> String:
	return str(SHOP[equipped["atout"]].get("perk", ""))


func big_map_unlocked() -> bool:
	return owned.has("carte_grande")


func solo_big_map() -> bool:
	return equipped.get("carte", "carte_maison") == "carte_grande"


## Capsules gagnées à la fin d'une partie.
func capsules_for_run(rounds_won: int, beers: int, bonus_objs: int) -> int:
	return rounds_won * 15 + beers * 4 + bonus_objs * 10


# ---------------------------------------------------------------- succès

func unlock(id: String) -> void:
	if unlocked.has(id) or not ACHIEVEMENTS.has(id):
		return
	unlocked[id] = true
	var a: Array = ACHIEVEMENTS[id]
	capsules += int(a[2])
	save_progress()
	capsules_changed.emit(capsules)
	achievement_unlocked.emit(id, str(a[0]), int(a[2]))
	if _steam:
		_steam.setAchievement(id.to_upper())
		_steam.storeStats()
	if capsules >= 1000 and id != "riche":
		unlock("riche")


func add_stat(key: String, n: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + n
	save_progress()
	match key:
		"tututes":
			if int(stats[key]) >= 10:
				unlock("tututes_10")
		"evasions":
			if int(stats[key]) >= 10:
				unlock("evasion_10")
		"bieres":
			if int(stats[key]) >= 100:
				unlock("bieres_100")


# ---------------------------------------------------------------- défi du jour

## Graine du jour (même maison et mêmes cachettes pour tout le monde ce jour-là).
func daily_seed() -> int:
	var d := Time.get_date_dict_from_system()
	return int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])


func daily_key() -> String:
	return str(daily_seed())


func submit_daily(score: int) -> bool:
	var k := daily_key()
	if score > int(daily_best.get(k, 0)):
		daily_best[k] = score
		save_progress()
		return true
	return false
