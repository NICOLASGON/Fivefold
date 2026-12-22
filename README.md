# FpsGame — prototype FPS Godot 4

Tout est généré en code (GDScript) : entrées, arène, caisses physiques, joueur, armes, grenades, réticule, drapeaux, bombe.
Seuls les voix de l'annonceur (`assets/sfx`) et les polices du HUD (`assets/fonts`) sont des fichiers ;
leurs crédits et licences sont dans le `CREDITS.md` de chaque dossier.

## Lancer
1. Télécharger Godot 4 (version standard) sur https://godotengine.org/download — aucune installation.
2. Ouvrir Godot → **Importer** → sélectionner `project.godot`.
3. **F5** pour jouer.

## Exporter (Windows, macOS, Linux)
1. Une seule fois : dans Godot, **Éditeur → Gérer les modèles d'export** → télécharger ceux de la version utilisée.
2. `tools/export.sh` construit les trois archives dans `export/` (dossier ignoré par git).
   Le numéro de version vient de `config/version` dans `project.godot`, les réglages de `export_presets.cfg`.

| Système | À envoyer | Premier lancement |
|---|---|---|
| Windows (x86_64) | `FpsGame-…-windows.zip` | SmartScreen : « Informations complémentaires » → « Exécuter quand même » |
| macOS (Intel et Apple Silicon) | `FpsGame-…-macos.zip` | Bloqué au premier essai : Réglages Système → Confidentialité et sécurité → « Ouvrir quand même » |
| Linux (x86_64) | `FpsGame-…-linux.tar.gz` | Extraire, puis `./FpsGame.x86_64` |

Ces avertissements viennent de ce que le jeu n'est pas signé par un éditeur reconnu (macOS : signature locale, sans notarisation).

## Commandes
| Action | Clavier / souris | Manette |
|---|---|---|
| Se déplacer | ZQSD (AZERTY) / WASD (QWERTY) / flèches | Stick gauche |
| Regarder | Souris | Stick droit |
| Sauter | Espace | A / Croix |
| S'agenouiller (maintenir) | Ctrl ou C | Clic du stick gauche |
| Tirer | Clic gauche (maintenu = rafale) | Gâchette droite |
| Recharger | R (automatique quand le chargeur est vide) | X / Carré |
| Grenade (en main ; le tir la lance) | 5 ou G (touche ( en AZERTY) | LB |
| Bombe en main, quand tu la portes | 6 (touche § ou - en AZERTY) | |
| Poser la bombe (maintenir, sans bouger) | Tir avec la bombe en main, ou E | B / Rond |
| Désamorcer la bombe (maintenir, sans bouger ni tirer) | E | B / Rond |
| Lunette du sniper (on / off) | Clic droit | Gâchette gauche |
| Couteau / Pistolet / Mitraillette / Sniper | 1 / 2 / 3 / 4 (touches & é " ' en AZERTY), molette | RB (couteau), Y (arme suivante) |
| Menu pause (reprendre, recommencer, changer de mode, quitter) | Échap | Start |
| Plein écran / fenêtre (plein écran au démarrage) | F11 | |

## Multijoueur en réseau local
Jusqu'à 10 joueurs (5 par équipe) sur le même réseau ; des soldats IA prennent les places libres.
1. Sur un ordinateur : écran de départ → **Multijoueur en réseau local** (ou touche L) → **Créer une partie**.
2. Sur les autres : même écran, la partie apparaît dans la liste. Sinon, entrer l'adresse affichée dans le salon de l'hôte.
3. Dans le salon, chacun peut changer d'équipe ; l'hôte choisit la carte et le mode, puis lance la partie.

- Tous les ordinateurs doivent avoir la même version du jeu. L'hôte doit autoriser le jeu dans son pare-feu
  (UDP 24570 pour la partie, 24571 pour la liste), et macOS peut demander l'accès au réseau local.
- On peut arriver en cours de partie : on entre en jeu à la manche suivante. Si un joueur part, un soldat IA
  le remplace à sa réapparition ou à la manche suivante. Si l'hôte part, la partie s'arrête.
- Le menu (Échap) n'arrête pas le jeu en réseau. Seul l'hôte peut recommencer ou ramener tout le monde au salon.
- L'hôte calcule la partie (IA, dégâts, objectifs). Chaque joueur déplace son propre corps et détecte ses propres
  touches, pour viser sans décalage : c'est fait pour jouer entre gens de confiance, pas contre des tricheurs.

## Cartes
Deux cartes au choix sur l'écran de départ (boutons « Carte », ou touche C) ; la dernière jouée est gardée
quand on recommence. Elles sont décrites en ASCII dans `scripts/level.gd` (`MAPS`).

### Petite arène
Environ 63 × 66 m, pour des manches plus rapides (65 m du départ sud aux sites, contre 100 m sur la grande).
Les deux zones de départ ne s'ouvrent que sur les côtés. Trois chemins courts : une ruelle à l'ouest, le milieu
autour d'un bloc central, et une halle à l'est, couverte au sud ; une passerelle à l'étage traverse les trois
au-dessus du bloc, avec une rampe à chaque bout.

### Grande arène
Arène originale d'environ 100 × 115 m, à l'échelle des grandes cartes de ce genre de jeu, entourée de bâtiments
de 8 m et sur deux niveaux, décrite en ASCII dans `scripts/level.gd` (une case = 3 m) :
`GROUND` pour le rez-de-chaussée, `UPPER` pour l'étage. Elle n'est pas symétrique.
- Au nord, la zone de départ des défenseurs, entre le site A (ouest, avec un balcon) et le site B (est, avec
  une plateforme surélevée et un recoin couvert dessous). Au sud, la zone de départ des attaquants, avec une tour.
- Trois chemins entre les deux : à l'ouest une ruelle en zigzag avec un balcon, qui débouche sur A par un passage
  étroit ; au milieu un long couloir et une cour traversée par une passerelle (avec un raccourci vers A) ;
  à l'est une halle couverte, sombre et éclairée par des plafonniers, qui mène à B.
- Rez-de-chaussée : `X` bâtiment (8 m), `#` mur (4 m), `.` sol, `m` bloc bas, `o` pilier, `c` pile de caisses physiques,
  `n` / `s` zone de départ nord / sud, `F` / `f` base du drapeau rouge / bleu, `A` / `B` sites de bombe.
- Étage (4 m) : `.` plancher, `#` mur à l'étage, `r` toit (on ne marche pas dessus), `^ v < >` rampe qui monte vers
  le haut, le bas, la gauche ou la droite du plan. Garde-corps de 1,3 m au bord de l'étage, trop hauts pour sauter par-dessus.
- Capture du drapeau : les bleus partent du sud, les rouges du nord, et réapparaissent dans leur zone de départ.
- Bombe : les attaquants partent toujours du sud et les défenseurs du nord ; les équipes changent de côté à la mi-temps.
- Un maillage de navigation est calculé au lancement (moins d'une seconde) sur les deux niveaux.
  La minicarte montre l'étage en plus clair, les endroits couverts plus sombres, les rampes en orange avec une flèche
  vers le haut, et un anneau blanc autour de ceux qui sont à l'étage.

## Armes
- Couteau, pistolet, mitraillette, sniper (lunette au clic droit) : touches 1 à 4.
- Grenades (5 ou G) : deux par manche en mode bombe, deux par vie en capture du drapeau. Le tir la lance là où tu
  regardes (plus loin en visant haut) ; elle rebondit, roule un peu et explose au bout de 2,2 s : mortelle à 2 m,
  blessante jusqu'à 7 m, sauf derrière un mur. Elle épargne tes coéquipiers, pas toi. Après la dernière, tu reprends ton arme.
  Les soldats en ont une par vie : ils la lancent sur un ennemi à 9-30 m, ou là où ils viennent d'en voir un
  disparaître, en choisissant une trajectoire qui passe au-dessus des obstacles.
- Bombe (6) : quand tu la portes, elle se prend en main comme une arme, et un bandeau l'indique sur un site.
  Tir maintenu sur A ou B (ou E) : tu tapes le code sur son clavier, puis tu reprends ton arme une fois posée.
  Les soldats posent à genou, la bombe sur la cuisse, et tapent sur le clavier.
- Tu as le même corps de robot que les soldats, à la couleur de ton équipe : il marche, tient ton arme, s'incline
  avec ta visée, porte la bombe sur le dos, s'agenouille pour la poser, et tombe en laissant un corps quand tu meurs.
  Ta caméra n'en voit que l'ombre au sol.
- À genou (Ctrl ou C maintenu) : yeux à 1,05 m au lieu de 1,6 m, silhouette plus basse (tu te caches derrière les
  caisses et les murets), deux fois plus lent, dispersion des tirs réduite de 40 %, pas de saut. Tu ne te relèves
  que s'il y a la place au-dessus de toi. Poser ou désamorcer la bombe se fait toujours à genou.
- Les soldats tiennent leur arme contre le buste : main droite sur la poignée, main gauche sous le canon,
  et l'arme suit le buste quand ils marchent.

## Gameplay — 5 contre 5 par manches, deux modes
- Écran de départ (`scripts/mode_menu.gd`) : on choisit la carte puis le mode, **Capture du drapeau** ou **Bombe**
  (clic, flèches et Entrée, touches 1 et 2, ou manette), devant une vue de l'arène qui tourne lentement.
  « Recommencer » dans le menu pause relance une partie dans le même mode ; « Changer de mode ou de carte » et la fin d'un match
  ramènent à l'écran de départ.
- Toi + 4 alliés IA (bleus, au sud) contre 5 ennemis IA (rouges, au nord).
- Manche : 4 s de gel au départ (personne ne bouge ni ne tire), puis 2 min maximum.

### Capture du drapeau
- Une équipe gagne la manche en rapportant le drapeau adverse sur sa propre base.
- Réapparition après 5 s : un mort (toi ou un soldat) revient dans une des deux pièces d'angle
  de son camp, loin des adversaires si possible, avec toute sa vie et ses munitions. En attendant, tu regardes
  tes alliés et le décompte s'affiche en bas de l'écran (`respawn_delay` dans `scripts/main.gd` pour changer le délai).
- Drapeaux (`scripts/flag.gd`) :
  - marcher sur le drapeau adverse le prend (il se porte dans le dos) ;
  - le rapporter sur l'anneau de sa base donne la manche, à condition que son propre drapeau y soit ;
  - un porteur tué lâche le drapeau : un adversaire le reprend en marchant dessus, un coéquipier
    du drapeau le renvoie aussitôt à sa base, et il y revient seul au bout de 20 s ;
  - les drapeaux se voient à travers les murs (petit fanion) et sur la minicarte, même portés ;
    leur état est affiché sous le score, et les prises, pertes et retours dans le fil en haut à droite.
- Temps écoulé : l'équipe qui a fait le plus d'éliminations dans la manche la gagne (égalité : manche nulle).

### Bombe (`scripts/bomb.gd`)
- Les bleus attaquent pendant 4 manches, puis les camps s'inversent (les rouges attaquent, les bleus défendent).
  Les sites A et B sont toujours chez les défenseurs : cercle peint au sol avec sa lettre, et la lettre flotte au-dessus (cachée par les murs).
- Un attaquant au hasard (toi compris) porte la bombe dans le dos. Dans un site, il la pose en maintenant E 3 s
  sans bouger ni tirer ; lâcher la touche fait tout perdre. Un porteur tué lâche la bombe : un autre attaquant la ramasse
  en marchant dessus, les défenseurs ne peuvent pas la prendre.
- Posée, elle bipe de plus en plus vite et explose au bout de 40 s (le chrono passe au rouge et affiche ce décompte) :
  personne ne survit à moins de 7 m, et elle blesse jusqu'à 15 m. Un défenseur la désamorce en restant 6 s à côté (E maintenu).
- Pas de réapparition pendant la manche : un mort regarde ses alliés jusqu'à la manche suivante.
- Les attaquants gagnent si la bombe explose ou si tous les défenseurs sont morts ; les défenseurs gagnent s'ils la
  désamorcent, si tous les attaquants meurent avant qu'elle soit posée (après, il faut encore la désamorcer),
  ou si le temps s'écoule sans qu'elle soit posée.
- Les attaquants voient sur la minicarte où est la bombe ; les défenseurs seulement une fois posée. Une icône flotte
  au-dessus de la bombe, cachée par les murs comme les lettres des sites.
- Le porteur a la bombe fixée sur son sac à dos noir.
- Pendant la pose, la bombe grésille : un bourdonnement électrique grave, à intervalles irréguliers, qui monte peu
  à peu à mesure qu'elle s'arme ; pendant le désamorçage, on entend les clics des outils.
- IA : chaque soldat a un rôle pour la manche, et une équipe partage ce qu'elle voit (un ennemi repéré attire
  les coéquipiers proches).
  - Défenseurs : deux gardes cachés à couvert près de A et de B, tournés vers l'entrée du site ; deux embusqués
    à couvert à mi-chemin entre le départ des attaquants et un site, qui guettent le passage et se replient sur leur site
    s'il ne se passe rien ; un chasseur qui part chercher les attaquants. Tous courent à la bombe une fois posée
    et la désamorcent quand personne ne les vise.
  - Attaquants : le porteur file vers le site choisi pour la manche et pose dès qu'il n'a plus d'ennemi en vue ;
    le groupe avance avec lui, quelques mètres devant ; un soldat contourne par le chemin de l'autre site ; un chasseur
    part chercher les défenseurs ; en fin de manche tout le monde pousse vers le site. Ils ramassent la bombe si elle
    tombe, et une fois posée ils se cachent autour en surveillant l'arrivée des défenseurs. Deux alliés t'escortent
    quand ton équipe attaque.
- HUD : sous le score, l'état de la bombe (portée, au sol, posée et le temps restant, désamorçage en cours) ;
  à côté des scores, le nombre de joueurs en vie de chaque camp ; en bas, ce que tu peux faire (poser, désamorcer)
  avec une barre de progression ; dans le fil, les prises, pertes, poses et désamorçages.

### Commun aux deux modes
- Le premier à 5 manches gagne le match ; retour à l'écran de départ après 8 s.
  Matchs joués / gagnés sauvegardés dans `user://scores.cfg` (section `matches`).
- Tir ami activé : on peut blesser et tuer ses coéquipiers (signalé « tir allié » dans le fil des éliminations,
  un teamkill retire une élimination au joueur). Les IA ne tirent pas quand un allié est dans leur ligne de tir.
- Soldats IA (`scripts/soldier.gd`) : mitraillette (60 %), sniper (20 %) ou pistolet (20 %).
  Se déplacent sur la navigation, repèrent un adversaire en ligne de vue (champ de vision ~130°),
  réagissent après un court délai, tirent en rafales avec une imprécision qui grandit avec la distance,
  rechargent, poursuivent la dernière position vue et se retournent quand on leur tire dessus.
  Rôles en capture du drapeau (ceux du mode Bombe sont décrits plus haut) : chez les bleus, deux alliés t'escortent, un attaque le drapeau rouge, un défend le drapeau bleu ;
  chez les rouges, deux attaquent, un défend, deux patrouillent. Un porteur de drapeau court vers sa base
  en tirant, un attaquant avance vers le drapeau adverse sans s'arrêter pour se battre ; quand leur drapeau est pris ou au sol, les soldats (sauf les attaquants éloignés) courent le récupérer ;
  les attaquants couvrent un coéquipier porteur.
- 100 points de vie pour tout le monde. Tir à la tête : mortel.
- Armes du joueur (rechargées à chaque manche) :
  - Couteau : 55 dégâts à 2,3 m.
  - Pistolet : 25 dégâts, chargeur 12, réserve 48.
  - Mitraillette : 15 dégâts, ~13 balles/s, chargeur 30, réserve 90, légère dispersion.
  - Sniper : 100 dégâts, chargeur 5, réserve 10. Lunette x5 : un clic droit l'ouvre, un second la ferme.
    Sans la lunette : pas de viseur et tir imprécis.
- HUD en visière (`scripts/hud.gd`, `scripts/hud_canvas.gd`) : l'affichage est dessiné directement à l'écran,
  net au pixel, avec une inertie quand tu tournes la tête ou sautes (par pixels entiers), et des panneaux
  qui sautent un instant de côté quand tu es touché (plus un voile rouge sur les bords,
  qui pulse quand il te reste 30 % de vie ou moins). Le réticule et la lunette restent plats.
  - haut centre : scores des deux camps autour du chrono, éliminations de la manche, état des deux drapeaux
    (encadré quand un drapeau est porté ou au sol, rouge clignotant quand le tien est volé) ;
  - haut droite : fil des éliminations et des drapeaux (tes lignes ont un bord clair) ;
  - bas gauche : vie (chiffre au pochoir, jauge de 20 segments, la vie perdue reste blanche un instant), éliminations ;
  - bas droite : armes et touches, chargeur (un trait par balle), réserve, progression du rechargement ;
  - bas centre : ce qu'il faut faire du drapeau que tu portes ;
  - haut centre, au-dessus du réticule : annonces (manche, décompte, prise et vol de drapeau, mort, fin de manche) ;
  - haut gauche :
  minicarte avec tes alliés et les ennemis repérés par ton équipe.
- Sons : synthétisés en code au démarrage (`scripts/sfx.gd`, autoload `Sfx`), sons spatialisés pour les tirs des soldats.
- Annonceur (mêmes voix que le projet `moba`, plus « Headshot ») : « Double Kill », « Triple Kill »,
  « Unstoppable », « Rampage » quand tu enchaînes les éliminations à moins de 10 s d'écart sans mourir
  (ta mort remet le compteur à zéro) ; sinon
  « First Blood » pour la première élimination de la manche, « Headshot » pour un tir à la tête,
  ou « Elimination ». « You Died » à ta mort. Les tirs alliés ne comptent pas.

## Structure
- `main.tscn` + `scripts/main.gd` — scène principale, input map, lumière, caisses, déroulement des manches, réapparitions, spectateur.
- `scripts/player.gd` — contrôleur FPS et armes (couteau, pistolet, mitraillette, sniper).
- `scripts/projectile.gd` — projectile (raycast par frame, pousse les RigidBody3D).
- `scripts/level.gd` — carte sur deux niveaux (murs, étage, rampes, garde-corps, blocs, éclairage), navigation, points d'apparition.
- `scripts/soldier.gd` — soldat IA des deux équipes (perception, déplacements, tir, rôles autour des drapeaux).
- `scripts/flag.gd` — drapeau d'une équipe (prise, port, perte, retour, capture) et sa base.
- `scripts/bomb.gd` — bombe (port, perte, ramassage, pose, minuterie, désamorçage, explosion) et les deux sites A et B.
- `scripts/grenade.gd` — grenade lancée (rebonds, roulement freiné, explosion).
- `scripts/explosion.gd` — effet d'explosion et dégâts de souffle, partagés par la bombe et les grenades.
- `scripts/mode_menu.gd` — écran de départ : choix du mode de jeu.
- `scripts/net.gd` — réseau local (autoload `Net`) : connexion, recherche des parties, salon, messages entre machines.
  Augmenter `VERSION` quand les messages changent.
- `scripts/net_menu.gd` — écran du réseau local : parties trouvées, création, salon.
- `scripts/puppet.gd` — double d'un joueur ou d'un soldat simulé sur une autre machine.
- `scripts/hud.gd` — visière : inertie et cassure du HUD, voile de dégâts, réticule et lunette.
- `scripts/hud_canvas.gd` — tout ce que la visière affiche, dessiné à la main (scores, drapeaux, fil, vie, munitions, annonces).
- `scripts/pause_menu.gd` — menu pause (Échap) : reprendre, recommencer, changer de mode, quitter.
- `scripts/minimap.gd` — minicarte (haut gauche) : murs, étage, rampes, alliés, ennemis repérés, drapeaux et bases
  ou sites de bombe et bombe, joueur.
- `scripts/models.gd` — modèles 3D générés : pistolet + main, robots soldats, animations.
- `scripts/corpse.gd` — corps des soldats : chute dans le sens du tir, en pivotant pour finir à plat sur le dos ou sur le ventre,
  un peu enfoncés dans le sol, bras, jambes et tête posés par terre. Un seul corps par soldat : quand il
  meurt de nouveau, le corps de sa mort précédente s'enfonce dans le sol et disparaît ;
  l'arme leur échappe des mains et tombe à plat sur le sol, à côté du corps.
- `scripts/crosshair.gd` — réticule.
- `scripts/scope.gd` — vue à travers la lunette du sniper.
- `scripts/surfaces.gd` + `shaders/surface.gdshader` — matériaux procéduraux (sans fichier de texture) :
  béton en panneaux, dalles de sol avec zones humides, tôle striée avec bandes de danger,
  métal peint riveté, caisses en bois peint.
- `scripts/sfx.gd` — effets sonores générés (tirs, couteau, impact, mort, dégâts, rechargement, manches, drapeaux,
  bips de la bombe, pose, désamorçage, explosion)
  et voix de l'annonceur (`assets/sfx/announce_*`).
