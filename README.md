# 🍺 Le Daron à la Mi-Temps

Jeu 3D d'infiltration comique réalisé avec **Godot 4** (GDScript, tout est généré en code : maison, meubles, personnages, sons, icônes).

C'est la mi-temps du match. Ta femme a caché les bières dans toute la maison : fouille les meubles, ramasse-les et retourne sur le canapé avant la reprise… sans te faire attraper.

## Fonctionnalités

- Maison procédurale qui se débloque pièce par pièce au fil des rounds (étage au round 10)
- Round 1 en **didacticiel guidé**, difficulté progressive
- IA de la femme : patrouille, vision, ouïe, recherche, contournement des meubles (navmesh)
- Belle-mère à partir du round 8, bébé et sa tétine à partir du round 10
- Cachettes : armoires, placards, dessous de lit, coffre de voiture
- Objets de diversion (réveil, pétard, radio), objectifs bonus et atouts
- Jauges de bruit et d'endurance, une seule vie
- **Multijoueur en ligne jusqu'à 4** (ENet, connexion directe, codes d'invitation, UPnP, sans serveur payant) avec une carte plus grande
- Menus, options, réassignation des touches, rapport de bug intégré

## Lancer le jeu

1. Télécharger **Godot 4.x** (version standard) sur <https://godotengine.org/download>
2. Ouvrir `project.godot` avec Godot, puis appuyer sur **F5**

Sous Windows, `lancer_jeu.bat` lance le jeu si l'exécutable Godot est placé dans un dossier `Godot/` à côté du projet.

## Contrôles (par défaut)

| Action | Touche |
|---|---|
| Se déplacer | ZQSD / WASD |
| Fouiller / interagir | E |
| Se cacher | F |
| Courir | Shift |
| S'accroupir | Ctrl |
| Lancer un objet | G |
| Atout | R |
| Pause | Échap |

## Multijoueur

Un joueur crée la partie et partage le code d'invitation `DARON-…`. Les autres le collent dans **Rejoindre**. Si la box n'ouvre pas le port automatiquement (UPnP), il faut rediriger le port UDP indiqué vers le PC de l'hôte.
