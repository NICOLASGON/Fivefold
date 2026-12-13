# Voix de l'annonceur

Tous les autres sons du jeu sont synthétisés en code (`scripts/sfx.gd`). Seules les voix
`announce_*` sont des fichiers, repris du projet `moba` (sauf « Headshot », pris dans le même pack).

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

« You Died » (`announce_you_died_1.ogg`, joué à la mort du joueur) vient d'un autre pack du même
auteur, **DRAGON - Announcer Audio Pack**, de **VoiceBosch** (SoundBiter), lui aussi sous licence
**CC-BY-SA 4.0** : https://opengameart.org/node/162713. Il a été traité de la même façon.
