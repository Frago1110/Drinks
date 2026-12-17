extends Node
## Traduction (autoload "Lang"). Le jeu est écrit en français ; les textes affichés passent
## par t() qui traduit les phrases exactes et les phrases à trous (« Trouve les %d bières ! »).
## Les boutons et libellés fixes sont traduits automatiquement par Godot.

signal changed

const LANGS := [["fr", "Français"], ["en", "English"]]

var lang := "fr"
var _map: Dictionary = {}
var _templates: Array = []   # [RegEx, traduction, [types]]
var _tr: Translation


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_en()
	var want: String = Settings.language
	if want == "":
		want = "fr"
	set_lang(want, false)
	if OS.get_cmdline_user_args().has("langtest"):
		lang = "en"
		print("LANGTEST templates=%d map=%d" % [_templates.size(), _map.size()])
		print("LANGTEST1 ", t("Capsules : 0   ·   Succès : 0 / 16"))
		print("LANGTEST2 ", t("Trouve les 3 bières !"))
		print("LANGTEST3 ", t("Une bière dans la commode !  (1/3)"))


func set_lang(l: String, save := true) -> void:
	lang = l
	# La traduction anglaise n'est enregistrée qu'en anglais : sinon Godot s'en sert
	# comme langue de secours et tout reste en anglais même en français.
	if _tr:
		TranslationServer.remove_translation(_tr)
		if l == "en":
			TranslationServer.add_translation(_tr)
	TranslationServer.set_locale(l)
	if save:
		Settings.language = l
		Settings.save_settings()
	changed.emit()


func lang_name() -> String:
	for p in LANGS:
		if p[0] == lang:
			return p[1]
	return lang


func next_lang() -> void:
	var i := 0
	for k in LANGS.size():
		if LANGS[k][0] == lang:
			i = k
	set_lang(LANGS[(i + 1) % LANGS.size()][0])


func _load_en() -> void:
	_tr = Translation.new()
	_tr.locale = "en"
	var ph := RegEx.new()
	ph.compile("%[-0-9.]*[dsf]")
	for line in DATA.split("\n"):
		var parts := line.split("\t")
		if parts.size() != 2:
			continue
		var src := parts[0].c_unescape()
		var dst := parts[1].c_unescape()
		_map[src] = dst
		if ph.search(src) == null:
			_tr.add_message(src, dst)
		else:
			# phrase à trous -> expression régulière
			var pat := ""
			var last := 0
			for m in ph.search_all(src):
				pat += _esc(src.substr(last, m.get_start() - last))
				var spec := m.get_string()
				if spec.ends_with("d"):
					pat += "(-?\\d+)"
				elif spec.ends_with("f"):
					pat += "(-?[0-9.]+)"
				else:
					pat += "(.+?)"
				last = m.get_end()
			pat += _esc(src.substr(last))
			var re := RegEx.new()
			if re.compile("^" + pat + "$") == OK:
				_templates.append([re, dst])


func _esc(s: String) -> String:
	var out := ""
	for c in s:
		if "\\^$.|?*+()[]{}".contains(c):
			out += "\\" + c
		else:
			out += c
	return out


## Traduit un texte affiché (renvoie le texte tel quel en français).
func t(text: String) -> String:
	if lang == "fr" or text == "":
		return text
	if _map.has(text):
		return _map[text]
	for tp in _templates:
		var m: RegExMatch = tp[0].search(text)
		if m:
			var res: String = tp[1]
			var vals: Array = []
			for i in range(1, m.get_group_count() + 1):
				vals.append(t(m.get_string(i)))
			# on remplace les trous de la traduction dans l'ordre
			var out := ""
			var k := 0
			var i2 := 0
			while i2 < res.length():
				if res[i2] == "%" and i2 + 1 < res.length() and res[i2 + 1] == "%":
					out += "%"
					i2 += 2
					continue
				if res[i2] == "%":
					var j := i2 + 1
					while j < res.length() and "-0123456789.".contains(res[j]):
						j += 1
					if j < res.length() and "dsf".contains(res[j]) and k < vals.size():
						out += str(vals[k])
						k += 1
						i2 = j + 1
						continue
				out += res[i2]
				i2 += 1
			return out
	# phrases sur plusieurs lignes : on traduit chaque ligne
	if text.contains("\n"):
		var parts := text.split("\n")
		for i in parts.size():
			parts[i] = t(parts[i])
		return "\n".join(parts)
	return text


const DATA := """Photo enregistrée : %s	Photo saved: %s
LE DARON	THE DAD
À LA MI-TEMPS	AT HALF-TIME
Trouve les bières. Évite ta femme. Retourne au canapé.	Find the beers. Avoid your wife. Get back to the couch.
JOUER (SOLO)	PLAY (SOLO)
MULTIJOUEUR	MULTIPLAYER
BOUTIQUE	SHOP
SUCCÈS	ACHIEVEMENTS
OPTIONS	OPTIONS
QUITTER	QUIT
QUITTER LE JEU	QUIT GAME
PAUSE	PAUSE
Ta femme t'attend. Le match aussi.	Your wife is waiting. So is the match.
REPRENDRE	RESUME
MENU PRINCIPAL	MAIN MENU
SIGNALER UN BUG	REPORT A BUG
MENU	MENU
REJOUER	PLAY AGAIN
REVOIR	REPLAY
RETOUR	BACK
Capsules : %d	Caps: %d
   ·   Succès : %d / %d	   ·   Achievements: %d / %d
Capsules : %d   ·   Succès : %d / %d	Caps: %d   ·   Achievements: %d / %d
%d / %d débloqués	%d / %d unlocked
Maillots	Jerseys
Moustaches	Moustaches
Pantoufles	Slippers
Atouts de départ	Starting perks
Cartes	Maps
Acheter  %d	Buy  %d
Équiper	Equip
Équipé	Equipped
L'atout de départ est disponible dès le round 1 de chaque partie solo.	Your starting perk is available from round 1 of every solo game.
La carte choisie sert pour les parties solo (la grande maison est faite pour le multijoueur).	The chosen map is used for solo games (the big house is made for multiplayer).
Ta tenue est visible quand tu regardes vers le bas, et par les autres joueurs en ligne.	Your outfit shows when you look down, and to other players online.
Gagne des capsules en finissant des rounds (+ bières trouvées, bonus, succès).	Earn caps by finishing rounds (+ beers found, bonuses, achievements).
+%d capsules	+%d caps
✔  +%d	✔  +%d
Succès débloqué : 	Achievement unlocked: 
Succès débloqué : %s	Achievement unlocked: %s
Maillot bleu	Blue jersey
Maillot rouge	Red jersey
Maillot vert	Green jersey
Maillot blanc	White jersey
Maillot noir	Black jersey
Maillot ciel et blanc	Sky blue & white jersey
Maillot doré de légende	Legendary golden jersey
Moustache classique	Classic moustache
Moustache en guidon	Handlebar moustache
Fer à cheval	Horseshoe
Barbe de supporter	Fan beard
Rasé de près	Clean shaven
Claquettes-chaussettes	Socks & sliders
Charentaises à carreaux	Checked slippers
Pantoufles lapin	Bunny slippers
Pantoufles en or	Golden slippers
Aucun atout de départ	No starting perk
Départ : Pas de velours	Start: Silent steps
Départ : Endurance illimitée	Start: Unlimited stamina
Départ : Flair à bière	Start: Beer sense
Départ : Mode fantôme	Start: Ghost mode
La maison	The house
La grande maison (en solo)	The big house (solo)
Première mi-temps	First half
Finir ton premier round	Finish your first round
Pépère	Easy does it
Finir un round sans jamais courir	Finish a round without ever running
Ni vu ni connu	Never seen
Finir un round sans te faire repérer une seule fois	Finish a round without being spotted once
Voleur de tututes	Pacifier thief
Voler 10 tututes au bébé	Steal the baby's pacifier 10 times
Supporter fidèle	Loyal fan
Atteindre le round 10	Reach round 10
Abonné au stade	Season ticket
Atteindre le round 20	Reach round 20
La bière en or	The golden beer
Trouver la bière en or	Find the golden beer
Bien fraîche	Ice cold
Trouver une bière cachée dans le frigo ou le congélateur	Find a beer hidden in the fridge or the freezer
Chasse au trésor	Flush of luck
Trouver une bière dans la chasse d'eau	Find a beer in the toilet tank
Insaisissable	Slippery
Semer ta femme 10 fois	Lose your wife 10 times
Cave personnelle	Private cellar
Trouver 100 bières au total	Find 100 beers in total
Panne de courant	Blackout
Finir un round pendant une coupure de courant	Finish a round during a power cut
But en or	Golden goal
Gagner un round pendant les prolongations	Win a round in extra time
Entre darons	Dad squad
Gagner un round en multijoueur	Win a round in multiplayer
Bas de laine	Nest egg
Posséder 1000 capsules	Own 1000 caps
Fashion daron	Fashion dad
Acheter 5 articles dans la boutique	Buy 5 items in the shop
Contrôles	Controls
Sensibilité souris	Mouse sensitivity
Caméra au clavier (flèches)	Keyboard camera (arrows)
Pavé tactile (2 doigts)	Touchpad (2 fingers)
Inverser l'axe vertical de la souris	Invert mouse Y axis
Affichage et son	Display and sound
Champ de vision	Field of view
Volume	Volume
Effets sonores	Sound effects
Ambiance (match à la télé)	Ambience (match on TV)
Chat vocal (en ligne)	Voice chat (online)
Volume des voix	Voice volume
Appuyer pour parler	Push to talk
Micro ouvert	Open mic
Désactivé	Off
Meubles placés au hasard à chaque partie	Randomise furniture every game
Images par seconde	Frames per second
Synchro écran	V-Sync
Illimité	Unlimited
Qualité graphique	Graphics quality
Haute	High
Moyenne	Medium
Performance	Performance
Afficher le compteur d'images/s	Show FPS counter
Accessibilité	Accessibility
Désactiver les jumpscares (pas de cri ni de visage en gros plan)	Disable jumpscares (no scream, no close-up face)
Mode daltonien (couleurs d'alerte bleu / orange / violet)	Colour-blind mode (blue / orange / purple alerts)
Sous-titres des répliques	Dialogue subtitles
Taille des textes (bulles, sous-titres)	Text size (bubbles, subtitles)
Langue	Language
Manette : stick gauche pour bouger, stick droit pour regarder, A fouiller, X se cacher, B s'accroupir, gâchette gauche courir, gâchette droite lancer, Y atout, croix haut lampe, croix bas photo, Start pause.	Gamepad: left stick move, right stick look, A search, X hide, B crouch, left trigger run, right trigger throw, Y perk, D-pad up flashlight, D-pad down photo, Start pause.
Touches  (clique puis appuie sur une touche)	Keys  (click then press a key)
Réinitialiser les touches	Reset keys
... appuie	... press
Avancer	Move forward
Reculer	Move back
Aller à gauche	Move left
Aller à droite	Move right
Tourner la caméra à gauche	Turn camera left
Tourner la caméra à droite	Turn camera right
Regarder en haut	Look up
Regarder en bas	Look down
Courir	Run
S'accroupir	Crouch
Fouiller	Search
Se cacher / sortir	Hide / exit
Lancer un objet	Throw an item
Activer un atout	Use a perk
Lampe torche	Flashlight
Mode photo	Photo mode
Parler (chat vocal)	Talk (voice chat)
Pause	Pause
Jusqu'à 4 darons en ligne. Celui qui crée la partie l'héberge sur son PC, ses amis le rejoignent avec son code.	Up to 4 dads online. Whoever creates the game hosts it on their PC; friends join with their code.
CRÉER UNE PARTIE	HOST A GAME
CRÉER LA PARTIE	HOST GAME
REJOINDRE UN AMI	JOIN A FRIEND
REJOINDRE	JOIN
Tu héberges la partie sur ton PC, gratuitement.	You host the game on your PC, for free.
Colle le code d'invitation que ton ami t'a envoyé.	Paste the invite code your friend sent you.
COLLER	PASTE
Ton pseudo	Your name
DANS LE SALON	IN THE LOBBY
CODE D'INVITATION	INVITE CODE
COPIER LE CODE	COPY CODE
Ton IP publique	Your public IP
VALIDER	OK
LANCER LA PARTIE	START GAME
QUITTER LE SALON	LEAVE LOBBY
FERMER LA PARTIE	CLOSE GAME
En attente que l'hôte lance la partie...	Waiting for the host to start...
Qui joue la femme ?	Who plays the wife?
L'ordinateur	The computer
 (contre les darons)	 (vs the dads)
%s (contre les darons)	%s (vs the dads)
hôte	host
(toi)	(you)
— place libre —	— free slot —
Code copié ! Envoie-le à tes amis (Discord, SMS...).	Code copied! Send it to your friends (Discord, text...).
Code d'invitation invalide.	Invalid invite code.
Code mis à jour avec ton IP publique.	Code updated with your public IP.
Connecté ! Tu es dans le salon.	Connected! You're in the lobby.
Connexion impossible : vérifie le code et que l'hôte a bien ouvert son port.	Can't connect: check the code and that the host opened their port.
Connexion à l'hôte...	Connecting to host...
Création de la partie...	Creating game...
Partie créée ! Envoie ton code à tes amis.	Game created! Send your code to your friends.
Partie fermée.	Game closed.
Tu as quitté le salon.	You left the lobby.
L'hôte a fermé la partie (ou la connexion a été perdue).	The host closed the game (or the connection was lost).
Pas de réponse de l'hôte. Vérifie le code et que son port est bien ouvert (UPnP ou redirection).	No answer from the host. Check the code and that their port is open (UPnP or forwarding).
Ta version du jeu est différente de celle de l'hôte.	Your game version differs from the host's.
La partie a déjà commencé. Attends la fin pour la rejoindre.	The game already started. Wait for it to end to join.
La partie est pleine (%d joueurs max).	The game is full (%d players max).
Impossible d'ouvrir le port %d sur ce PC (déjà utilisé ?).	Can't open port %d on this PC (already in use?).
Ouverture automatique du port sur ta box (UPnP)...	Opening the port on your router automatically (UPnP)...
Même box / Wi-Fi : %s   ·   port UDP %d	Same router / Wi-Fi: %s   ·   UDP port %d
Ta box n'a pas ouvert le port toute seule : le code marche chez toi (même Wi-Fi). Pour jouer via Internet, redirige le port UDP %d vers ce PC (%s) dans ta box, puis entre ton IP publique.	Your router didn't open the port: the code works at home (same Wi-Fi). To play over the Internet, forward UDP port %d to this PC (%s) in your router, then enter your public IP.
Ta box est derrière un CGNAT : tes amis hors de chez toi ne pourront pas se connecter. Demande une IPv4 publique à ton opérateur (souvent gratuit).	Your router is behind CGNAT: friends outside your home can't connect. Ask your ISP for a public IPv4 (often free).
%s a quitté la partie.	%s left the game.
GRILLÉ !	BUSTED!
GRILLÉS !	BUSTED!
COUP DE SIFFLET !	FINAL WHISTLE!
La deuxième mi-temps a commencé... et toi t'es toujours en train de fouiller la maison.	The second half has started... and you're still searching the house.
La deuxième mi-temps a commencé... et l'équipe est toujours en train de fouiller la maison.	The second half has started... and the team is still searching the house.
Toute l'équipe s'est fait attraper... Ce soir, c'est jus de pomme pour tout le monde.	The whole team got caught... Apple juice for everyone tonight.
\\nCe soir, c'est jus de pomme.	\\nApple juice for you tonight.
%s a ouvert ta cachette... et t'a trouvé.	%s opened your hiding spot... and found you.
%s t'a attrapé en pleine chasse au trésor.	%s caught you mid treasure hunt.
%s a ouvert ta cachette... et t'a trouvé.\\nCe soir, c'est jus de pomme.	%s opened your hiding spot... and found you.\\nApple juice for you tonight.
%s t'a attrapé en pleine chasse au trésor.\\nCe soir, c'est jus de pomme.	%s caught you mid treasure hunt.\\nApple juice for you tonight.
La deuxième mi-temps a commencé... et toi t'es toujours en train de fouiller la maison.\\nCe soir, c'est jus de pomme.	The second half has started... and you're still searching the house.\\nApple juice for you tonight.
Round atteint	Round reached
Bières trouvées	Beers found
Dans ce round	This round
Temps survécu	Time survived
Score	Score
Meilleur score	Best score
NOUVEAU RECORD !	NEW RECORD!
Nouveau record de survie !	New survival record!
SANTÉ !	CHEERS!
RATÉ... ILS ONT LEURS BIÈRES	MISSED... THEY GOT THEIR BEERS
Toutes les bières sont sur la table basse et le match reprend.\\n\\nBières : %d x 100\\nBonus temps : %d\\nBonus round : %d\\n\\nScore : %d\\n\\n+%d capsules  (total : %d)	All the beers are on the coffee table and the match is back on.\\n\\nBeers: %d x 100\\nTime bonus: %d\\nRound bonus: %d\\n\\nScore: %d\\n\\n+%d caps  (total: %d)
Appuie sur ENTRÉE pour la mi-temps suivante	Press ENTER for the next half-time
Appuie sur ENTRÉE pour la mi-temps suivante (toute l'équipe)	Press ENTER for the next half-time (whole team)
Appuie sur ENTRÉE quand t'es prêt	Press ENTER when you're ready
Appuie sur ENTRÉE quand toute l'équipe est prête	Press ENTER when the whole team is ready
En attente de l'hôte (%s)...	Waiting for the host (%s)...
VICTOIRE, MADAME !	VICTORY, MADAM!
Les darons n'auront pas leurs bières ce soir. Le match continue... sans eux.	No beers for the dads tonight. The match goes on... without them.
Le jeu s'est mal fermé la dernière fois. Un rapport a été enregistré :\\n%s	The game didn't close properly last time. A report was saved:\\n%s
Rapport créé (chemin copié) : %s	Report created (path copied): %s
ROUND %d	ROUND %d
%d bières	%d beers
1 bière en or	1 golden beer
%d:%02d	%d:%02d
Ta femme	Your wife
Ta femme + ta belle-mère	Your wife + mother-in-law
Ta femme + ta fille	Your wife + daughter
Ta femme + ta belle-mère + ta fille	Your wife + mother-in-law + daughter
Le chien	The dog
%d darons	%d dads
Vigilance : faible	Alertness: low
Vigilance : moyenne	Alertness: medium
Vigilance : élevée	Alertness: high
Vigilance : extrême	Alertness: extreme
Elle patrouille dans la maison. Si elle te repère : cours, ou cache-toi dans une armoire, un placard ou sous un lit.	She patrols the house. If she spots you: run, or hide in a wardrobe, a cupboard or under a bed.
Ce round est un DIDACTICIEL : suis les consignes à l'écran. Le chrono et ta femme attendent que tu aies appris les bases.	This round is a TUTORIAL: follow the on-screen tips. The clock and your wife wait until you've learned the basics.
Aux rounds suivants, elle finit d'abord ce qu'elle faisait (quelques secondes de répit) : profites-en pour fouiller.	In later rounds she first finishes what she was doing (a few seconds of respite): use it to search.
Pièces ouvertes : %s. Les autres s'ouvriront au fil des rounds.	Open rooms: %s. The others will open over the rounds.
salon, salle à manger, chambre, salle de bain	living room, dining room, bedroom, bathroom
Ta belle-mère est venue pour le week-end : elles sont deux maintenant.	Your mother-in-law is here for the weekend: there are two of them now.
Elle devient un peu plus attentive à chaque round : plus rapide, meilleure vue, meilleure oreille.	She gets a bit sharper every round: faster, better eyes, better ears.
L'ÉTAGE EST OUVERT ! La porte au bout du couloir mène à l'escalier. Nouvelles pièces : %s	UPSTAIRS IS OPEN! The door at the end of the hallway leads to the stairs. New rooms: %s
Nouvelle%s pièce%s : %s	New room%s%s: %s
Celui qui se fait attraper regarde les autres. Le round est gagné quand tous les survivants sont au canapé.	Whoever gets caught spectates. The round is won when all survivors are on the couch.
Au prochain round, l'étage s'ouvre...	Next round, upstairs opens...
Une seule vie : si elle t'attrape, c'est fini.	One life: if she catches you, it's over.
[%s] fouiller  ·  [%s] se cacher  ·  [%s] courir  ·  [%s] s'accroupir  ·  [%s] lancer un objet  ·  [%s] atout  ·  caméra : souris, flèches ou pavé tactile	[%s] search  ·  [%s] hide  ·  [%s] run  ·  [%s] crouch  ·  [%s] throw an item  ·  [%s] perk  ·  camera: mouse, arrows or touchpad
ROUND SPÉCIAL — %s : %s	SPECIAL ROUND — %s: %s
Contre la montre	Against the clock
Beaucoup moins de temps... mais le bonus de temps compte double.	Much less time... but the time bonus counts double.
Une seule bière, EN OR, cachée tout au fond de la maison. Elle rapporte gros.	A single GOLDEN beer, hidden deep in the house. Big reward.
Match nul	Draw
Très peu de temps au départ : chaque bière trouvée rajoute 20 secondes au chrono.	Very little time to start: each beer found adds 20 seconds.
Prolongations	Extra time
Si le temps est écoulé : une minute de rab ! Mais elles accélèrent.	If time runs out: one more minute! But they speed up.
À partir de maintenant, il peut se passer des choses : livreur, téléphone, chien du voisin, coupure de courant...	From now on, things can happen: delivery guy, phone call, neighbour's dog, power cut...
LE CHIEN est dans la maison : il renifle les cachettes où il y a des bières (suis-le !)... mais si tu portes des bières, il te suit en aboyant. Une caresse [%s] le calme.	THE DOG is in the house: he sniffs the spots with beers (follow him!)... but if you carry beers, he follows you barking. A pat [%s] calms him down.
TA FILLE ADO est rentrée : elle ne t'attrape pas, mais si elle te voit, elle te dénonce à sa mère !	YOUR TEEN DAUGHTER is home: she won't catch you, but if she sees you, she tells her mum!
C'EST TOI LA FEMME ! Attrape tous les darons (au contact, ou en ouvrant leur cachette) avant qu'ils aient bu leurs bières.	YOU ARE THE WIFE! Catch every dad (by touching them, or by opening their hiding spot) before they drink their beers.
%s joue ta femme ce soir... Méfie-toi, elle réfléchit !	%s is playing your wife tonight... Careful, she thinks!
Bonus : %s  →  gagne un atout [%s]	Bonus: %s  →  earn a perk [%s]
 (faibles au début, de plus en plus puissants)	 (weak at first, stronger and stronger)
Bonus : %s  →  gagne un atout [%s] (faibles au début, de plus en plus puissants)	Bonus: %s  →  earn a perk [%s] (weak at first, stronger and stronger)
Des objets de diversion traînent dans la maison : [%s] ramasser, [%s] lancer pour l'envoyer ailleurs.	Distraction items are lying around: [%s] pick up, [%s] throw to send her elsewhere.
LE BÉBÉ EST LÀ ! Vole-lui sa tutute [%s] : il hurle et sa mère accourt le consoler.	THE BABY IS HERE! Steal his pacifier [%s]: he screams and his mum rushes to comfort him.
Le bébé joue quelque part... sa tutute peut te sauver la mise.	The baby is playing somewhere... his pacifier can save your skin.
fouille %d meubles	search %d pieces of furniture
fouille %d meubles dans la pièce « %s »	search %d pieces of furniture in the « %s »
reste caché %d s d'affilée	stay hidden %d s in a row
trouve %d bières sans te faire repérer	find %d beers without being spotted
trouve %d bière%s en étant accroupi	find %d beer%s while crouching
sème ta femme pendant une poursuite	lose your wife during a chase
vole la tutute du bébé	steal the baby's pacifier
distrais ta femme avec un objet lancé	distract your wife with a thrown item
%s  (%d/%d)	%s  (%d/%d)
Bonus accompli !	Bonus done!
Mode fantôme	Ghost mode
elle ne peut plus te voir ni t'entendre	she can't see or hear you
Endurance illimitée	Unlimited stamina
tu cours sans t'essouffler	you run without getting tired
Pas de velours	Silent steps
tu ne fais presque plus de bruit	you make almost no noise
Flair à bière	Beer sense
les cachettes à bière brillent autour de toi	beer hiding spots glow around you
Temps mort	Time out
les femmes avancent au ralenti	the women move in slow motion
Objectif accompli ! Atout gagné : %s  —  [%s] pour l'activer	Objective done! Perk earned: %s  —  [%s] to use it
Objectif accompli ! (+100 points, atouts déjà pleins)	Objective done! (+100 points, perks already full)
Repéré ! L'objectif « sans te faire repérer » repart de zéro.	Spotted! The « without being spotted » objective restarts.
Aucun atout : remplis l'objectif bonus du round pour en gagner un.	No perk: complete the round's bonus objective to earn one.
Un atout est déjà actif.	A perk is already active.
%s : %s  (%d s)	%s: %s  (%d s)
Tu n'as aucun objet à lancer.	You have no item to throw.
Tes poches sont pleines (%d objets max).	Your pockets are full (%d items max).
Tu as ramassé : %s  —  [%s] pour le lancer	Picked up: %s  —  [%s] to throw it
%s lancé !	%s thrown!
Ça marche : elle va voir ce qui se passe...	It works: she's going to check it out...
Personne ne l'a entendu...	Nobody heard it...
Réveil	Alarm clock
Pétard	Firecracker
Radio	Radio
le réveil	the alarm clock
le pétard	the firecracker
la radio	the radio
l'objet	the item
Ramasser 	Pick up 
Le bébé hurle ! Sa mère va rappliquer... file !	The baby screams! His mum is coming... run!
Voler la tutute du bébé	Steal the baby's pacifier
Round %d   ·   %d pts	Round %d   ·   %d pts
COURS !	RUN!
Elle se doute...	She's suspicious...
Hmm ?	Hmm?
Bruit : 	Noise: 
Silencieux	Silent
Discret	Quiet
Bruyant	Loud
TRÈS BRUYANT	VERY LOUD
Bruit : %s   —   ELLE T'A ENTENDU !	Noise: %s   —   SHE HEARD YOU!
Trouve les %d bières !	Find the %d beers!
Trouve LA BIÈRE EN OR !	Find THE GOLDEN BEER!
Une bière dans %s !	A beer in %s!
Une bière dans %s !  (%d/%d)	A beer in %s!  (%d/%d)
Rien dans %s...	Nothing in %s...
Toutes les bières ! Retourne vite au canapé !	All the beers! Back to the couch, quick!
Toutes les bières ! Tout le monde au canapé !	All the beers! Everyone to the couch!
%s a trouvé une bière !  (%d/%d)	%s found a beer!  (%d/%d)
%d/%d  AU CANAPÉ !	%d/%d  TO THE COUCH!
[%s] Fouiller %s	[%s] Search %s
Déjà fouillé : %s	Already searched: %s
     [%s] Se cacher %s	     [%s] Hide %s
Caché %s  -  [%s] sortir	Hidden %s  -  [%s] exit
[%s] %s	[%s] %s
dans 	in 
sous 	under 
Équipe : 	Team: 
 (attrapé)	 (caught)
%s s'est fait attraper !	%s got caught!
%s a ouvert ta cachette !	%s opened your hiding spot!
%s t'a attrapé !	%s caught you!
Éliminé... tu regardes tes potes. Ils peuvent encore gagner le round !	Out... you're watching your mates. They can still win the round!
Éliminé	Out
Éliminé — tu regardes %s   [%s] changer	Out — watching %s   [%s] switch
Elle t'a perdu de vue... respire.	She lost sight of you... breathe.
● MICRO	● MIC
%d FPS  (min %d)	%d FPS  (min %d)
DIDACTICIEL — étape %d / %d	TUTORIAL — step %d / %d
[Entrée] passer le didacticiel	[Enter] skip tutorial
Regarde autour de toi avec la souris (ou les flèches).	Look around with the mouse (or the arrows).
Déplace-toi avec %s.	Move with %s.
Approche-toi d'un meuble, vise-le et MAINTIENS [%s] pour le fouiller. Les bières sont cachées dans les meubles.	Walk up to a piece of furniture, aim at it and HOLD [%s] to search it. Beers are hidden in furniture.
Maintiens [%s] pour t'accroupir : tu avances lentement mais sans bruit. Regarde la jauge de bruit en bas à gauche.	Hold [%s] to crouch: you move slowly but silently. Watch the noise gauge bottom left.
Maintiens [%s] en avançant pour courir : rapide, mais très bruyant et fatigant.	Hold [%s] while moving to run: fast, but very loud and tiring.
Vise une armoire, un placard ou un lit et appuie sur [%s] pour t'y cacher.	Aim at a wardrobe, a cupboard or a bed and press [%s] to hide in it.
Parfait. Appuie à nouveau sur [%s] pour sortir de ta cachette.	Perfect. Press [%s] again to come out.
Attention, ta femme se met à patrouiller ! Si un « ? » apparaît au-dessus d'elle, elle se doute de quelque chose ; un « ! », elle te poursuit : fuis ou cache-toi.	Careful, your wife starts patrolling! A « ? » above her means she suspects something; a « ! » means she's chasing you: run or hide.
Trouve toutes les bières (compteur en haut à droite)... le chrono démarre !	Find all the beers (counter top right)... the clock starts!
Bien joué !	Well done!
Didacticiel passé : le chrono démarre !	Tutorial skipped: the clock starts!
Ding dong ! Un livreur sonne à la porte : elle va ouvrir.	Ding dong! A delivery guy at the door: she goes to answer.
Le téléphone sonne : elle est pendue au bout du fil.	The phone rings: she's stuck on the line.
Le chien du voisin aboie : elles t'entendent beaucoup moins !	The neighbour's dog is barking: they can barely hear you!
COUPURE DE COURANT ! [%s] pour la lampe torche (mais elle te verra).	POWER CUT! [%s] for the flashlight (but she'll see you).
Le courant est revenu.	The power is back.
PROLONGATIONS ! Une minute de rab... et elles accélèrent !	EXTRA TIME! One more minute... and they speed up!
PROLONGATIONS	EXTRA TIME
LA BIÈRE EN OR ! Retourne au canapé !	THE GOLDEN BEER! Back to the couch!
+20 secondes !	+20 seconds!
Ta fille t'a dénoncé ! Ta femme arrive...	Your daughter snitched! Your wife is coming...
Caresser le chien	Pet the dog
Le chien est tout content : il te laisse tranquille un moment.	The dog is happy: he leaves you alone for a while.
TU ES LA FEMME ! Attrape les darons avant qu'ils boivent leurs bières.  [%s] courir · [%s] ouvrir une cachette · tu bouges dans 8 s	YOU ARE THE WIFE! Catch the dads before they drink their beers.  [%s] run · [%s] open a hiding spot · you can move in 8 s
Tu es la femme — %s : courir · %s : ouvrir la cachette devant toi	You are the wife — %s: run · %s: open the hiding spot in front of you
Personne là-dedans...	Nobody in there...
REPLAY	REPLAY
  —  RALENTI	  —  SLOW MOTION
      [Entrée] passer	      [Enter] skip
REPLAY      [Entrée] passer	REPLAY      [Enter] skip
REPLAY  —  RALENTI      [Entrée] passer	REPLAY  —  SLOW MOTION      [Enter] skip
MODE PHOTO — déplacer : %s %s %s %s · monter/descendre : %s / %s · zoom : molette · PHOTO : clic ou Entrée · cacher l'aide : H · quitter : %s	PHOTO MODE — move: %s %s %s %s · up/down: %s / %s · zoom: wheel · PHOTO: click or Enter · hide help: H · exit: %s
Ta belle-mère	Your mother-in-law
Ta fille	Your daughter
%s : « %s »	%s: « %s »
MI-TEMPS\\n1 - 1	HALF-TIME\\n1 - 1
MI-TEMPS\\nROUND %d	HALF-TIME\\nROUND %d
Hein ? C'était quoi ce bruit ?	Huh? What was that noise?
Chéri ? C'est toi ?	Honey? Is that you?
J'ai entendu quelque chose...	I heard something...
Hmm ?...	Hmm?...
Qu'est-ce que tu fabriques, toi ?	What are you up to?
Chéri... ?	Honey...?
JE T'AI VU !	I SAW YOU!
REVIENS ICI !	GET BACK HERE!
TU VAS VOIR CE QUE TU VAS PRENDRE !	YOU'RE IN FOR IT NOW!
PAS DE BIÈRE CE SOIR !	NO BEER TONIGHT!
Je sais que t'es là...	I know you're here...
Sors de ta cachette, chéri...	Come out, honey...
Je vais te trouver...	I'll find you...
Tu peux pas te cacher éternellement...	You can't hide forever...
Et là-dedans ?...	And in here?...
Je t'entends respirer...	I can hear you breathing...
Coucou...	Peekaboo...
Hmm... personne.	Hmm... nobody.
T'as de la chance.	You're lucky.
La prochaine fois...	Next time...
Il s'est volatilisé...	He vanished...
Bon... je reviendrai.	Fine... I'll be back.
Tu perds rien pour attendre !	You're not off the hook!
J'ai dû rêver...	I must have dreamt it...
Il a intérêt à rester sur son canapé.	He'd better stay on his couch.
Il les trouvera jamais, mes cachettes.	He'll never find my hiding spots.
Je l'entends... quelque part.	I can hear him... somewhere.
Chéri ? T'es toujours devant le match ?	Honey? Still watching the match?
TROUVÉ !	FOUND YOU!
Oh mon bébé ! Qu'est-ce qui se passe ?	Oh my baby! What's wrong?
Chuuut, maman arrive !	Shhh, mummy's coming!
Qui t'a pris ta tutute ?!	Who took your pacifier?!
Là, là... chuuut...	There, there... shhh...
Fais dodo, mon cœur...	Go to sleep, sweetheart...
Voilà ta tutute, mon chéri.	Here's your pacifier, darling.
C'est quoi ce boucan ?!	What's that racket?!
Qui a mis ça là ?	Who put that there?
Encore un de tes gadgets !	Another one of your gadgets!
Bon, c'est réglé.	Right, sorted.
Pfff... n'importe quoi.	Pfff... ridiculous.
Je vais finir par devenir folle.	I'm going to lose my mind.
J'arrive ! C'est sûrement mon colis !	Coming! That must be my parcel!
Oui oui, j'arrive !	Yes yes, coming!
Encore un de tes achats en ligne ?	Another one of your online orders?
Allô ? Ah, maman !	Hello? Oh, mum!
Allô Josiane ? Tu ne devineras jamais...	Hello Josiane? You'll never guess...
Oui... oui... non mais attends...	Yes... yes... no but wait...
Qui va là ?	Who goes there?
C'est encore lui, je parie...	It's him again, I bet...
Tiens tiens tiens...	Well well well...
Je t'ai à l'œil, mon gendre.	I've got my eye on you, son-in-law.
MA FILLE ! IL EST LÀ !	DARLING! HE'S HERE!
VIENS ICI, VAURIEN !	COME HERE, YOU RASCAL!
Il se cache comme un rat...	Hiding like a rat...
Je vais le trouver, moi.	I'll find him, I will.
Voyons voir là-dedans...	Let's see in here...
Je sens l'odeur de la bière...	I can smell beer...
Pfff... rien.	Pfff... nothing.
Il est malin, le bougre.	Clever, the rascal.
Il m'a semée, le gredin.	He lost me, the scoundrel.
Mes vieilles jambes...	My old legs...
De mon temps, on regardait pas le foot.	In my day, we didn't watch football.
Quelle poussière dans cette maison...	So much dust in this house...
ATTRAPÉ !	GOT YOU!
Mon petit-fils pleure !	My grandson is crying!
J'arrive, mon trésor !	Coming, my treasure!
Mamie est là...	Granny's here...
Chuuut, mon ange...	Shhh, my angel...
Quel vacarme !	What a racket!
Qu'est-ce que c'est que ce machin ?	What on earth is this thing?
Voilà, silence.	There, silence.
Ces jeunes, alors...	Young people these days...
Qui sonne à cette heure-ci ?	Who's ringing at this hour?
J'y vais, ma fille !	I'll get it, dear!
Allô ? Parlez plus fort !	Hello? Speak up!
Allô, c'est le docteur ?	Hello, is that the doctor?
Hein ?	Huh?
Papa ?	Dad?
C'est quoi ce bruit...	What's that noise...
Euh... papa ?	Er... dad?
Attends, t'es où là ?	Wait, where are you?
MAMAAAN ! PAPA EST LÀ !	MUUUM! DAD'S HERE!
MAMAN ! IL CHERCHE LES BIÈRES !	MUM! HE'S LOOKING FOR THE BEERS!
MAMAN ! VIENS VOIR !	MUM! COME AND SEE!
Bof...	Meh...
Il est pas là.	He's not here.
MAMAN ! IL S'EST CACHÉ LÀ-DEDANS !	MUM! HE'S HIDING IN THERE!
MAMAN ! IL EST DANS LE PLACARD !	MUM! HE'S IN THE CUPBOARD!
Bon.	OK.
Pfff, il est parti.	Ugh, he's gone.
Trop nul ce match...	This match is so lame...
J'ai plus de batterie...	My battery's dead...
Mdr cette vidéo	Lol this video
Quelqu'un a vu mon chargeur ?	Has anyone seen my charger?
Grillé !	Busted!
Oh non, le petit pleure...	Oh no, the little one's crying...
Chut...	Shh...
C'est quoi ce truc ?	What's this thing?
Bref.	Whatever.
C'est pour moi ?	Is it for me?
Allô ?	Hello?
salon	living room
salle à manger	dining room
cuisine	kitchen
garage	garage
couloir	hallway
chambre	bedroom
salle de bain	bathroom
chambre du petit	kid's room
bureau	study
buanderie	laundry room
cage d'escalier	stairwell
palier	landing
chambre d'amis	guest room
dressing	walk-in closet
salle de jeux	games room
bibliothèque	library
salle de sport	gym
home cinéma	home cinema
débarras	storage room
chambre de la belle-mère	mother-in-law's room
salle de bain de l'étage	upstairs bathroom
toilettes	toilet
lingerie	linen room
atelier	workshop
bureau de madame	madam's study
salle de musique	music room
salle de billard	billiard room
cellier	pantry
véranda	conservatory
chambre des jumeaux	twins' room
salle d'eau	shower room
atelier de couture	sewing room
grenier	attic
salle de yoga	yoga room
chambre de l'ado	teen's room
salle de repassage	ironing room
chambre de bébé	nursery
salle de bain des invités	guest bathroom
l'armoire	the wardrobe
l'armoire d'amis	the guest wardrobe
l'armoire de bébé	the nursery wardrobe
l'armoire de l'ado	the teen's wardrobe
l'armoire de l'atelier	the workshop cabinet
l'armoire de la belle-mère	the mother-in-law's wardrobe
l'armoire des jumeaux	the twins' wardrobe
l'armoire du débarras	the storage wardrobe
l'armoire du petit	the kid's wardrobe
l'armoire métallique	the metal cabinet
l'armoire à draps	the linen cupboard
l'armoire à linge	the laundry cupboard
l'armoire à pharmacie	the medicine cabinet
l'armoire à produits	the cleaning cupboard
l'armoire à tissus	the fabric cupboard
l'horloge comtoise	the grandfather clock
l'établi	the workbench
l'établi de l'atelier	the workshop bench
l'étagère	the shelf
l'étagère de madame	madam's shelf
l'étagère du débarras	the storage shelf
l'étagère du petit	the kid's shelf
l'étagère à DVD	the DVD shelf
l'étagère à chaussures	the shoe rack
l'étagère à conserves	the pantry shelf
l'étagère à jeux	the games shelf
l'étagère à papier	the paper shelf
l'étagère à partitions	the sheet music shelf
l'étagère à tapis	the mat shelf
l'étui à instruments	the instrument case
l'îlot	the kitchen island
la baignoire	the bathtub
la baignoire de l'étage	the upstairs bathtub
la baignoire de la salle d'eau	the shower room tub
la baignoire des invités	the guest bathtub
la bibliothèque	the bookcase
la caisse de l'atelier	the workshop crate
la caisse à outils	the toolbox
la chasse d'eau	the toilet tank
la chasse d'eau de l'étage	the upstairs toilet tank
la chasse d'eau des invités	the guest toilet tank
la coiffeuse	the dressing table
la commode	the chest of drawers
la commode d'amis	the guest chest of drawers
la commode de la chambre	the bedroom chest of drawers
la commode du palier	the landing chest of drawers
la commode à tissus	the fabric drawers
la console de l'entrée	the hall console
la corbeille de la lingerie	the linen basket
la corbeille à linge	the laundry basket
la deuxième machine	the second machine
la grande bibliothèque	the big bookcase
la machine à laver	the washing machine
la penderie	the wardrobe rail
la plante de la bibliothèque	the library plant
la plante de la salle à manger	the dining room plant
la plante de la véranda	the conservatory plant
la plante du couloir	the hallway plant
la plante du palier	the landing plant
la poubelle	the bin
la sécheuse	the dryer
la table basse	the coffee table
la table de chevet	the bedside table
la table de chevet d'amis	the guest bedside table
la table à couture	the sewing table
la table à langer	the changing table
la vieille armoire du grenier	the old attic wardrobe
la vieille malle	the old trunk
le bambou	the bamboo
le bar du billard	the billiard bar
le buffet	the sideboard
le buffet du salon	the living room sideboard
le bureau	the desk
le bureau de l'ado	the teen's desk
le bureau de madame	madam's desk
le bureau du petit	the kid's desk
le canapé	the sofa
le canapé de la véranda	the conservatory sofa
le canapé du home cinéma	the cinema sofa
le casier de sport	the sports locker
le casier à vin	the wine rack
le chiffonnier	the tallboy
le classeur de madame	madam's filing cabinet
le classeur métallique	the metal filing cabinet
le clic-clac	the sofa bed
le coffre de jardin	the garden chest
le coffre de la voiture	the car boot
le coffre à boules	the ball chest
le coffre à coussins	the cushion chest
le coffre à couvertures	the blanket chest
le coffre à haltères	the weights chest
le coffre à jeux	the games chest
le coffre à jouets	the toy chest
le coffre à jouets des jumeaux	the twins' toy chest
le coffre à peluches	the plushie chest
le congélateur	the freezer
le fauteuil	the armchair
le fauteuil club	the club chair
le fauteuil de lecture	the reading chair
le four	the oven
le frigo	the fridge
le lavabo de l'étage	the upstairs sink
le lavabo de la salle d'eau	the shower room sink
le lavabo des invités	the guest sink
le lave-vaisselle	the dishwasher
le lit	the bed
le lit d'amis	the guest bed
le lit de l'ado	the teen's bed
le lit de la belle-mère	the mother-in-law's bed
le lit du petit	the kid's bed
le lit superposé	the bunk bed
le meuble	the cabinet
le meuble des toilettes	the toilet cabinet
le meuble du home cinéma	the cinema cabinet
le meuble télé	the TV unit
le meuble vasque	the vanity unit
le meuble zen	the zen cabinet
le meuble à chaussures	the shoe cabinet
le panier de l'étage	the upstairs basket
le panier de repassage	the ironing basket
le panier à linge	the laundry hamper
le panier à linge de la salle d'eau	the shower room hamper
le piano	the piano
le placard de droite	the right cupboard
le placard de gauche	the left cupboard
le placard du couloir	the hallway cupboard
le placard sous l'évier	the under-sink cupboard
le placard à balais	the broom cupboard
le placard à épices	the spice cupboard
le pot de fleurs	the flower pot
le pouf	the pouffe
le pouf géant	the giant beanbag
le présentoir à queues	the cue rack
le réservoir des WC	the toilet tank
le sèche-linge	the tumble dryer
le sèche-linge du haut	the upstairs dryer
le vaisselier	the dresser
les cartons	the boxes
les cartons de Noël	the Christmas boxes
les cartons de souvenirs	the keepsake boxes
les cartons du cellier	the pantry boxes
les placards du haut	the upper cupboards
les tiroirs de la cuisine	the kitchen drawers
les toilettes de l'étage	the upstairs toilet
les toilettes des invités	the guest toilet
les vieux cartons	the old boxes
les vieux cartons du grenier	the old attic boxes
les étagères de livres	the bookshelves"""
