extends Node3D
## Builds the whole game in code (input map, lighting, level, crates, HUD) and
## runs a 5v5 match: you and 4 AI allies (blue) against 5 AI enemies (red),
## in the mode picked on the start screen:
## - capture the flag: the dead come back on their own side after
##   respawn_delay, and a team wins the round by bringing the other team's flag
##   back to its own base (out of time: the team with more eliminations);
## - bomb: one team, starting at the south end, plants the bomb on site A or B
##   (at the north end, where the other team starts and defends them);
##   the other defends them; nobody comes back during a round. The attackers
##   win when it goes off or when every defender is dead; the defenders when
##   they defuse it, when every attacker is dead before it is planted, or when
##   time runs out before it is planted. The teams swap ends after
##   HALF_ROUNDS rounds.
## The first team to win WIN_ROUNDS rounds wins the match.

const PlayerScript := preload("res://scripts/player.gd")
const SoldierScript := preload("res://scripts/soldier.gd")
const HudScript := preload("res://scripts/hud.gd")
const LevelScript := preload("res://scripts/level.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const PauseMenuScript := preload("res://scripts/pause_menu.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const Models := preload("res://scripts/models.gd")
const FlagScript := preload("res://scripts/flag.gd")
const BombScript := preload("res://scripts/bomb.gd")
const ModeMenuScript := preload("res://scripts/mode_menu.gd")

enum Phase { FREEZE, LIVE, ROUND_END, MATCH_END, MENU }

const TEAM_SIZE := 5
const WIN_ROUNDS := 5
const BLUE_COLOR := Color(0.2, 0.45, 0.95)
const RED_COLOR := Color(0.85, 0.15, 0.15)
const SAVE_PATH := "user://scores.cfg"
## What each AI soldier does about the flags. The first two blue soldiers escort you.
const BLUE_ROLES := ["roam", "roam", "attack", "defend"]
const RED_ROLES := ["attack", "attack", "defend", "roam", "roam"]
## Announcer: your eliminations less than STREAK_WINDOW seconds apart build a
## streak, until you die.
const STREAK_WINDOW := 10.0
const STREAK_VOICES := ["announce_elimination", "announce_double", "announce_triple",
	"announce_quadra", "announce_penta"]
## Each team starts a round in the start area of its end of the map (in bomb
## mode the attackers at the south end, the defenders at the north end, by the
## sites). In capture the flag the dead come back there too, away from
## opponents if possible.
const SPAWN_SAFE_DISTANCE := 15.0
## Bomb mode: jobs of the soldiers of each team, in order (see soldier.gd).
const ATTACK_JOBS := ["pack", "flank", "pack", "hunt", "pack"]
const DEFEND_JOBS := ["anchor", "anchor", "ambush", "ambush", "hunt"]
## Bomb mode: the blue team attacks for this many rounds, then defends.
const HALF_ROUNDS := 4
const TEAM_NAMES := ["bleus", "rouges"]

## "ctf" (capture the flag) or "bomb". Empty: the start screen asks.
@export var mode := ""
@export var spawn_crates := true
@export var freeze_time := 4.0
@export var round_time := 120.0
@export var round_end_time := 4.0
## Seconds between a death and the return to the fight (0: at once). While
## waiting, you watch your allies.
@export var respawn_delay := 5.0
## Turned off by automated tests so they don't touch the saved statistics.
@export var save_records := true

var _player: CharacterBody3D
var _level: Node3D
var _pause_menu: CanvasLayer
var _hud: CanvasLayer
var _spectator: Camera3D
var _spectated: Node3D
var _phase := Phase.FREEZE
var _timer := 0.0
var _round := 0
var _score := [0, 0]  # rounds won: blue, red
var _kills := 0
var _last_health := 0
var _sight_check := 0.0
var _countdown_shown := -1
var _flags: Array[Node3D] = []  # index = team
var _streak := 0
var _last_kill_time := -100.0
var _round_deaths := 0
var _round_kills := [0, 0]  # eliminations in this round: blue, red
## Bodies of each team (index = team), shared with its members: sight lines go through teammates.
var _team_rids: Array = [[], []]
## Combatants waiting to come back: {left, team, player} or {left, team, name, role, escort}.
var _respawns: Array[Dictionary] = []
var _bomb: Node3D
var _minimap: Control
var _menu: CanvasLayer
var _menu_angle := 0.0

## Mode for the next load of the scene ("Recommencer" keeps the mode, without the start screen).
static var _next_mode := ""


func _ready() -> void:
	_setup_input()
	_setup_environment()
	Models.warm_up()  # sculpt the soldier model once now, not on the first spawn
	_level = LevelScript.new()
	add_child(_level)
	_spawn_hud()
	_spawn_player()
	_spawn_crates()
	_spectator = Camera3D.new()
	_spectator.fov = 80.0
	_spectator.cull_mask &= ~PlayerScript.Models.VIEW_LAYER
	add_child(_spectator)
	_minimap = MinimapScript.new()
	_minimap.level = _level
	_minimap.player = _player
	_hud.attach(_minimap)
	_hud.track(_player)
	_pause_menu = PauseMenuScript.new()
	_pause_menu.restart_requested.connect(_restart)
	_pause_menu.mode_change_requested.connect(_change_mode)
	_pause_menu.quit_requested.connect(_quit)
	add_child(_pause_menu)
	if mode == "" and _next_mode != "":
		mode = _next_mode
	_next_mode = ""
	if mode == "":
		_show_mode_menu()
	else:
		_begin(mode)


## Start screen: the arena seen from above, slowly turning, behind the choice of mode.
func _show_mode_menu() -> void:
	_phase = Phase.MENU
	_hud.visible = false
	_player.frozen = true
	_player.set_process_unhandled_input(false)
	_pause_menu.enabled = false
	_spectator.current = true
	_menu = ModeMenuScript.new()
	_menu.chosen.connect(_begin)
	_menu.quit_requested.connect(_quit)
	add_child(_menu)


func _begin(chosen_mode: String) -> void:
	if _bomb != null or not _flags.is_empty():
		return  # already started (a second click or key press on the start screen)
	mode = chosen_mode
	if _menu:
		_menu.queue_free()
		_menu = null
	_hud.visible = true
	_player.set_process_unhandled_input(true)
	_pause_menu.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if mode == "bomb":
		_spawn_bomb()
		_minimap.bomb = _bomb
	else:
		_spawn_flags()
		_minimap.flags = _flags
	_hud.set_round_score(0, 0)
	_start_round()


func _process(delta: float) -> void:
	_timer -= delta
	match _phase:
		Phase.MENU:
			_menu_angle += delta * 0.06
			_spectator.global_position = Vector3(cos(_menu_angle) * 50.0, 74.0, sin(_menu_angle) * 50.0)
			_spectator.look_at(Vector3(0, -4, 0))
			return
		Phase.FREEZE:
			var left := ceili(_timer)
			if left != _countdown_shown and left > 0:
				_countdown_shown = left
				_hud.show_countdown(_round, left, _round_goal())
			_hud.set_clock(round_time)
			if _timer <= 0.0:
				_go_live()
		Phase.LIVE:
			_mark_seen_by_player(delta)
			if _bomb:
				var planted: bool = _bomb.state == BombScript.State.PLANTED
				_hud.set_clock(_bomb.fuse_left if planted else _timer, planted)
				if _timer <= 0.0 and not planted and _bomb.state != BombScript.State.DEFUSED:
					_end_round(1 - _bomb.attackers, "Temps écoulé : la bombe n'a pas été posée")
			else:
				_hud.set_clock(_timer)
				_update_respawns(delta)
				if _timer <= 0.0:
					_end_round(_timeout_winner(), "Temps écoulé")
		Phase.ROUND_END:
			if _timer <= 0.0:
				_start_round()
		Phase.MATCH_END:
			if _timer <= 0.0:
				# This scene leaves the tree right away: nothing more to update.
				get_tree().reload_current_scene()
				return
	if _bomb:
		_update_bomb_hud()
	elif not _flags.is_empty():
		_update_flag_hud()
	_update_spectator()


## Bomb mode: holding fire with the bomb in hand in a site plants it (the use
## key too, which takes it in hand); holding the use key next to the planted
## bomb defuses it. No moving or shooting meanwhile.
func _physics_process(delta: float) -> void:
	if _bomb == null:
		return
	var working := false
	var using := Input.is_action_pressed("use")
	if using and _player.current != "bomb" and _bomb.can_plant(_player):
		_player.equip("bomb")
	var firing: bool = Input.is_action_pressed("fire") and _player.current == "bomb"
	if _phase == Phase.LIVE and _player.is_alive() and (using or firing):
		working = _bomb.work(_player, delta)
	_player.busy = working


func _unhandled_input(event: InputEvent) -> void:
	# Dead: a click switches to the next living ally.
	if _spectator.current and event.is_action_pressed("fire"):
		_spectate_next()


# --- Rounds -------------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_phase = Phase.FREEZE
	_timer = freeze_time
	_countdown_shown = -1
	for node in get_tree().get_nodes_in_group("soldiers"):
		node.queue_free()
	for node in get_tree().get_nodes_in_group("corpses"):
		node.queue_free()
	for node in get_tree().get_nodes_in_group("projectiles"):
		node.queue_free()
	_spectated = null
	_spectator.current = false
	_hud.set_spectating("")
	for flag in _flags:
		flag.active = false
		flag.reset()
	_streak = 0
	_round_deaths = 0
	_round_kills = [0, 0]
	_respawns.clear()
	_player.busy = false
	if _bomb:
		_bomb.active = false

	var attackers := _attackers()
	var blue_south := _bomb == null or attackers == 0
	var blue_spots := _team_spots(_level.south_spawns if blue_south else _level.north_spawns)
	var red_spots := _team_spots(_level.north_spawns if blue_south else _level.south_spawns)
	# Facing the other end: north (yaw 0) from the south end.
	var blue_yaw := 0.0 if blue_south else PI

	_player.reset_for_round(blue_spots[0] + Vector3(0, 0.1, 0), blue_yaw)
	_player.collision_layer = 1
	_player.frozen = true
	_last_health = _player.health

	var sites: Array[Vector3] = []
	sites.assign(_level.bomb_sites)
	SoldierScript.intel_time.assign([-100.0, -100.0])
	var blue: Array[Node3D] = [_player]
	var red: Array[Node3D] = []
	for i in TEAM_SIZE - 1:
		var ally := _spawn_soldier(0, "Bleu %d" % (i + 1), blue_spots[i + 1], blue_yaw, BLUE_ROLES[i % BLUE_ROLES.size()])
		# Two allies escort you (in bomb mode, only while your team attacks).
		if i < 2 and (_bomb == null or attackers == 0):
			ally.escort = _player
		# Bomb mode: a job for the round; defending, spread over the two sites.
		ally.post = sites[i % 2]
		ally.job = (ATTACK_JOBS if attackers == 0 else DEFEND_JOBS)[i]
		blue.append(ally)
	for i in TEAM_SIZE:
		var enemy := _spawn_soldier(1, "Rouge %d" % (i + 1), red_spots[i], PI - blue_yaw, RED_ROLES[i % RED_ROLES.size()])
		enemy.post = sites[i % 2]
		enemy.job = (ATTACK_JOBS if attackers == 1 else DEFEND_JOBS)[i]
		red.append(enemy)
	_team_rids.clear()
	for members: Array[Node3D] in [blue, red]:
		var rids: Array[RID] = []
		for member in members:
			rids.append(member.get_rid())
		for member in members:
			if member == _player:
				_player.teammate_rids = rids
			else:
				member.set_teammates(rids)
		_team_rids.append(rids)

	_hud.set_round(_round)
	_hud.set_clock(round_time)
	if _bomb:
		# The bomb goes to one of the attackers, you included.
		var carrier: Node3D = (blue if attackers == 0 else red).pick_random()
		_bomb.reset(carrier, sites, attackers)
		_player.set_carrying_bomb(carrier == _player)
		_bomb.target_site = randi() % sites.size()
		_hud.set_alive(TEAM_SIZE, TEAM_SIZE)
	else:
		_hud.set_round_kills(0, 0)
	Sfx.play("wave_start")


## What to do this round, under the countdown.
func _round_goal() -> String:
	if _bomb == null:
		return "Ramène le drapeau rouge sur ta base"
	var swap := "Changement de camp. " if _round == HALF_ROUNDS + 1 else ""
	if _bomb.attackers == 0:
		if _bomb.carrier == _player:
			return swap + "Tu as la bombe (6) : pose-la sur le site A ou B"
		return swap + "Attaque : posez la bombe sur le site A ou B"
	return swap + "Défense : protégez les sites A et B"


## Bomb mode: the team that attacks this round (the blue team first, then the red one).
func _attackers() -> int:
	return 0 if _round <= HALF_ROUNDS else 1


## TEAM_SIZE of these start points, spread out (at least 4 m apart if possible).
func _team_spots(points: Array[Vector3]) -> Array[Vector3]:
	var candidates := points.duplicate()
	candidates.shuffle()
	var spots: Array[Vector3] = []
	for min_gap: float in [4.0, 2.0, 0.0]:
		for p: Vector3 in candidates:
			if spots.size() == TEAM_SIZE:
				break
			if spots.has(p) and min_gap > 0.0:
				continue
			var ok := true
			for q in spots:
				if q.distance_to(p) < min_gap:
					ok = false
					break
			if ok:
				spots.append(p + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5)))
	return spots


func _spawn_soldier(team: int, soldier_name: String, where: Vector3, yaw: float, role: String) -> Node3D:
	var soldier: CharacterBody3D = SoldierScript.new()
	soldier.team = team
	soldier.display_name = soldier_name
	soldier.color = BLUE_COLOR if team == 0 else RED_COLOR
	var roll := randf()
	soldier.weapon = "smg" if roll < 0.6 else ("sniper" if roll < 0.8 else "pistol")
	soldier.level = _level
	soldier.role = role
	if not _flags.is_empty():
		soldier.own_flag = _flags[team]
		soldier.enemy_flag = _flags[1 - team]
	soldier.bomb = _bomb
	soldier.position = where + Vector3(0, 0.1, 0)
	soldier.rotation.y = yaw
	soldier.died.connect(_on_combatant_died)
	add_child(soldier)
	return soldier


func _go_live() -> void:
	_phase = Phase.LIVE
	_timer = round_time
	_player.frozen = false
	for soldier in get_tree().get_nodes_in_group("soldiers"):
		soldier.active = true
	for flag in _flags:
		flag.active = true
	if _bomb:
		_bomb.active = true
	_hud.flash_message("Go !", "", 1.0)


func _alive(team: int) -> Array[Node3D]:
	var alive: Array[Node3D] = []
	for node: Node3D in get_tree().get_nodes_in_group("combatants"):
		if node.team == team and node.is_alive() and not node.is_queued_for_deletion():
			alive.append(node)
	return alive


func _on_combatant_died(victim: Node3D, attacker: Node3D, headshot: bool) -> void:
	var killer_name := ""
	var killer_team := 0
	var teamkill := false
	if is_instance_valid(attacker):
		killer_name = attacker.display_name
		killer_team = attacker.team
		teamkill = attacker.team == victim.team
		if attacker == _player:
			if teamkill:
				_kills = maxi(_kills - 1, 0)
				_hud.flash_message("Tir allié", "Tu as tué %s" % victim.display_name, 2.5, HudScript.TONE_WARNING)
			else:
				_kills += 1
			_hud.set_kills(_kills)
	_hud.add_kill(killer_name, killer_team, victim.display_name, victim.team, headshot, teamkill, attacker == _player)
	_count_death(victim, killer_team if killer_name != "" and not teamkill else -1)
	if attacker == _player and not teamkill:
		_announce_kill(headshot)
	_team_rids[victim.team].erase(victim.get_rid())
	if _bomb:
		_check_elimination.call_deferred()
	elif _phase == Phase.LIVE:
		_respawns.append({"left": respawn_delay, "team": victim.team, "name": victim.display_name,
			"role": victim.role, "escort": victim.escort != null})
	if victim == _spectated:
		_spectate_next.call_deferred()


## A death in the round: the flag the victim carried falls where they died,
## and the killer's team (-1: nobody, or a teamkill) gets the elimination.
func _count_death(victim: Node3D, killer_team: int) -> void:
	for flag in _flags:
		if flag.carrier == victim:
			flag.drop()
	if _bomb and _bomb.state == BombScript.State.CARRIED and _bomb.carrier == victim:
		_bomb.drop()
	_round_deaths += 1
	if killer_team >= 0:
		_round_kills[killer_team] += 1
		_hud.set_round_kills(_round_kills[0], _round_kills[1])


## Announcer voice for your eliminations, as in the moba: "Double Kill",
## "Triple Kill", "Unstoppable" and "Rampage" as you chain them; otherwise
## "First Blood" for the first one of the round, "Headshot" for a shot to the
## head, or plain "Elimination".
func _announce_kill(headshot: bool) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_streak = _streak + 1 if now - _last_kill_time <= STREAK_WINDOW else 1
	_last_kill_time = now
	var voice: String = STREAK_VOICES[mini(_streak, STREAK_VOICES.size()) - 1]
	if _streak == 1:
		if _round_deaths == 1:
			voice = "announce_first_blood"
		elif headshot:
			voice = "announce_headshot"
	Sfx.announce(voice)


## Out of time: the team with more eliminations in the round wins it.
func _timeout_winner() -> int:
	if _round_kills[0] == _round_kills[1]:
		return -1
	return 0 if _round_kills[0] > _round_kills[1] else 1


# --- Respawns -----------------------------------------------------------------

func _update_respawns(delta: float) -> void:
	for entry in _respawns:
		entry.left -= delta
		if entry.get("player", false):
			_hud.set_respawn_in(ceili(entry.left))
	# Everyone waits the same time: the first in is the first out.
	while not _respawns.is_empty() and _respawns[0].left <= 0.0:
		_respawn(_respawns.pop_front())


## Back in the fight on their own side: the player with full health and ammo,
## a soldier as a new body with the same name and job.
func _respawn(entry: Dictionary) -> void:
	var team: int = entry.team
	var where := _respawn_spot(team) + Vector3(0, 0.1, 0)
	var yaw := 0.0 if team == 0 else PI
	if entry.get("player", false):
		_player.reset_for_round(where, yaw)
		_player.collision_layer = 1
		_last_health = _player.health
		_spectated = null
		_spectator.current = false
		_hud.set_respawn_in(0)
		_hud.set_spectating("")
		return
	var soldier := _spawn_soldier(team, entry.name, where, yaw, entry.role)
	if entry.escort:
		soldier.escort = _player
	_team_rids[team].append(soldier.get_rid())
	soldier.set_teammates(_team_rids[team])
	soldier.active = true
	# Dead with nobody left to watch: this ally is the one to follow.
	if team == 0 and _spectator.current and not is_instance_valid(_spectated):
		_spectate_next()


## A free cell in the team's start area (capture the flag: blue south, red
## north), away from the opponents if there is one.
func _respawn_spot(team: int) -> Vector3:
	var bodies := _alive(0) + _alive(1)
	var enemies := _alive(1 - team)
	var best: Vector3 = _level.flag_bases[team]
	var best_score := -INF
	for point: Vector3 in (_level.south_spawns if team == 0 else _level.north_spawns):
		var free := true
		for body in bodies:
			if body.global_position.distance_to(point) < 1.5:
				free = false
				break
		if not free:
			continue
		var nearest := SPAWN_SAFE_DISTANCE
		for enemy in enemies:
			nearest = minf(nearest, enemy.global_position.distance_to(point))
		# Every cell far enough from the opponents is as good: one of them at random.
		var score := nearest + randf()
		if score > best_score:
			best = point
			best_score = score
	return best


## winner: 0 blue, 1 red, -1 draw.
func _end_round(winner: int, reason: String) -> void:
	if winner >= 0:
		_score[winner] += 1
	_hud.set_round_score(_score[0], _score[1])
	_player.frozen = true
	_hud.set_respawn_in(0)  # nobody comes back before the next round
	for soldier in get_tree().get_nodes_in_group("soldiers"):
		soldier.active = false
	for flag in _flags:
		flag.active = false
	if _bomb:
		_bomb.active = false
	var title := "Manche nulle" if winner < 0 else ("Manche gagnée" if winner == 0 else "Manche perdue")
	if _score[0] >= WIN_ROUNDS or _score[1] >= WIN_ROUNDS:
		var won: bool = _score[0] > _score[1]
		_phase = Phase.MATCH_END
		_timer = 8.0
		_save_match(won)
		Sfx.play("wave_clear" if won else "game_over")
		_hud.show_message("Victoire" if won else "Défaite", "%s. Score final %d à %d, %d éliminations pour toi" % [
			reason, _score[0], _score[1], _kills], HudScript.TONE_BLUE if won else HudScript.TONE_RED)
		return
	_phase = Phase.ROUND_END
	_timer = round_end_time
	Sfx.play("wave_clear" if winner == 0 else "game_over")
	_hud.show_message(title, reason, winner)


# --- Flags --------------------------------------------------------------------

func _spawn_flags() -> void:
	for team in 2:
		var flag: Node3D = FlagScript.new()
		flag.team = team
		flag.color = BLUE_COLOR if team == 0 else RED_COLOR
		flag.position = _level.flag_bases[team]
		flag.taken.connect(_on_flag_taken)
		flag.dropped.connect(_on_flag_dropped)
		flag.returned.connect(_on_flag_returned)
		flag.captured.connect(_on_flag_captured)
		add_child(flag)
		_flags.append(flag)
	_flags[0].rival = _flags[1]
	_flags[1].rival = _flags[0]


## Start of a feed line: "Tu as" for you, "Rouge 2 a" for anybody else.
func _has(who: String) -> String:
	return "Tu as" if who == _player.display_name else "%s a" % who


func _flag_name(flag: Node3D) -> String:
	return "drapeau bleu" if flag.team == 0 else "drapeau rouge"


func _on_flag_taken(flag: Node3D, carrier: Node3D) -> void:
	_hud.add_event("%s pris le %s" % [_has(carrier.display_name), _flag_name(flag)], carrier.team, carrier == _player)
	if carrier == _player:
		_hud.flash_message("Drapeau rouge pris", "Ramène-le à ta base", 2.5, HudScript.TONE_BLUE)
		Sfx.play("flag_taken")
	elif flag.team == 0:
		_hud.flash_message("Drapeau bleu volé", "%s l'emporte vers sa base" % carrier.display_name, 2.5, HudScript.TONE_RED)
		Sfx.play("flag_alarm")
	else:
		Sfx.play("flag_taken")


func _on_flag_dropped(flag: Node3D, carrier_name: String) -> void:
	_hud.add_event("%s lâché le %s" % [_has(carrier_name), _flag_name(flag)], 1 - flag.team, carrier_name == _player.display_name)


func _on_flag_returned(flag: Node3D, by: Node3D) -> void:
	if by != null:
		_hud.add_event("%s renvoyé le %s à sa base" % [_has(by.display_name), _flag_name(flag)], flag.team, by == _player)
	else:
		_hud.add_event("Le %s est revenu à sa base" % _flag_name(flag), flag.team)
	Sfx.play("flag_return")


func _on_flag_captured(flag: Node3D, carrier: Node3D) -> void:
	if _phase != Phase.LIVE:
		return
	var what := "%s capturé le %s" % [_has(carrier.display_name), _flag_name(flag)]
	_hud.add_event(what, carrier.team, carrier == _player)
	_end_round(carrier.team, what)


## Where each flag is (under the score), and what to do with the one you carry.
func _update_flag_hud() -> void:
	var carrying := false
	for flag in _flags:
		var status := "à sa base"
		var progress := 0.0
		if flag.state == FlagScript.State.DROPPED:
			status = "au sol, retour dans %d s" % ceili(flag.return_left)
			progress = flag.return_left / FlagScript.RETURN_TIME
		elif flag.state == FlagScript.State.CARRIED and is_instance_valid(flag.carrier):
			carrying = carrying or flag.carrier == _player
			status = "sur ton dos" if flag.carrier == _player else "porté par %s" % flag.carrier.display_name
		_hud.set_flag_status(flag.team, flag.state, status, progress)
	if not carrying:
		_hud.set_carrying("")
	elif _flags[0].is_home():
		_hud.set_carrying("Ramène le drapeau rouge sur ta base")
	else:
		_hud.set_carrying("Ton équipe doit d'abord récupérer le drapeau bleu")


# --- Bomb ---------------------------------------------------------------------

func _spawn_bomb() -> void:
	_bomb = BombScript.new()
	_bomb.picked_up.connect(_on_bomb_picked_up)
	_bomb.dropped.connect(_on_bomb_dropped)
	_bomb.planted.connect(_on_bomb_planted)
	_bomb.defused.connect(_on_bomb_defused)
	_bomb.exploded.connect(_on_bomb_exploded)
	add_child(_bomb)


func _on_bomb_picked_up(_bomb_node: Node3D, carrier: Node3D) -> void:
	_player.set_carrying_bomb(carrier == _player)
	_hud.add_event("%s ramassé la bombe" % _has(carrier.display_name), carrier.team, carrier == _player, "bomb")
	if carrier == _player:
		_hud.flash_message("Tu as la bombe", "Prends-la en main (6) et pose-la sur le site A ou B", 2.5, HudScript.TONE_WARNING)
	if carrier.team == 0:
		Sfx.play("bomb_pickup")


func _on_bomb_dropped(bomb: Node3D, carrier_name: String) -> void:
	_player.set_carrying_bomb(false)
	_hud.add_event("%s lâché la bombe" % _has(carrier_name), bomb.attackers, carrier_name == _player.display_name, "bomb")


func _on_bomb_planted(bomb: Node3D, by: Node3D, site: int) -> void:
	_player.set_carrying_bomb(false)
	var letter: String = BombScript.SITE_NAMES[site]
	_hud.add_event("%s posé la bombe sur %s" % [_has(by.display_name), letter], by.team, by == _player, "bomb")
	var detail := "Site %s, explosion dans %d s" % [letter, roundi(BombScript.FUSE_TIME)]
	if bomb.attackers == 0:
		_hud.flash_message("Bombe posée", detail + ". Défends-la", 3.0, HudScript.TONE_BLUE)
	else:
		_hud.flash_message("Bombe posée", detail + ". Désamorce-la (E)", 3.0, HudScript.TONE_RED)
	Sfx.play("bomb_planted")


func _on_bomb_defused(_bomb_node: Node3D, by: Node3D) -> void:
	if _phase != Phase.LIVE:
		return
	var what := "%s désamorcé la bombe" % _has(by.display_name)
	_hud.add_event(what, by.team, by == _player, "bomb")
	_end_round(by.team, what)


func _on_bomb_exploded(bomb: Node3D) -> void:
	if _phase == Phase.LIVE:
		_end_round(bomb.attackers, "La bombe a explosé")


## After a death in bomb mode: a team with nobody left loses the round,
## except the attackers once the bomb is planted (it can still go off).
func _check_elimination() -> void:
	if _phase != Phase.LIVE or _bomb == null:
		return
	var attackers: int = _bomb.attackers
	var defenders := 1 - attackers
	if _alive(defenders).is_empty():
		_end_round(attackers, "Tous les %s sont éliminés" % TEAM_NAMES[defenders])
	elif _alive(attackers).is_empty() and _bomb.state != BombScript.State.PLANTED:
		_end_round(defenders, "Tous les %s sont éliminés" % TEAM_NAMES[attackers])


## Bomb mode: where the bomb is (under the score), what you can do with it
## (bottom centre), how many are alive on each side, and whether you see it
## through walls.
func _update_bomb_hud() -> void:
	var attacking: bool = _bomb.attackers == _player.team
	var text := "Défends les sites A et B"
	var alert := 0
	var progress := 0.0
	match _bomb.state:
		BombScript.State.CARRIED:
			var carrier: Node3D = _bomb.carrier
			if attacking and is_instance_valid(carrier):
				text = "Tu portes la bombe" if carrier == _player else "Bombe portée par %s" % carrier.display_name
		BombScript.State.DROPPED:
			if attacking:
				text = "Bombe au sol, ramasse-la"
				alert = 1
		BombScript.State.PLANTED:
			text = "Bombe posée sur %s" % BombScript.SITE_NAMES[_bomb.site]
			if _bomb.worker != null and is_instance_valid(_bomb.worker):
				text += ", désamorçage par %s" % ("toi" if _bomb.worker == _player else _bomb.worker.display_name)
			alert = 2
			progress = _bomb.fuse_left / BombScript.FUSE_TIME
		BombScript.State.DEFUSED:
			text = "Bombe désamorcée"
		BombScript.State.EXPLODED:
			text = "La bombe a explosé"
	if _phase == Phase.MENU:
		text = ""
	_hud.set_bomb_status(text, alert, progress)

	var strip := ""
	var bar := -1.0
	if _player.is_alive() and (_phase == Phase.LIVE or _phase == Phase.FREEZE):
		if _bomb.worker == _player:
			strip = "Pose de la bombe" if _bomb.state == BombScript.State.CARRIED else "Désamorçage de la bombe"
			bar = _bomb.progress
		elif _bomb.can_plant(_player):
			strip = "Bombe en main (6) : maintiens le tir pour la poser" if _player.current != "bomb" else "Maintiens le tir pour poser la bombe"
		elif _bomb.state == BombScript.State.CARRIED and _bomb.carrier == _player:
			strip = "Pose la bombe sur le site A ou B"
		elif _bomb.can_defuse(_player):
			strip = "Maintiens E pour désamorcer la bombe"
	_hud.set_carrying(strip, "bomb", bar)
	if _phase != Phase.MENU:
		_hud.set_alive(_alive(0).size(), _alive(1).size())
	_bomb.set_marker_visible(attacking or _bomb.state == BombScript.State.PLANTED)


## Seen by you: red soldiers in your view with a clear line of sight show on the minimap.
func _mark_seen_by_player(delta: float) -> void:
	_sight_check -= delta
	if _sight_check > 0.0 or not _player.is_alive():
		return
	_sight_check = 0.2
	var camera: Camera3D = _player.camera
	var eye := camera.global_position
	var now := Time.get_ticks_msec() / 1000.0
	for enemy in _alive(1):
		var point: Vector3 = enemy.aim_point()
		if camera.is_position_behind(point) or eye.distance_to(point) > 60.0:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, point)
		query.exclude = _player.teammate_rids
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.collider == enemy:
			enemy.spotted_until = now + 1.5


# --- Statistics ---------------------------------------------------------------

## Matches played and won, kept next to (never in place of) the old wave record.
func _save_match(won: bool) -> void:
	if not save_records:
		return
	var config := ConfigFile.new()
	config.load(SAVE_PATH)  # keeps every existing section and key
	config.set_value("matches", "played", int(config.get_value("matches", "played", 0)) + 1)
	if won:
		config.set_value("matches", "won", int(config.get_value("matches", "won", 0)) + 1)
	config.save(SAVE_PATH)


## A new match in the same mode.
func _restart() -> void:
	_next_mode = mode
	get_tree().paused = false
	get_tree().reload_current_scene()


## Back to the start screen, to pick the mode again.
func _change_mode() -> void:
	_next_mode = ""
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit() -> void:
	get_tree().quit()


# --- Input --------------------------------------------------------------------

func _setup_input() -> void:
	# Physical keycodes: WASD positions, so ZQSD works on AZERTY keyboards too.
	_add_action("move_forward", [_key(KEY_W), _key(KEY_UP), _joy_axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action("move_back", [_key(KEY_S), _key(KEY_DOWN), _joy_axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _joy_axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _joy_axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action("look_left", [_joy_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action("look_right", [_joy_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add_action("look_up", [_joy_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add_action("look_down", [_joy_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add_action("jump", [_key(KEY_SPACE), _joy_button(JOY_BUTTON_A)])
	_add_action("crouch", [_key(KEY_CTRL), _key(KEY_C), _joy_button(JOY_BUTTON_LEFT_STICK)])
	_add_action("pause", [_key(KEY_ESCAPE), _joy_button(JOY_BUTTON_START)])
	_add_action("toggle_fullscreen", [_key(KEY_F11)])
	_add_action("reload", [_key(KEY_R), _joy_button(JOY_BUTTON_X)])
	_add_action("use", [_key(KEY_E), _joy_button(JOY_BUTTON_B)])
	_add_action("fire", [_mouse_button(MOUSE_BUTTON_LEFT), _joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add_action("aim", [_mouse_button(MOUSE_BUTTON_RIGHT), _joy_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	# Keys 1/2/3/4 (the &/é/"/' keys on AZERTY: same physical place).
	_add_action("weapon_1", [_key(KEY_1), _key(KEY_KP_1), _joy_button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action("weapon_2", [_key(KEY_2), _key(KEY_KP_2)])
	_add_action("weapon_3", [_key(KEY_3), _key(KEY_KP_3)])
	_add_action("weapon_4", [_key(KEY_4), _key(KEY_KP_4)])
	_add_action("weapon_5", [_key(KEY_5), _key(KEY_KP_5), _key(KEY_G), _joy_button(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action("weapon_6", [_key(KEY_6), _key(KEY_KP_6)])
	_add_action("weapon_next", [_mouse_button(MOUSE_BUTTON_WHEEL_DOWN), _joy_button(JOY_BUTTON_Y)])
	_add_action("weapon_prev", [_mouse_button(MOUSE_BUTTON_WHEEL_UP)])


func _add_action(action: StringName, events: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for event in events:
		InputMap.action_add_event(action, event)


func _key(physical: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = physical
	return e


func _mouse_button(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _joy_button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


# --- World --------------------------------------------------------------------

func _setup_environment() -> void:
	# Late-afternoon sky: deep blue overhead, warm hazy horizon.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.25, 0.4, 0.66)
	sky_material.sky_horizon_color = Color(0.78, 0.72, 0.66)
	sky_material.sky_curve = 0.12
	sky_material.ground_bottom_color = Color(0.12, 0.11, 0.1)
	sky_material.ground_horizon_color = Color(0.6, 0.56, 0.52)
	sky_material.sun_angle_max = 20.0
	sky_material.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_material

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	# Bounce light and contact shadows.
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 0.9
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	# Reflections on the damp patches of the floor and on bare metal.
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	# Glow around lamps and energy parts, light haze in the distance.
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.68, 0.66)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Warm low sun: long, soft-edged shadows.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.5
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 100.0
	add_child(sun)


## Piles of 4 crates (3 on the ground, 1 on top) at the level's pile spots.
func _spawn_crates() -> void:
	if not spawn_crates:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var layout := [Vector3(-0.53, 0.5, -0.53), Vector3(0.53, 0.5, -0.53), Vector3(-0.53, 0.5, 0.53), Vector3(0.0, 1.52, -0.2)]
	for spot: Vector3 in _level.crate_piles:
		var hue := rng.randf()
		for offset: Vector3 in layout:
			var color := Color.from_hsv(fmod(hue + rng.randf_range(-0.06, 0.06) + 1.0, 1.0), 0.6, 0.75)
			_make_box(Vector3.ONE, spot + offset, color, true)


func _make_box(size: Vector3, pos: Vector3, color: Color, dynamic := false) -> PhysicsBody3D:
	var body: PhysicsBody3D
	if dynamic:
		var rigid := RigidBody3D.new()
		rigid.mass = 20.0
		body = rigid
	else:
		body = StaticBody3D.new()

	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box_mesh
	mesh.material_override = Surfaces.crate(color)
	body.add_child(mesh)

	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

	body.position = pos
	add_child(body)
	return body


func _spawn_player() -> void:
	_player = PlayerScript.new()
	_player.color = BLUE_COLOR
	_player.position = _level.player_start + Vector3(0, 0.1, 0)
	_player.health_changed.connect(_on_player_health_changed)
	_player.died.connect(_on_player_died)
	_player.ammo_changed.connect(_hud.set_ammo)
	_player.hit_landed.connect(_hud.show_hit)
	_player.weapon_changed.connect(_hud.set_weapon)
	_player.scope_changed.connect(_hud.set_scoped)
	add_child(_player)
	_hud.set_weapon(_player.current)
	_player.slots_changed.connect(_hud.set_slots)
	_hud.set_slots(_player.slots())
	_hud.set_health(_player.health, _player.max_health)
	_hud.set_ammo(_player.ammo, _player.reserve, false)
	_hud.set_kills(0)


func _spawn_hud() -> void:
	_hud = HudScript.new()
	add_child(_hud)


func _on_player_health_changed(current: int, maximum: int) -> void:
	_hud.set_health(current, maximum)
	if current < _last_health:
		_hud.flash_damage()
	_last_health = current


func _on_player_died() -> void:
	_player.collision_layer = 0  # the body no longer stops shots or soldiers
	var killer: Node3D = _player.killed_by
	var killer_name: String = killer.display_name if is_instance_valid(killer) else ""
	var killer_team: int = killer.team if is_instance_valid(killer) else 1
	var teamkill: bool = is_instance_valid(killer) and killer.team == 0
	_hud.add_kill(killer_name, killer_team, _player.display_name, 0, false, teamkill, true)
	if teamkill:
		_hud.flash_message("Tu es mort", "Tir allié de %s" % killer_name, 2.0, HudScript.TONE_WARNING)
	elif killer_name != "":
		_hud.flash_message("Tu es mort", "Tué par %s" % killer_name, 2.0, HudScript.TONE_RED)
	else:
		_hud.flash_message("Tu es mort", "", 2.0, HudScript.TONE_RED)
	_count_death(_player, killer_team if killer_name != "" and not teamkill else -1)
	Sfx.announce("announce_you_died")
	# Dying breaks the streak: the next elimination counts as the first again.
	_streak = 0
	_last_kill_time = -100.0
	_player.busy = false
	if _bomb:
		_check_elimination.call_deferred()
	elif _phase == Phase.LIVE:
		_respawns.append({"left": respawn_delay, "team": 0, "player": true})
		_hud.set_respawn_in(ceili(respawn_delay))
	# Until you are back (or until the next round), you watch your allies.
	if _phase != Phase.LIVE or respawn_delay > 0.0 or _bomb:
		_spectate_next()


# --- Spectating ---------------------------------------------------------------

func _spectate_next() -> void:
	if _player.is_alive():
		return
	var allies := _alive(0)
	if allies.is_empty():
		_spectated = null
		_spectator.current = true  # keep looking from where we were
		_hud.set_spectating(HudScript.NOBODY)
		return
	var index := (allies.find(_spectated) + 1) % allies.size()
	_spectated = allies[index]
	_spectator.current = true
	_hud.set_spectating(_spectated.display_name)


func _update_spectator() -> void:
	if not _spectator.current or not is_instance_valid(_spectated):
		return
	var target: Vector3 = _spectated.global_position + Vector3(0, 1.5, 0)
	var wanted: Vector3 = _spectated.global_position + _spectated.global_basis * Vector3(0, 2.3, 3.2)
	# Don't put the camera inside a wall: stop short of whatever is in the way.
	var query := PhysicsRayQueryParameters3D.create(target, wanted)
	query.exclude = _player.teammate_rids
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		wanted = hit.position + (target - wanted).normalized() * 0.3
	_spectator.global_position = _spectator.global_position.lerp(wanted, 0.2) if _spectator.global_position.distance_to(wanted) < 6.0 else wanted
	_spectator.look_at(target)
