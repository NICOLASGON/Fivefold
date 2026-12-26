# Fivefold — prototype FPS Godot 4

Tout est généré en code (GDScript) : entrées, arène, caisses physiques, joueur, armes, grenades, réticule, drapeaux, bombe.
Seuls le corps des soldats (`assets/characters`), les armes et la bombe (`assets/weapons`), modélisés dans Blender, les voix de l'annonceur et quelques bruitages (`assets/sfx`), les polices du HUD (`assets/fonts`) et les certificats racines de la mise à jour (`assets/certs`) sont des fichiers ;
les crédits et licences des voix, des polices et des certificats sont dans le `CREDITS.md` de leur dossier.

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
| Windows (x86_64) | `Fivefold-…-windows.zip` | SmartScreen : « Informations complémentaires » → « Exécuter quand même » |
| macOS (Intel et Apple Silicon) | `Fivefold-…-macos.zip` | Bloqué au premier essai : Réglages Système → Confidentialité et sécurité → « Ouvrir quand même » |
| Linux (x86_64) | `Fivefold-…-linux.tar.gz` | Extraire, puis `./Fivefold.x86_64` |

Ces avertissements viennent de ce que le jeu n'est pas signé par un éditeur reconnu (macOS : signature locale, sans notarisation).

### Publier une version
La mise à jour automatique (`scripts/updater.gd`, bandeau `scripts/update_banner.gd`) lit la dernière release GitHub du dépôt. Pour qu'une version atteigne les joueurs :

1. Monter le numéro de version dans `project.godot` (`config/version`).
2. Lancer `tools/export.sh`.
3. Publier une release étiquetée `v<version>` (par exemple `v0.2.0`) qui porte les trois archives de `export/`, sans changer leurs noms :

```sh
gh release create v0.2.0 export/Fivefold-0.2.0-* --title "Fivefold 0.2.0" --notes "…"
```

Au lancement, le jeu compare l'étiquette de la release à sa propre version, nombre par nombre (`v0.10.0` est plus récente que `0.9.3`). Il ignore les brouillons et les préversions : cocher « pre-release » permet de publier une version sans la proposer aux joueurs. Si elle est plus récente, un bandeau l'annonce sous la barre de l'écran de départ. « Mettre à jour » télécharge l'archive de la plateforme, reconnue à la fin de son nom (`-macos.zip`, `-windows.zip`, `-linux.tar.gz`), contrôle sa taille et l'empreinte SHA-256 que GitHub annonce, prépare la nouvelle version à côté de l'ancienne, les échange, puis relance le jeu. L'ancienne version est effacée au lancement suivant.

- L'échange n'a lieu que sur l'écran de départ. Si tu es parti en match ou dans un salon pendant le téléchargement, la version reste prête : elle s'installe au « Redémarrer » du bandeau, de retour sur l'écran de départ, ou à la fermeture du jeu.
- Quand le jeu ne peut pas se remplacer lui-même (dossier protégé, application macOS encore à l'endroit où elle a été téléchargée, archive absente de la release), le bouton devient « Télécharger » et ouvre la page de la release dans le navigateur.
- Si les racines de certificats du système ne permettent pas de joindre GitHub (Windows n'en installe beaucoup qu'à la demande), le jeu recommence avec les siennes, `assets/certs/ca-bundle.crt` : liste de Mozilla, à renouveler de temps en temps depuis https://curl.se/docs/caextract.html.
- Depuis l'éditeur, sans affichage (`--headless`) ou avec `--no-update` (après `--`), le jeu ne vérifie rien. Pour les essais : `--update-version=0.0.1` (version installée supposée, force la vérification) et `--update-now` (lance l'installation sans attendre le clic).
- La version 0.1.0 est sortie sans ce système : ceux qui l'ont doivent télécharger la suivante à la main.

## Commandes
| Action | Clavier / souris | Manette |
|---|---|---|
| Se déplacer | ZQSD (AZERTY) / WASD (QWERTY) / flèches | Stick gauche |
| Regarder | Souris | Stick droit |
| Sauter | Espace | A / Croix |
| Marcher sans bruit (maintenir) | Maj | Stick gauche à moitié |
| S'agenouiller (maintenir) | Ctrl ou C | Clic du stick gauche |
| Tirer | Clic gauche (maintenu = rafale) | Gâchette droite |
| Recharger | R (automatique quand le chargeur est vide) | X / Carré |
| Acheter (près du départ) | B, puis les chiffres ou un clic ; Tab (RB) passe des armes à l'équipement | Croix haut, puis A |
| Prendre une arme au sol (à la place de la tienne si tu en as une) | E | B / Rond |
| Jeter l'arme principale ou la bombe, si tu l'as en main | X | Croix bas |
| Ordres aux soldats de ton équipe, puis 1 à 4 | V | Croix gauche, puis la croix |
| Messages radio à ton équipe, puis 1 à 4 | T | Croix droite, puis la croix |
| Tableau des scores (maintenir) | Tab | Select |
| Grenades (en main ; tir maintenu = dégoupillée, relâché = lancée ; la même touche passe à la suivante) | 5 ou G (touche ( en AZERTY) | LB |
| Bombe en main, quand tu la portes | 6 (touche § ou - en AZERTY) | |
| Poser la bombe (maintenir, sans bouger) | Tir avec la bombe en main, ou E | B / Rond |
| Désamorcer la bombe (maintenir, sans bouger ni tirer) | E | B / Rond |
| Lunette du sniper et du Scout (on / off) | Clic droit | Gâchette gauche |
| Couteau / Pistolet / Arme principale | 1 / 2 / 3 ou 4 (touches & é " ' en AZERTY), molette | RB (couteau), Y (arme suivante) |
| Menu pause (reprendre, réglages, recommencer, quitter) | Échap | Start |
| Plein écran / fenêtre (plein écran au démarrage) | F11 | |

### Mode observateur
Mort, tu regardes un allié en vie, jusqu'à ta réapparition ou la manche suivante.

| Action | Clavier / souris | Manette |
|---|---|---|
| Changer de vue : caméra fixe derrière lui, caméra libre, première personne | Espace | A / Croix |
| Tourner autour de lui (caméra libre) | Souris | Stick droit |
| Allié suivant / précédent | Clic gauche / clic droit | Gâchette droite / gauche |

La vue choisie est gardée d'une mort à l'autre.

## Multijoueur en réseau local
Jusqu'à 10 joueurs (5 par équipe) sur le même réseau ; des soldats IA prennent les places libres.
1. Sur un ordinateur : écran de départ → **Réseau local** → **Créer une partie**.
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
Quatre cartes au choix sur l'écran de départ (boutons « Carte », ou touche C) ; la dernière jouée
est proposée d'office, même après avoir quitté le jeu. Elles sont décrites en ASCII dans `scripts/level.gd` (`MAPS`).

### Petite arène
Environ 63 × 66 m, pour des manches plus rapides (65 m du départ sud aux sites).
Les deux zones de départ ne s'ouvrent que sur les côtés. Trois chemins courts : une ruelle à l'ouest, le milieu
autour d'un bloc central, et une halle à l'est, couverte au sud ; une passerelle à l'étage traverse les trois
au-dessus du bloc, avec une rampe à chaque bout.

### Dépôt
Environ 81 × 84 m, pensée pour le mode Bombe : 85 m du départ sud à chacun des sites, et
24 m pour les défenseurs. Trois chemins mènent au nord :
- à l'ouest, une longue ruelle à découvert qui débouche sur A ;
- au milieu, une cour d'où l'on rejoint les deux sites ; une rampe y monte à une passerelle qui redescend sur A ;
- à l'est, un tunnel couvert qui mène à B, surveillé par un perchoir au fond du site.

Deux passages relient la cour à la ruelle et au tunnel, pour changer de site en route.

### Train
Environ 81 × 84 m, comme le Dépôt : l'assaut d'un train arrêté en gare, qui barre la carte d'ouest en est. Le site A est sur
son wagon plat (ouest), le site B dans son dernier wagon couvert (est), chacun entre deux quais. 70 à 78 m du départ sud aux sites.
Les attaquants traversent la cour aux marchandises, où attendent d'autres wagons. Quatre chemins :
- à l'ouest, le long du mur et de la citerne ;
- au milieu, par la brèche entre les wagons et la locomotive ;
- à l'est, par une halle couverte ;
- par les toits : une rampe et une passerelle passent d'un wagon à l'autre et redescendent côté défenseurs.

On entre dans les wagons couverts par leurs portes, et leurs parois de tôle laissent passer les balles.

### Sirocco
Environ 87 × 87 m : une ville du désert, dans l'esprit de de_dust2. Ici A est à l'est et B à l'ouest, chacun sur une
plateforme. 85 à 90 m du départ sud aux sites. Quatre chemins :
- à l'est, une porte puis une longue rue à découvert jusqu'à A, pour les tireurs de loin ;
- au milieu, une rue qui mène à une porte devant le départ des défenseurs ;
- depuis cette rue, une rampe et une passerelle qui redescendent sur A ;
- à l'ouest, un tunnel couvert jusqu'à B, qu'un passage relie aussi au milieu.

Les défenseurs rejoignent B par une porte, et le surveillent par une fenêtre. Les battants des portes laissent passer les balles.
Cette carte a ses propres surfaces (grès, sable, bois) et sa propre lumière.

### Plans des cartes
Les cartes sont entourées de bâtiments de 8 m et sur deux niveaux, décrites en ASCII dans `scripts/level.gd` (une case = 3 m) :
`…_GROUND` pour le rez-de-chaussée, `…_UPPER` pour l'étage.
Aucune ligne de tir ne relie les deux départs, et deux joueurs qui courent l'un vers l'autre ne peuvent pas se voir avant 3 s.
- Rez-de-chaussée : `X` bâtiment (8 m), `#` mur (4 m), `.` sol, `m` bloc bas, `o` pilier, `c` pile de caisses physiques,
  `n` / `s` zone de départ nord / sud, `F` / `f` base du drapeau rouge / bleu, `A` / `B` sites de bombe.
- Chemin de fer (`scripts/train.gd`) : `=` voie, `p` quai (1 m), `M` / `C` / `O` bloc, caisses, pilier sur un quai, `^ v < >` rampe vers un quai,
  `w` / `d` wagon couvert et ses portes, `l` / `k` wagon plat et son chargement, `a` / `b` sites sur un wagon, `g` passage entre deux wagons,
  `h` citerne, `L` locomotive.
- Désert (`scripts/desert.gd`) : `D` porte dans un mur, `W` fenêtre (on tire au travers, on n'y passe pas), `1` / `2` sites A / B sur un quai.
- Étage (4 m) : `.` plancher, `#` mur à l'étage, `r` toit (on ne marche pas dessus), `t` toit de wagon (on y marche, sans garde-corps), `^ v < >` rampe qui monte vers
  le haut, le bas, la gauche ou la droite du plan. Garde-corps de 1,3 m au bord de l'étage, trop hauts pour sauter par-dessus.
- Capture du drapeau : les bleus partent du sud, les rouges du nord, et réapparaissent dans leur zone de départ.
- Bombe : les attaquants partent toujours du sud et les défenseurs du nord ; les équipes changent de côté à la mi-temps.
- Un maillage de navigation est calculé au lancement (moins d'une seconde) sur les deux niveaux.
  Il contourne les piles de caisses ; un soldat IA bloqué par une caisse déplacée la bouscule.
  La minicarte montre l'étage en plus clair, les endroits couverts plus sombres, les rampes en orange avec une flèche
  vers le haut, et un anneau blanc autour de ceux qui sont à l'étage.

## Armes
- Couteau (1), pistolet ou magnum (2), arme principale (3 ou 4) : fusil à pompe, mitraillette, AK-47, M4,
  sniper, Scout (lunette au clic droit) ou mitrailleuse. On ne prend en main que ce qu'on possède.
- Grenades (5 ou G, encore pour passer à la suivante) : explosive, flash, fumigène. Tir maintenu : tu la dégoupilles et la gardes
  en main aussi longtemps que tu veux (la mèche ne part qu'au lancer, et tu ne peux pas changer d'arme) ; ouvrir un menu
  ou la boutique remet la goupille. Tir relâché : tu la lances là où tu
  regardes (plus loin en visant haut) ; elle rebondit, roule un peu. L'explosive part au bout de 2,2 s : mortelle à 2 m,
  blessante jusqu'à 7 m, sauf derrière un mur. Elle épargne tes coéquipiers, pas toi. Après la dernière, tu reprends ton arme.
  Les soldats qui en ont acheté lancent explosives et flashs sur un ennemi à 9-30 m, ou là où ils viennent d'en voir un
  disparaître, en choisissant une trajectoire qui passe au-dessus des obstacles, et un fumigène sur le site à attaquer, sur le drapeau à prendre ou là où un ennemi vient de disparaître.
- Bombe (6) : quand tu la portes, elle se prend en main comme une arme, et un bandeau l'indique sur un site.
  Tir maintenu sur A ou B (ou E) : tu tapes le code sur son clavier, puis tu reprends ton arme une fois posée.
  Les soldats posent à genou, la bombe sur la cuisse, et tapent sur le clavier.
- Tu as le même corps de robot que les soldats, à la couleur de ton équipe : il marche, tient ton arme, s'incline
  avec ta visée, porte la bombe sur le dos, s'agenouille pour la poser, et tombe en laissant un corps quand tu meurs.
  Ta caméra n'en voit que l'ombre au sol.
- À genou (Ctrl ou C maintenu) : yeux à 1,05 m au lieu de 1,6 m, silhouette plus basse (tu te caches derrière les
  caisses et les murets), deux fois plus lent, dispersion des tirs réduite de 40 %, pas de saut. Tu ne te relèves
  que s'il y a la place au-dessus de toi. Poser ou désamorcer la bombe se fait toujours à genou.
  Sur Mac, Ctrl + clic droit tire aussi (le système ne le distingue pas de Ctrl + clic gauche) : pour ouvrir la
  lunette du sniper à genou, utilise C.
- Les soldats tiennent leur arme contre le buste : main droite sur la poignée, main gauche sous le canon,
  et l'arme suit le buste quand ils marchent.

## Argent et achats (`scripts/economy.gd`, `scripts/shop.gd`)
Comme dans Counter-Strike 1.6 : tout le monde commence avec le couteau, le pistolet et 800 $. Le reste s'achète.

| Article | Prix | |
|---|---|---|
| Magnum | 650 $ | Remplace le pistolet |
| Fusil à pompe | 1 700 $ | Une seule arme principale à la fois : |
| Mitraillette | 1 500 $ | en acheter une autre fait tomber l'ancienne au sol |
| AK-47 | 2 500 $ | |
| M4 | 3 100 $ | |
| Sniper | 4 750 $ | |
| Scout | 2 750 $ | |
| Mitrailleuse | 5 750 $ | |
| Gilet | 650 $ | 100 points, s'use en encaissant |
| Gilet et casque | 1 000 $ | 350 $ si ton gilet est intact |
| Kit de désamorçage | 200 $ | Défenseurs, mode Bombe |
| Grenade | 300 $ | Deux au maximum |
| Flash | 200 $ | Deux au maximum |
| Fumigène | 300 $ | Un au maximum |
| Munitions | 200 $ | Réserves du pistolet et de l'arme principale au maximum |

- La boutique (B) s'ouvre dans la zone de départ de ton équipe, pendant le gel puis 30 s, et pendant 30 s après
  chaque réapparition. Le jeu continue derrière. Elle se ferme seule quand tu ne peux plus acheter.
- Gilet : il arrête une part des dégâts qui dépend de l'arme (`pierce` dans `scripts/player.gd` : 15 à 50 %, rien contre
  le sniper) et perd un point pour deux arrêtés. Casque : tant qu'il reste du gilet, une balle à la tête fait quatre fois
  ses dégâts au lieu de tuer ; on survit au pistolet, à la mitraillette et au M4, pas aux autres armes à balles puissantes
  (AK-47, magnum, mitrailleuse, Scout, sniper).
- Souffle d'une grenade explosive : à moins de 12 m (à fond jusqu'à 3 m, bien moins derrière un mur), tes oreilles sifflent, les autres sons
  sont étouffés, la vue tangue, se dédouble et se brouille, et ta visée dérive, pendant 6 s au plus. Tes coéquipiers et toi le subissez aussi, même sans dégâts.
  Les soldats IA étourdis réagissent plus tard, tirent moins juste et n'entendent plus les pas ; tout près, ils titubent un instant.
- Flash : aveugle autant les alliés que les ennemis (et toi) s'ils la voient éclater, jusqu'à 26 m ; un mur, de la fumée ou tourner le dos protègent.
  Les soldats IA aveuglés titubent sans tirer ; ils évitent d'en lancer une sous les yeux d'un allié, et détournent le regard de la leur. Fumigène (`scripts/smoke.gd`) : un nuage de 7 m de rayon et 5 m de haut pendant 15 s ;
  personne ne voit au travers, soldats IA compris, mais les balles passent.
- Survivre à une manche conserve armes, gilet, kit, grenades et munitions restantes. Mourir fait tout perdre, sauf l'argent.
- Armes au sol (`scripts/ground_weapon.gd`) : un mort lâche son arme principale, entourée d'un anneau ambre,
  avec les munitions qui restaient. Sans arme principale, il suffit de marcher dessus (les soldats IA le font aussi) ;
  sinon E (B à la manette) échange avec la tienne. Elles disparaissent à la manche suivante, et les plus anciennes
  au-delà de 20. Pistolets, magnums et grenades ne se ramassent pas.
- X (croix bas) jette ton arme principale 2 m devant toi, avec ses munitions, pour un coéquipier : un soldat IA sans
  arme principale la prend en passant dessus. Tu ne la reprends pas toi-même sans t'être écarté, sauf avec E.
  Avec la bombe en main, X la jette de la même façon à un autre attaquant.
- Gains : élimination 300 $, bombe posée ou désamorcée ou drapeau capturé 300 $, manche gagnée 3 250 $
  (3 500 $ si la bombe explose). Manche perdue : 1 400 $, plus 500 $ par défaite de suite, jusqu'à 3 400 $ ;
  800 $ de plus aux attaquants s'ils avaient posé la bombe. Tuer un coéquipier coûte 300 $. Maximum : 16 000 $.
- Les soldats IA ont leur propre argent et achètent aussi : tout le monde est au pistolet à la première manche.
- En réseau, l'hôte tient les comptes et valide les achats.

## Gameplay — 5 contre 5 par manches, deux modes
- Écran de départ (`scripts/main_menu.gd`) : le mode (**Capture du drapeau** ou **Bombe**) et la carte, puis « Lancer la partie ».
  Le dernier choix est gardé : Entrée suffit pour rejouer. Au-dessus, la carte choisie en maquette, avec ses objectifs,
  entre un soldat bleu et un soldat rouge.
  Tout se fait à la souris, au clavier (flèches, Entrée, Échap, Page préc. / suiv., 1 et 2 pour le mode, C pour la carte)
  ou à la manette (croix, A, B, LB et RB).
- Menu pause : le score, les règles du mode, les réglages et les commandes. « Recommencer », « Retour au menu » et
  « Quitter le jeu » demandent confirmation. La fin d'un match ramène à l'écran de départ.
- Réglages (`user://settings.cfg`, appliqués aussitôt) : sensibilité de la souris et du stick, axe vertical inversé,
  qualité graphique, champ de vision (70 à 110°), plein écran, volume général et volume de l'annonceur.
- Qualité graphique (`scripts/graphics.gd`) : **Basse** (image 3D en 720 lignes au plus, ombres simples, sans relief ni effets),
  **Moyenne** (1080 lignes au plus, ombres et halos, sans éclairage indirect ni reflets) ou **Haute** (tout). Au premier lancement,
  le jeu choisit selon la carte graphique. Les textes gardent toujours la pleine résolution, et la fumée cache autant partout.
- Toi + 4 alliés IA (bleus, au sud) contre 5 ennemis IA (rouges, au nord).
- Manche : 6 s de gel au départ (personne ne bouge ni ne tire), puis 2 min maximum.

### Capture du drapeau
- Une équipe gagne la manche en rapportant le drapeau adverse sur sa propre base.
- Réapparition après 5 s : un mort (toi ou un soldat) revient dans une des deux pièces d'angle
  de son camp, loin des adversaires si possible, avec toute sa vie, le pistolet et de quoi acheter s'il lui reste de l'argent. En attendant, tu regardes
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
  personne ne survit à moins de 7 m, et elle blesse jusqu'à 15 m. Un défenseur la désamorce en restant 10 s à côté (E maintenu), 5 s avec un kit.
- Pas de réapparition pendant la manche : un mort regarde ses alliés jusqu'à la manche suivante (voir Mode observateur).
- Les attaquants gagnent si la bombe explose ou si tous les défenseurs sont morts ; les défenseurs gagnent s'ils la
  désamorcent, si tous les attaquants meurent avant qu'elle soit posée (après, il faut encore la désamorcer),
  ou si le temps s'écoule sans qu'elle soit posée.
- Les attaquants voient sur la minicarte où est la bombe ; les défenseurs seulement une fois posée. Au sol ou posée, une icône
  flotte au-dessus de la bombe, cachée par les murs comme les lettres des sites.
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
- Ordres (V, puis 1 à 4) aux soldats IA de ton équipe :
  - « Suivez-moi » : ils restent près de toi. Si l'un d'eux a la bombe, mène-le sur un site et il la pose ;
  - « Tenez cet endroit » : ils gardent le lieu que tu regardes (jusqu'à 80 m, un anneau ambre le montre), tournés vers l'extérieur ;
  - « Prenez le drapeau », « Attaquez » ou « Défendez les sites », selon le mode et le camp : tous sur l'objectif ;
  - « Reprenez vos rôles » : chacun revient à son rôle habituel.

  Un ordre vaut jusqu'à la fin de la manche ou jusqu'à la pose de la bombe, même pour ceux qui réapparaissent. Sous les deux premiers,
  ils ne poursuivent personne à plus de 12 m. Rapporter un drapeau et ramasser une bombe proche passent avant.
  En réseau, le dernier ordre donné dans l'équipe l'emporte.
- Radio (T, puis 1 à 4), entendue par ton équipe seulement, en bas à gauche de l'écran :
  - « Ennemi repéré » signale le lieu que tu regardes : les soldats IA à moins de 20 m vont voir ;
  - « Besoin de renfort » : ceux à moins de 35 m te rejoignent, sauf s'ils se battent ou ont un objectif en main ;
  - « Zone dégagée » et « Bien joué » s'adressent surtout aux autres joueurs.

  Les soldats IA parlent aussi : ennemi repéré, demande de couverture (blessés avec la bombe ou le drapeau, pose,
  désamorçage, drapeau pris), et « Bien reçu » à tes ordres. Le lieu s'affiche quelques secondes sur la minicarte.
  Chaque message est crié en anglais (« Cover me! », « Call for backup! »…), avec le son d'un poste de radio (volume « Voix » des réglages). Deux voix, une d'homme et une de femme,
  plus ou moins graves : chaque place de l'équipe garde la sienne. Un seul message à la fois, les autres attendent leur tour.
  Un soldat IA ne répète pas ce qu'un coéquipier (ou toi) a dit il y a moins de 15 s.
- Tableau des scores (Tab maintenu, et à la fin du match) : éliminations et morts de chacun depuis le début du match,
  nombre de joueurs en vie, qui est mort (ligne sombre, crâne, nom barré, étiquette « MORT » ; point vert pour les vivants), et qui porte le drapeau ou la bombe.
- Le premier à 5 manches gagne le match ; retour à l'écran de départ après 8 s.
  Matchs joués / gagnés sauvegardés dans `user://scores.cfg` (section `matches`).
- Tir ami activé : on peut blesser et tuer ses coéquipiers (signalé « tir allié » dans le fil des éliminations,
  un teamkill retire une élimination au joueur). Les IA ne tirent pas quand un allié est dans leur ligne de tir.
- Soldats IA (`scripts/soldier.gd`) : armes selon leur argent ; avec un fusil à pompe, ils cherchent le contact.
  Se déplacent sur la navigation, repèrent un adversaire en ligne de vue (champ de vision ~130°),
  réagissent après un court délai, tirent en rafales avec une imprécision qui grandit avec la distance,
  rechargent, poursuivent la dernière position vue et se retournent quand on leur tire dessus.
  Rôles en capture du drapeau (ceux du mode Bombe sont décrits plus haut) : chez les bleus, deux alliés t'escortent, un attaque le drapeau rouge, un défend le drapeau bleu ;
  chez les rouges, deux attaquent, un défend, deux patrouillent. Un porteur de drapeau court vers sa base
  en tirant, un attaquant avance vers le drapeau adverse sans s'arrêter pour se battre ; quand leur drapeau est pris ou au sol, les soldats (sauf les attaquants éloignés) courent le récupérer ;
  les attaquants couvrent un coéquipier porteur.
- 100 points de vie pour tout le monde. Tir à la tête : mortel sans casque. Ventre : dégâts × 1,25. Jambes : × 0,75,
  mais le gilet ne les protège pas (`ZONE_DAMAGE` dans `scripts/economy.gd`). Un plomb ou une explosion
  ne compte jamais comme un tir à la tête.
- Tirs à travers les obstacles (`through` et `after` dans `scripts/player.gd`) : l'AK-47, le M4, le magnum, le Scout et la mitrailleuse traversent une caisse
  ou un garde-corps, le sniper deux caisses, la mitraillette seulement un garde-corps ; le pistolet et le fusil à pompe rien.
  La balle y perd de 20 à 60 % de sa force à chaque fois, et ne tue plus d'office à la tête. Les murs et les blocs arrêtent tout.
- Vitesse selon l'arme en main, soldats IA compris (`pace`) : fusil à pompe et M4 92 %, AK-47 88 %, sniper 84 %, mitrailleuse 76 %,
  les autres 100 %, Scout compris.
- Précision : bien viser demande de s'arrêter. Courir ou sauter ouvre beaucoup le tir, marcher un peu, un genou à terre
  le resserre. Chaque balle d'une rafale ajoute de la dispersion et tire la visée vers le haut, puis de gauche à droite,
  toujours de la même façon ; tout revient en place après la rafale. Le réticule s'ouvre jusqu'où la balle peut aller.
- Vitesse des balles (`speed`) : de 380 m/s au pistolet à 900 m/s au sniper, soit moins d'un dixième de seconde
  environ pour 40 m : on vise la cible, sans anticiper. Un trait lumineux montre leur passage. Les soldats IA visent
  un peu en retard quelqu'un qui bouge (`TRAIL` dans `scripts/soldier.gd`), d'autant plus qu'il est loin.
- Impacts (`scripts/impacts.gd`) : une balle laisse un trou, avec de la poussière sur le béton, des étincelles sur le
  métal et les robots, des éclats sur les caisses, et un bruit propre à chaque matière. 160 trous au plus, effacés à
  chaque manche. Une balle qui passe à moins de 2,5 m de toi siffle.
- Niveau des soldats IA (`scripts/skills.gd`) : facile, normal, difficile ou expert, au choix sur l'écran de départ ou
  par l'hôte dans le salon. Il change leur précision, leur temps de réaction, leur cadence, leurs tirs à la tête et leurs
  grenades. Il vaut pour ceux qui affrontent un joueur : seul contre l'IA, tes alliés restent au niveau normal.
- Bruits de pas (`scripts/footsteps.gd`) : courir et retomber d'un saut s'entendent jusqu'à 26 m, et un soldat IA
  adverse à moins de 13 m se tourne vers le bruit. Marcher (Maj) ou s'agenouiller est silencieux.
- Armes du joueur :
  - Couteau : 55 dégâts à 2,3 m.
  - Pistolet : 25 dégâts, chargeur 12, réserve 48.
  - Magnum : 50 dégâts, chargeur 7, réserve 21, ~3 balles/s, recul marqué.
  - Fusil à pompe : 8 plombs de 14 dégâts en cône, chargeur 8, réserve 16. Un plomb à la tête ne tue pas d'office.
  - AK-47 : 34 dégâts, 10 balles/s, chargeur 30, réserve 60, fort recul.
  - M4 : 26 dégâts, 11 balles/s, chargeur 30, réserve 60, plus précis et recul léger.
  - Mitraillette : 15 dégâts, ~13 balles/s, chargeur 30, réserve 90, légère dispersion.
  - Mitrailleuse : 32 dégâts, ~12 balles/s, chargeur 100, réserve 100, rechargement 4,7 s, imprécise debout en rafale.
  - Scout : 75 dégâts (jamais mortel d'une balle dans le corps à pleine vie), chargeur 10, réserve 20, même lunette que le sniper.
  - Sniper : 100 dégâts, chargeur 5, réserve 10. Lunette x5 : un clic droit l'ouvre, un second la ferme.
    Après chaque tir, il faut manœuvrer la culasse : tu sors de la lunette environ une seconde, puis elle se rouvre
    toute seule (sauf si tu fais un clic droit entre-temps). Le Scout garde l'œil dans la lunette.
    Sans la lunette : pas de viseur et tir imprécis.
- HUD en visière (`scripts/hud.gd`, `scripts/hud_canvas.gd`) : l'affichage est dessiné directement à l'écran,
  net au pixel, avec une inertie quand tu tournes la tête ou sautes (par pixels entiers), et des panneaux
  qui sautent un instant de côté quand tu es touché (plus un voile rouge sur les bords,
  qui pulse quand il te reste 30 % de vie ou moins). Le réticule et la lunette restent plats.
  - haut centre : scores des deux camps autour du chrono, éliminations de la manche, état des deux drapeaux
    (encadré quand un drapeau est porté ou au sol, rouge clignotant quand le tien est volé) ;
  - haut droite : fil des éliminations (avec l'arme, et un réticule pour un tir à la tête) et des drapeaux (tes lignes ont un bord clair) ;
  - bas gauche : argent (ce que tu viens de gagner ou de perdre s'affiche à côté, et la touche pour acheter), vie (chiffre au pochoir, jauge de 20 segments, la vie perdue reste blanche un instant), éliminations ;
  - sous le réticule : le nom du joueur visé (jusqu'à 52 m, ni à travers un mur ou un fumigène, ni ébloui), avec la vie d'un allié mais pas celle d'un ennemi ; il reste 2 s ;
  - bas droite : armes et touches, chargeur (un trait par balle), réserve, progression du rechargement ;
  - bas centre : ce qu'il faut faire du drapeau que tu portes ;
  - haut centre, au-dessus du réticule : annonces (manche, décompte, prise et vol de drapeau, mort, fin de manche) ;
  - haut gauche :
  minicarte avec tes alliés et les ennemis repérés par ton équipe.
- Sons : synthétisés en code au démarrage (`scripts/sfx.gd`, autoload `Sfx`), sauf les pas, la pose et le désamorçage de la bombe et les fins de manche, enregistrés (`assets/sfx`), sons spatialisés pour les tirs des soldats.
- Annonceur (mêmes voix que le projet `moba`, plus « Headshot ») : « Double Kill », « Triple Kill »,
  « Unstoppable », « Rampage » quand tu enchaînes les éliminations à moins de 10 s d'écart sans mourir
  (ta mort remet le compteur à zéro) ; sinon
  « First Blood » pour la première élimination de la manche, « Headshot » pour un tir à la tête,
  ou « Elimination ». « You Died » à ta mort. « Victory » quand ton équipe gagne une manche ou le match, « Mission Failed » quand elle perd. Les tirs alliés ne comptent pas.

## Structure
- `main.tscn` + `scripts/main.gd` — scène principale, input map, lumière, caisses, déroulement des manches, réapparitions, spectateur.
- `scripts/player.gd` — contrôleur FPS et armes (`WEAPONS` : dégâts, cadence, chargeur, recul).
- `scripts/skills.gd` — niveaux de difficulté des soldats IA.
- `scripts/projectile.gd` — projectile (raycast par frame, pousse les RigidBody3D, trait lumineux).
- `scripts/impacts.gd` — trous, poussière, étincelles, éclats et bruits là où les balles arrivent.
- `scripts/level.gd` — carte sur deux niveaux (murs, étage, rampes, garde-corps, blocs, éclairage), navigation, points d'apparition.
- `scripts/train.gd` — voies, quais, wagons et locomotive de la carte Train.
- `scripts/soldier.gd` — soldat IA des deux équipes (perception, déplacements, tir, rôles autour des drapeaux).
- `scripts/flag.gd` — drapeau d'une équipe (prise, port, perte, retour, capture) et sa base.
- `scripts/bomb.gd` — bombe (port, perte, ramassage, pose, minuterie, désamorçage, explosion) et les deux sites A et B.
- `scripts/footsteps.gd` — bruits de pas, et qui les entend.
- `scripts/economy.gd` — prix, gains, achats des soldats IA.
- `scripts/ground_weapon.gd` — arme principale au sol, à ramasser.
- `scripts/shop.gd` — boutique (touche B).
- `scripts/grenade.gd` — grenade lancée (rebonds, roulement freiné) : explosive, flash ou fumigène.
- `scripts/smoke.gd` — nuage du fumigène, et ce qu'il cache.
- `shaders/smoke.gdshader` — aspect du nuage : fumée en volume, éclairée par le soleil.
- `scripts/explosion.gd` — dégâts de souffle, partagés par la bombe et les grenades, et éclat de la flash.
- `scripts/fireball.gd` — aspect des explosions (réglages `GRENADE` et `BOMB`) : boule de feu qui refroidit en fumée
  (`shaders/explosion.gdshader`), onde de choc (`shaders/shockwave.gdshader`), braises, débris, poussière, trace de brûlure,
  secousse de la caméra (elle ne déplace pas la visée).
- `scripts/main_menu.gd` — écran de départ : mode, carte, accès au réseau, aux réglages et aux commandes ; devient le salon en réseau.
- `scripts/menu_shell.gd` — cadre commun de l'écran de départ et du menu pause : barre de navigation en haut, page, bandeau
  d'actions en bas (il pose aussi les questions de confirmation), aide des touches.
- `scripts/menu_kit.gd` — thème des menus (couleurs, polices, états) et éléments réutilisables.
- `scripts/graphics.gd` — les trois niveaux de qualité graphique et ce que chacun active.
- `scripts/settings_page.gd`, `scripts/controls_page.gd` — pages des réglages et des commandes.
- `scripts/menu_stage.gd` — décor de l'écran de départ et du salon : maquette de la carte (tirée des plans de `level.gd`) et soldats.
- `scripts/level_model.gd` — la vraie carte, à regarder seulement : caisses, soleil du match, sans navigation.
- `scripts/map_pictures.gd` — photos des cartes vues de haut, prises à l'ouverture du menu pour les boutons de choix.
- `shaders/frosted.gdshader` — le jeu, flou et assombri, derrière le menu pause, la boutique et le bandeau des menus.
- `scripts/settings.gd` — préférences du joueur (autoload `Settings`).
- `scripts/updater.gd` — mise à jour depuis les releases GitHub (autoload `Updater`) : vérification, téléchargement, contrôle,
  échange des versions et relance.
- `scripts/update_banner.gd` — bandeau de l'écran de départ qui annonce une nouvelle version et suit son installation.
- `scripts/net.gd` — réseau local (autoload `Net`) : connexion, recherche des parties, salon, messages entre machines.
  Augmenter `VERSION` quand les messages ou les cartes changent.
- `scripts/net_page.gd` — page du réseau local : parties trouvées, création, adresse.
- `scripts/lobby_page.gd` — page du salon : équipes, mode et carte choisis par l'hôte.
- `scripts/puppet.gd` — double d'un joueur ou d'un soldat simulé sur une autre machine.
- `scripts/hud.gd` — visière : inertie et cassure du HUD, voile de dégâts, réticule et lunette.
- `scripts/hud_canvas.gd` — tout ce que la visière affiche, dessiné à la main (scores, drapeaux, fil, vie, munitions, annonces).
- `scripts/pause_menu.gd` — menu pause (Échap) : score, règles, réglages, recommencer, quitter.
- `scripts/minimap.gd` — minicarte (haut gauche) : murs, étage, rampes, alliés, ennemis repérés, drapeaux et bases
  ou sites de bombe et bombe, joueur.
- `scripts/models.gd` — modèles 3D : assemblage des armes et des mains, prises en main, équipement de la boutique.
- `scripts/weapon_body.gd` — armes, grenades et bombe : maillages et textures Blender (`assets/weapons`), couleurs des lumières.
- `tools/weapons/` — script Blender qui modélise les armes et la bombe, cuit leurs textures et les exporte, en trois lots (`guns`, `gear`, `support`) :
  `blender --background --factory-startup --python tools/weapons/build_arsenal.py -- guns`.
- `scripts/gait.gd` — démarche des soldats : pas chassés, course, recul, marche accroupie, saut (chaque pied vise un point au sol).
- `scripts/soldier_body.gd` — corps des soldats : maillages et textures Blender (`assets/characters`) posés sur les pivots animés.
- `tools/voices/build_radio.py` — fabrique les voix de la radio (`assets/sfx/radio`) à partir du « Voiceover Pack » de Kenney.
- `tools/characters/` — source Blender du soldat (`soldier.blend`) et script qui le modélise, cuit ses textures et l'exporte :
  `blender --background --factory-startup --python tools/characters/build_soldier.py` (réécrit aussi `soldier.blend`).
- `scripts/corpse.gd` — corps des soldats : chute dans le sens du tir, en pivotant pour finir à plat sur le dos ou sur le ventre,
  un peu enfoncés dans le sol, bras, jambes et tête posés par terre. Un seul corps par soldat : quand il
  meurt de nouveau, le corps de sa mort précédente s'enfonce dans le sol et disparaît ;
  l'arme leur échappe des mains et tombe à plat sur le sol, à côté du corps.
- `scripts/weapon_icons.gd` — silhouettes des armes pour le fil des éliminations.
- `scripts/crosshair.gd` — réticule.
- `scripts/scope.gd` — vue à travers la lunette du sniper et du Scout.
- `scripts/surfaces.gd` + `shaders/surface.gdshader` — matériaux procéduraux (sans fichier de texture) :
  béton en panneaux, dalles de sol avec zones humides, tôle striée avec bandes de danger,
  métal peint riveté, caisses en bois peint.
- `scripts/sfx.gd` — effets sonores générés (tirs, couteau, impact, mort, dégâts, rechargement, manches, drapeaux,
  bips de la bombe, pose, désamorçage, explosion)
  et enregistrements de `assets/sfx` (pas, bombe, fins de manche, voix de l'annonceur).
