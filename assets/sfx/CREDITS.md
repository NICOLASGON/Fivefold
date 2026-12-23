# Voix de l'annonceur

Les autres sons du jeu sont synthétisés en code (`scripts/sfx.gd`), sauf les bruitages décrits
plus bas. Les voix `announce_*` sont reprises du projet `moba` (sauf « Headshot », pris dans le même pack).

Elles viennent de **WARLORD - Video Game Announcer**, de **VoiceBosch** (SoundBiter),
publié sous licence **CC-BY-SA 4.0** (https://creativecommons.org/licenses/by-sa/4.0/) :
https://opengameart.org/content/warlord-video-game-announcer

Le crédit « VoiceBosch » est obligatoire. Les fichiers ont été convertis en Ogg Vorbis (WAV pour
« Headshot »), débarrassés du silence de tête et de queue et ramenés au même volume. Ces versions modifiées restent sous
CC-BY-SA 4.0.

| Fichier | Réplique d'origine | Jouée quand |
|---|---|---|
| `announce_first_blood_1.ogg` | First Blood | tu fais la première élimination de la manche |
| `announce_headshot_1.wav` | Headshot | tu élimines un ennemi d'un tir à la tête |
| `announce_elimination_1.ogg` | Elimination | tu élimines un ennemi |
| `announce_double_1.ogg` | Double Kill | 2 éliminations à moins de 10 s d'écart, sans mourir entre les deux |
| `announce_triple_1.ogg` | Triple Kill | 3 éliminations enchaînées |
| `announce_quadra_1.ogg` | Unstoppable | 4 éliminations enchaînées |
| `announce_penta_1.ogg` | Rampage | 5 éliminations enchaînées |
| `announce_defeat_1.ogg` | Mission Failed | ton équipe perd une manche ou le match |

« You Died » (`announce_you_died_1.ogg`, joué à la mort du joueur) vient d'un autre pack du même
auteur, **DRAGON - Announcer Audio Pack**, de **VoiceBosch** (SoundBiter), lui aussi sous licence
**CC-BY-SA 4.0** : https://opengameart.org/node/162713. Il a été traité de la même façon.

« Victory » (`announce_victory_1.ogg`, joué quand ton équipe gagne une manche ou le match) vient d'un troisième pack
du même auteur, **GRENADIER - Video Game Announcer**, de **VoiceBosch** (SoundBiter), sous licence **CC-BY-SA 4.0** :
https://opengameart.org/content/grenadier-video-game-announcer. Il a été traité de la même façon.

# Bruitages

Tous ont été convertis en WAV mono, coupés et ramenés à un volume voisin.

| Fichiers | Son | Origine | Licence |
|---|---|---|---|
| `step_1` à `step_9` | pas de bottes sur du béton | **swuing**, https://www.freesound.org/people/swuing/sounds/38873/, découpé par **congusbongus** : https://opengameart.org/content/footsteps-on-different-surfaces | **CC-BY 3.0** (https://creativecommons.org/licenses/by/3.0/), crédit obligatoire |
| `bomb_arm_1`, `bomb_arm_2` | touche du clavier de la bombe (bip et clic mélangés) | **bart**, https://opengameart.org/content/interface-beeps, et **rubberduck**, https://opengameart.org/content/100-cc0-sfx-2 | CC0 |
| `bomb_defuse_1` à `bomb_defuse_3` | outils, pendant le désamorçage | **qubodup**, https://opengameart.org/content/7-mechanical-clicks-and-buzzes | CC0 |
| `bomb_defuse_4`, `bomb_defuse_5` | outils, pendant le désamorçage | **BMacZero**, https://opengameart.org/content/mechanical-sounds | CC0 |

# Voix de la radio

Les messages radio en anglais (`radio/*.ogg`) viennent du **Voiceover Pack** de **Kenney** (www.kenney.nl),
voix d'homme et de femme, sous licence **CC0** : https://opengameart.org/content/voiceover-pack-40-lines

| Message | Réplique |
|---|---|
| `enemy` | Target engaged! |
| `help` | Call for backup! |
| `clear` | Target destroyed! |
| `nice` | Congratulations! |
| `cover`, `flag` | Cover me! |
| `planting`, `defusing` | Watch my back! |
| `roger` | Go, go, go! |

`tools/voices/build_radio.py` les fabrique : la réplique, puis le son d'un poste de radio (bande étroite,
compression, légère saturation, souffle et grésillements).
