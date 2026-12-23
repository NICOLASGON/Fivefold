extends Node3D
## Builds the whole game in code (input map, lighting, level, crates, HUD) and
## runs a 5v5 match: you and 4 AI allies (blue) against 5 AI enemies (red),
## on the map and in the mode picked on the start screen:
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
##
## Everyone starts with a knife and a pistol and buys the rest near the start
## area, with the money of eliminations and rounds (see economy.gd).
##
## On a local network (see net.gd), other players take the place of AI
## soldiers in either team. The host's game decides everything: it tells every
## machine, itself included, what happens (Net.tell), and the net_* functions
## show it. Alone, it works the same way, with nobody else to tell.
## Everyone in a match has a slot: 0 to 4 for the blue team, 5 to 9 for the red.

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
const MainMenuScript := preload("res://scripts/main_menu.gd")
const PuppetScript := preload("res://scripts/puppet.gd")
const Skills := preload("res://scripts/skills.gd")
const ProjectileScript := preload("res://scripts/projectile.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const Smoke := preload("res://scripts/smoke.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Economy := preload("res://scripts/economy.gd")
const Shell := preload("res://scripts/menu_shell.gd")
const GroundWeapon := preload("res://scripts/ground_weapon.gd")
const ShopScript := preload("res://scripts/shop.gd")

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
const TEAM_ADJECTIVES := ["bleu", "rouge"]
const SOLDIER_NAMES := ["Bleu %d", "Rouge %d"]
## How far shadows go in the match, in metres.
const SHADOW_DISTANCE := 100.0
const MENU_FOV := 34.0
## Weapons lying on the ground: the oldest go beyond this many.
const MAX_GROUND_WEAPONS := 20
## How far you throw your weapon or the bomb, and how far away you can send
## your soldiers.
const THROW_REACH := 2.2
const ORDER_RANGE := 80.0
## The orders, in the order of the keys (see soldier.gd), and the time the
## menu stays open.
const ORDERS := ["follow", "hold", "go", ""]
const ORDER_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4]
const ORDER_BUTTONS := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT]
const ORDER_BUTTON_NAMES := ["Haut", "Droite", "Bas", "Gauche"]
const ORDERS_TIME := 6.0
## What is said over the radio, heard by the team only. The first ones are
## yours to say, in the order of the same keys; the soldiers say the others.
const SAYINGS := ["enemy", "help", "clear", "nice"]
const RADIO := {
	"enemy": "Ennemi repéré",
	"help": "Besoin de renfort",
	"clear": "Zone dégagée",
	"nice": "Bien joué",
	"cover": "Je suis touché, couvrez-moi",
	"planting": "Je pose la bombe, couvrez-moi",
	"defusing": "Je désamorce, couvrez-moi",
	"flag": "J'ai le drapeau, couvrez-moi",
	"roger": "Bien reçu",
}
## Those that tell of a place: named in the message and shown on the minimap.
const RADIO_PLACES := ["enemy", "help", "cover", "planting", "defusing", "flag"]
## Seconds between two messages of a soldier, of the soldiers of a team, and of a player.
const RADIO_WAIT := 10.0
const RADIO_TEAM_WAIT := 4.0
const RADIO_PLAYER_WAIT := 0.8
## AI soldiers don't repeat what someone of their team said less than this long ago;
## and when players do, it is written but not heard again.
const RADIO_SAME_WAIT := 15.0
const RADIO_ECHO := 4.0
## The soldiers this close come and look where you point, or where you call from.
const ENEMY_CALL_RANGE := 20.0
const HELP_CALL_RANGE := 35.0
const PLACE_RANGE := 14.0
## Network: positions are sent every SEND_EVERY physics frames, the crates
## that moved every CRATES_EVERY.
const SEND_EVERY := 2
const CRATES_EVERY := 6

## "ctf" (capture the flag) or "bomb". Empty: the start screen asks.
@export var mode := ""
## Which map of level.gd to play on. Empty: the one played last (the train
## at first); the start screen lets you change it.
@export var map := ""
@export var spawn_crates := true
@export var freeze_time := 6.0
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
## How far away the player you aim at is named, in metres (2048 units in CS 1.6).
const NAME_RANGE := 52.0
## How you watch an ally: from behind, turning with them; turning round them as
## you like; or through their eyes. Kept from one death (and game) to the next.
enum View { BEHIND, AROUND, EYES }
const VIEW_NAMES: Array[String] = ["caméra fixe", "caméra libre", "première personne"]
const VIEW_DISTANCE := 3.3
const VIEW_PITCH := -0.245
static var _view := View.BEHIND
## Where the spectator camera looks (yaw, pitch), the smoothed place of the ally, and how far back it is.
var _view_angles := Vector2.ZERO
var _view_place := Vector3.INF
var _view_back := VIEW_DISTANCE
## Through their eyes: their weapon in front of the camera (its kind and colour
## in _view_gun_of), and the parts of them left out of the picture: [part, its layers].
var _view_gun: Node3D
var _view_gun_of := []
var _unseen: Array[Array] = []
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
## Combatants waiting to come back: {left, slot}.
var _respawns: Array[Dictionary] = []
var _bomb: Node3D
var _minimap: Control
var _menu: CanvasLayer
var _menu_time := 0.0
var _environment: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _crates: Array[Node3D] = []
## Who is in the match: slot -> {slot, team, peer (0: AI soldier), name, weapon,
## at, yaw, life, job (rank among the AI soldiers of the team)}, and their
## bodies: slot -> node (freed once dead).
var _roster := {}
var _bodies := {}
var _my_slot := -1
var _my_respawn := 0.0
## Counts the lives given out, so that a position sent in a previous life is ignored.
var _life := 0
var _frame := 0
## You hold the use key (or fire with the bomb in hand).
var _using := false
## The opponents you saw last (one bit per slot).
var _seen := 0
## Host: where the clients last saw each crate. Client: where each one goes.
var _crate_spots: Array[Transform3D] = []
var _shown_grenades := {}
## Host: the money and gear of everyone (see economy.gd). Players by peer id,
## AI soldiers by team and job ("0/3"), so they keep it if their slot changes.
var _purses := {}
## Host: rounds each team has lost in a row.
var _losses := [0, 0]
var _shop: CanvasLayer
var _money := Economy.START
## Seconds left to buy in this life.
var _buy_left := 0.0
## Main weapons on the ground: id -> node (see ground_weapon.gd).
var _ground_weapons := {}
var _next_weapon_id := 1
## Eliminations and deaths over the match: [kills, deaths], by _stats_key().
var _stats := {}
## The order each team's soldiers follow: {what, slot (who said it), spot}.
var _orders: Array[Dictionary] = [{}, {}]
## Seconds left before the orders menu closes (0: closed).
var _orders_left := 0.0
var _radio_open := false  # that menu shows the radio messages instead
## Host: when each slot, and the soldiers of each team, last spoke over the radio.
var _radio_times := {}
## When each message was last said in each team ([team, message]: seconds), and heard here.
var _radio_said := {}
var _radio_heard := {}

## Mode for the next load of the scene ("Recommencer" keeps the mode, without the start screen).
static var _next_mode := ""
## Map of the last game: kept when the scene is loaded again.
static var _last_map := ""


func _ready() -> void:
	_setup_input()
	if OS.get_name() == "macOS":
		add_child(preload("res://scripts/mac_click.gd").new())
	_setup_environment()
	preload("res://scripts/impacts.gd").warm_up()
	Models.warm_up()  # sculpt the soldier model once now, not on the first spawn
	preload("res://scripts/fireball.gd").warm_up()  # and the smoke grenade's billows
	if Net.online:
		map = Net.lobby_map
	if not LevelScript.MAPS.has(map):
		map = _last_map if _last_map != "" else Settings.last_map
	if not LevelScript.MAPS.has(map):
		map = LevelScript.DEFAULT_MAP
	_build_level()
	_spawn_hud()
	_spawn_player()
	_spectator = Camera3D.new()
	_spectator.fov = 80.0
	_spectator.cull_mask &= ~(PlayerScript.Models.VIEW_LAYER | PlayerScript.Models.BODY_LAYER)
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
	_pause_menu.leave_requested.connect(Net.leave)
	_pause_menu.toggled.connect(_on_pause_toggled)
	add_child(_pause_menu)
	_shop = ShopScript.new()
	_shop.player = _player
	_shop.bought.connect(Net.buy)
	add_child(_shop)  # after the pause menu: Escape closes the shop first
	Net.player_left.connect(_on_player_left)
	Net.lobby_changed.connect(_on_lobby_changed)
	if Net.online or Net.farewell != "":
		_next_mode = ""
		if Net.in_match:
			_begin(Net.lobby_mode)
		else:
			_show_menu()
		return
	if mode == "" and _next_mode != "":
		mode = _next_mode
	_next_mode = ""
	if mode == "":
		_show_menu()
	else:
		_begin(mode)


## Start screen (or lobby), beside the arena seen from above.
func _show_menu() -> void:
	_phase = Phase.MENU
	_hud.visible = false
	_player.frozen = true
	_player.set_process_unhandled_input(false)
	_pause_menu.enabled = false
	_spectator.current = true
	_light_as_model(true)
	_menu = MainMenuScript.new()
	_menu.map = map
	_menu.level = _level
	_menu.map_chosen.connect(_change_map)
	_menu.chosen.connect(_begin)
	_menu.quit_requested.connect(_quit)
	add_child(_menu)


## Behind the menu the arena looks like a model on a table: seen from far
## away, without haze, with shadows everywhere.
func _light_as_model(on: bool) -> void:
	_environment.fog_enabled = not on
	_environment.background_mode = Environment.BG_COLOR if on else Environment.BG_SKY
	_environment.background_color = MainMenuScript.Kit.TABLE
	_sun.directional_shadow_max_distance = 500.0 if on else SHADOW_DISTANCE
	_spectator.fov = MENU_FOV if on else 80.0
	_spectator.h_offset = 0.0


## Seen from the south like on the minimap, swaying a little, and centred in
## the part of the screen that the menu leaves free.
func _frame_arena() -> void:
	var world: Vector2 = _level.world_size()
	var distance := maxf(world.x, world.y) * 2.95
	var angle := 0.35 * sin(_menu_time * 0.16)
	var height := 0.88  # radians above the horizon
	_spectator.global_position = Vector3(sin(angle) * cos(height), sin(height), cos(angle) * cos(height)) * distance
	_spectator.look_at(Vector3(0, 0, 0))
	var metres_per_pixel := 2.0 * tan(deg_to_rad(MENU_FOV) / 2.0) * distance / get_viewport().get_visible_rect().size.y
	_spectator.h_offset = -MainMenuScript.WIDTH / 2.0 * metres_per_pixel


func _on_pause_toggled(open: bool) -> void:
	_hud.visible = not open
	_pause_menu.match_info = {"mode": mode, "map": map, "skill": _skill_id(), "score": _score, "kills": _kills}


## Everyone in the lobby sees the map picked by the host.
func _on_lobby_changed() -> void:
	if _phase == Phase.MENU and Net.online:
		_change_map(Net.lobby_map)


## Builds the map picked in `map` and its crates, in place of the current ones.
func _build_level() -> void:
	if _level:
		_level.queue_free()
	for crate in _crates:
		crate.queue_free()
	_crates.clear()
	_last_map = map
	_level = LevelScript.new()
	_level.map = map
	add_child(_level)
	_light_map()
	_spawn_crates()


## Start screen: another map, built at once behind the menu.
func _change_map(map_id: String) -> void:
	if _phase != Phase.MENU or map_id == map or not LevelScript.MAPS.has(map_id):
		return
	map = map_id
	_build_level()
	_minimap.level = _level
	_menu.level = _level
	_player.position = _level.player_start + Vector3(0, 0.1, 0)


func _begin(chosen_mode: String) -> void:
	if _bomb != null or not _flags.is_empty():
		return  # already started (a second click or key press on the start screen)
	mode = chosen_mode
	if _menu:
		_menu.queue_free()
		_menu = null
		_light_as_model(false)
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
	_pause_menu.set_network(Net.online, Net.hosting)
	if not Net.is_authority():
		_timer = 0.0
		for crate: RigidBody3D in _crates:
			crate.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			crate.freeze = true
			_crate_spots.append(crate.transform)
		_player.frozen = true
		_hud.show_message("Connexion à la partie")
	Net.attach(self)
	if Net.is_authority():
		_start_round()


func _process(delta: float) -> void:
	_timer -= delta
	match _phase:
		Phase.MENU:
			_menu_time += delta
			_frame_arena()
			return
		Phase.FREEZE:
			var left := ceili(_timer)
			if left != _countdown_shown and left > 0:
				_countdown_shown = left
				_hud.show_countdown(_round, left, _round_goal())
			_hud.set_clock(round_time)
			if _timer <= 0.0 and Net.is_authority():
				Net.tell("live")
		Phase.LIVE:
			_mark_seen_by_player(delta)
			if _bomb:
				var planted: bool = _bomb.state == BombScript.State.PLANTED
				_hud.set_clock(_bomb.fuse_left if planted else _timer, planted)
				if Net.is_authority() and _timer <= 0.0 and not planted and _bomb.state != BombScript.State.DEFUSED:
					_end_round(1 - _bomb.attackers, "Temps écoulé : la bombe n'a pas été posée")
			else:
				_hud.set_clock(_timer)
				if _my_respawn > 0.0:
					_my_respawn = maxf(_my_respawn - delta, 0.0)
					_hud.set_respawn_in(ceili(_my_respawn))
				if Net.is_authority():
					_update_respawns(delta)
				if Net.is_authority() and _timer <= 0.0:
					_end_round(_timeout_winner(), "Temps écoulé")
		Phase.ROUND_END:
			if _timer <= 0.0 and Net.is_authority():
				_start_round()
		Phase.MATCH_END:
			if _timer <= 0.0 and Net.hosting:
				Net.to_lobby()
				return
			if _timer <= 0.0 and not Net.online:
				# This scene leaves the tree right away: nothing more to update.
				get_tree().reload_current_scene()
				return
	if _bomb:
		_update_bomb_hud()
	elif not _flags.is_empty():
		_update_flag_hud()
	_update_spectator(delta)
	_name_target()
	var eyes := get_viewport().get_camera_3d()
	_hud.set_smoke(Smoke.thickness_at(get_tree(), eyes.global_position) if eyes else 0.0)
	_update_shop(delta)
	_show_weapon_hint()
	_update_orders_menu(delta)
	_update_board()


## Bomb mode: holding fire with the bomb in hand in a site plants it (the use
## key too, which takes it in hand); holding the use key next to the planted
## bomb defuses it. No moving or shooting meanwhile.
func _physics_process(delta: float) -> void:
	_player.in_menu = (Net.online and _pause_menu.is_open()) or _shop.is_open()
	if Net.online and _phase != Phase.MENU:
		_synchronize(delta)
	if Net.is_authority() and _phase == Phase.LIVE:
		_take_touched_weapons()
	_using = false
	if _bomb == null:
		return
	var working := false
	var using: bool = Input.is_action_pressed("use") and not _player.in_menu
	if using and _player.current != "bomb" and _bomb.can_plant(_player):
		_player.equip("bomb")
	var firing: bool = Input.is_action_pressed("fire") and _player.current == "bomb" and not _player.in_menu
	if _phase == Phase.LIVE and _player.is_alive() and (using or firing):
		_using = true
		if Net.is_authority():
			working = _bomb.work(_player, delta)
		else:
			# The host does the work: here, only hold still meanwhile.
			working = (_bomb.can_plant(_player) or _bomb.can_defuse(_player)) \
				and (not is_instance_valid(_bomb.worker) or _bomb.worker == _player)
	_player.busy = working
	if Net.hosting and _phase == Phase.LIVE:
		for body in _living_puppets():
			if body.using:
				_bomb.work(body, delta)


## The orders menu (or the radio messages) takes its keys before the weapons do.
func _input(event: InputEvent) -> void:
	if _orders_left <= 0.0 or not event.is_pressed() or event.is_echo():
		return
	var chosen := -1
	if event is InputEventKey:
		for i in ORDER_KEYS.size():
			if event.physical_keycode in [ORDER_KEYS[i], KEY_KP_1 + i]:
				chosen = i
	elif event is InputEventJoypadButton:
		chosen = ORDER_BUTTONS.find(event.button_index)
	if chosen >= 0:
		if _radio_open:
			_say(SAYINGS[chosen])
		else:
			_give_order(ORDERS[chosen])
	elif not (event.is_action("radio" if _radio_open else "orders") or event.is_action("pause") or event.is_action("ui_cancel")):
		return
	_orders_left = 0.0
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("buy") and _can_buy() and not _pause_menu.is_open():
		get_viewport().set_input_as_handled()
		_shop.open()
		return
	if event.is_action_pressed("use"):
		var found := _weapon_in_reach()
		if found:
			Net.pick_up(found.id)
	if event.is_action_pressed("drop") and _can_act():
		_throw_away()
	if event.is_action_pressed("orders") and _can_act():
		_orders_left = ORDERS_TIME
		_radio_open = false
		Sfx.play("ui_press")
	if event.is_action_pressed("radio") and _can_act():
		_orders_left = ORDERS_TIME
		_radio_open = true
		Sfx.play("ui_press")
	# Dead: a click switches to the next living ally (right click: the one
	# before), the jump key changes the view, the mouse turns round them.
	if _spectator.current and not _player.is_alive():
		if event.is_action_pressed("fire"):
			_spectate_next()
		elif event.is_action_pressed("aim"):
			_spectate_next(-1)
		elif event.is_action_pressed("jump") and is_instance_valid(_spectated):
			_view = ((_view + 1) % View.size()) as View
			_view_back = 0.5 if _view == View.BEHIND else _view_back  # backs out of their head
			_show_spectated()
		elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_turn_view(event.relative * _player.mouse_sensitivity * Settings.mouse_sensitivity)


# --- Rounds -------------------------------------------------------------------

## Host: who plays this round and from where. Players first in each team, then
## AI soldiers to make five.
func _start_round() -> void:
	Net.admit_waiting()
	_crate_spots.clear()  # newcomers have not seen where the crates are
	var number := _round + 1
	var attackers := 0 if number <= HALF_ROUNDS else 1
	var blue_south := _bomb == null or attackers == 0
	# Facing the other end: north (yaw 0) from the south end.
	var blue_yaw := 0.0 if blue_south else PI
	var roster: Array[Dictionary] = []
	_life += 1
	for team in 2:
		var spots := _team_spots(_level.south_spawns if blue_south == (team == 0) else _level.north_spawns)
		var peers := Net.humans(team)
		for i in TEAM_SIZE:
			roster.append(_entry(team * TEAM_SIZE + i, peers[i] if i < peers.size() else 0, i - peers.size(),
				spots[i], blue_yaw if team == 0 else PI - blue_yaw))
	# The bomb goes to one of the attackers, you included.
	var carrier := attackers * TEAM_SIZE + randi() % TEAM_SIZE if _bomb else -1
	Net.tell("round_started", [{"round": number, "score": _score, "roster": roster, "carrier": carrier,
		"stats": _stats}])

	SoldierScript.intel_time.assign([-100.0, -100.0])
	for slot: int in _bodies:
		_brief(slot)
	if _bomb:
		_bomb.target_site = randi() % _bomb.sites.size()


## Host: a line of the roster. `job` is the rank among the AI soldiers of the team.
func _entry(slot: int, peer: int, job: int, where: Vector3, yaw: float) -> Dictionary:
	@warning_ignore("integer_division")
	var team := slot / TEAM_SIZE
	var soldier_name: String = SOLDIER_NAMES[team] % (job + 1)
	if peer != 0:
		soldier_name = Net.players[peer].name if Net.online else "Toi"
	var purse := _purse_of(peer, team, job)
	if peer == 0:
		Economy.shop_for_soldier(purse, _defends(team))
	var fresh: bool = purse.fresh
	purse.fresh = false
	purse.until = Net.now() + Economy.BUY_TIME + (0.0 if _phase == Phase.LIVE else freeze_time)
	return {"slot": slot, "team": team, "peer": peer, "job": job, "name": soldier_name, "at": where + Vector3(0, 0.1, 0),
		"yaw": yaw, "life": _life, "weapon": purse.main if purse.main != "" else purse.side,
		"fresh": fresh, "money": purse.money, "armor": purse.armor, "helmet": purse.helmet, "kit": purse.kit}


func net_round_started(info: Dictionary) -> void:
	_round = info.round
	_score = info.score
	_stats = info.stats
	_orders = [{}, {}]
	_orders_left = 0.0
	_phase = Phase.FREEZE
	_timer = freeze_time
	_countdown_shown = -1
	Sfx.hush_radio()
	for node in get_tree().get_nodes_in_group("soldiers"):
		node.queue_free()
	for node in get_tree().get_nodes_in_group("corpses"):
		node.queue_free()
	for group: String in ["projectiles", "grenades", "smokes", "holes"]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	for id: int in _ground_weapons:
		_ground_weapons[id].queue_free()
	_ground_weapons.clear()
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
	_my_respawn = 0.0
	_hud.set_respawn_in(0)
	_player.busy = false
	if _bomb:
		_bomb.active = false

	_roster.clear()
	_bodies.clear()
	_my_slot = -1
	for entry: Dictionary in info.roster:
		_roster[entry.slot] = entry
		if entry.peer == Net.my_id():
			_my_slot = entry.slot
			_hud.set_team(entry.team)
	for slot: int in _roster:
		_spawn_body(_roster[slot])
	_player.frozen = true
	_team_rids = [_rids(0), _rids(1)]
	for slot: int in _bodies:
		_share_team(slot)

	_hud.set_round(_round)
	_hud.set_round_score(_score[0], _score[1])
	_hud.set_clock(round_time)
	if _bomb:
		var sites: Array[Vector3] = []
		sites.assign(_level.bomb_sites)
		_bomb.reset(_bodies[info.carrier], sites, _attackers())
		_player.set_carrying_bomb(info.carrier == _my_slot)
		_hud.set_alive(TEAM_SIZE, TEAM_SIZE)
	else:
		_hud.set_round_kills(0, 0)
	Sfx.play("wave_start")


## Puts someone of the roster on the map: you, an AI soldier (on the host), or
## the double of someone who is played on another machine.
func _spawn_body(entry: Dictionary) -> void:
	var color := BLUE_COLOR if entry.team == 0 else RED_COLOR
	if entry.slot == _my_slot:
		_player.take_place(entry.slot, entry.team, entry.name, color)
		_player.reset_for_round(entry.at, entry.yaw, entry.fresh)
		_player.set_gear(entry.armor, entry.helmet, entry.kit)
		if Net.is_authority():
			_player.purse = _purse(entry.slot)
		_hud.blind(0.0)
		_show_money(entry.money)
		_buy_left = Economy.BUY_TIME + (freeze_time if _phase == Phase.FREEZE else 0.0)
		_player.collision_layer = 1
		_last_health = _player.health
		_bodies[entry.slot] = _player
		return
	var body: Node3D
	if entry.peer == 0 and Net.is_authority():
		body = SoldierScript.new()
		body.weapon = entry.weapon
		body.purse = _purse_of(0, entry.team, entry.job)
		if _roster.values().any(func(e: Dictionary) -> bool: return e.peer != 0 and e.team != entry.team):
			body.skill = Skills.LEVELS[_skill_id()]
		body.radio.connect(_on_soldier_radio)
		body.level = _level
		if not _flags.is_empty():
			body.own_flag = _flags[entry.team]
			body.enemy_flag = _flags[1 - entry.team]
	else:
		body = PuppetScript.new()
		body.peer = entry.peer
		body.human = entry.peer != 0
		body.life = entry.life
		if Net.is_authority():
			body.purse = _purse(entry.slot)
		if entry.peer == 0:
			body.current = entry.weapon
	body.slot = entry.slot
	body.team = entry.team
	body.display_name = entry.name
	body.color = color
	body.bomb = _bomb
	body.position = entry.at
	body.rotation.y = entry.yaw
	if Net.is_authority():
		body.died.connect(_on_combatant_died)
	add_child(body)
	_bodies[entry.slot] = body


## The level picked for the AI soldiers who face a player.
func _skill_id() -> String:
	return Net.lobby_skill if Net.online else Skills.known(Settings.last_skill)


## Host: what an AI soldier does this round (or this life).
func _brief(slot: int) -> void:
	var entry: Dictionary = _roster[slot]
	if entry.peer != 0:
		return
	var soldier: Node3D = _bodies[slot]
	var job: int = entry.job
	var players: Array[Node3D] = []
	for other: int in _roster:
		if _roster[other].team == entry.team and _roster[other].peer != 0 and is_instance_valid(_bodies.get(other)):
			players.append(_bodies[other])
	var roles: Array = RED_ROLES if players.is_empty() else BLUE_ROLES
	soldier.role = roles[job % roles.size()]
	var attacking: bool = entry.team == _attackers()
	soldier.escort = null
	# Two soldiers escort the players of their team (in bomb mode, only while it attacks).
	if job < 2 and not players.is_empty() and (_bomb == null or attacking):
		soldier.escort = players[job % players.size()]
	# Bomb mode: a job for the round; defending, spread over the two sites.
	soldier.post = _level.bomb_sites[job % 2]
	soldier.job = (ATTACK_JOBS if attacking else DEFEND_JOBS)[job % TEAM_SIZE]
	var order := _orders[entry.team]
	var leader: Variant = _bodies.get(order.get("slot", -1))
	soldier.obey(order.get("what", ""), leader if is_instance_valid(leader) else null, order.get("spot", Vector3.ZERO))


func _rids(team: int) -> Array[RID]:
	var rids: Array[RID] = []
	for slot: int in _bodies:
		if _roster[slot].team == team:
			rids.append(_bodies[slot].get_rid())
	return rids


## Sight lines go through teammates.
func _share_team(slot: int) -> void:
	var body: Node3D = _bodies[slot]
	if body == _player:
		_player.teammate_rids = _team_rids[body.team]
	elif body.has_method("set_teammates"):
		body.set_teammates(_team_rids[body.team])


## What to do this round, under the countdown.
func _round_goal() -> String:
	if _bomb == null:
		return "Ramène le drapeau %s sur ta base" % TEAM_ADJECTIVES[1 - _player.team]
	var swap := "Changement de camp. " if _round == HALF_ROUNDS + 1 else ""
	if _bomb.attackers == _player.team:
		if _bomb.carrier == _player:
			return swap + "Tu as la bombe (6) : pose-la sur le site A ou B"
		return swap + "Attaque : posez la bombe sur le site A ou B"
	return swap + "Défense : protégez les sites A et B"


## Bomb mode: whether this team keeps the sites this round.
func _defends(team: int) -> bool:
	return _bomb != null and team != _attackers()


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


func net_live() -> void:
	_phase = Phase.LIVE
	_timer = round_time
	_player.frozen = false
	for soldier in get_tree().get_nodes_in_group("soldiers"):
		soldier.active = true
	for flag in _flags:
		flag.active = true
	if _bomb:
		_bomb.active = true
		_check_elimination.call_deferred()  # players may have left during the countdown
	_hud.flash_message("Go !", "", 1.0)


func _alive(team: int) -> Array[Node3D]:
	var alive: Array[Node3D] = []
	for node: Node3D in get_tree().get_nodes_in_group("combatants"):
		if node.team == team and node.is_alive() and not node.is_queued_for_deletion():
			alive.append(node)
	return alive


## Host: someone died. Everyone is told, then what they carried falls.
func _on_combatant_died(victim: Node3D, attacker: Node3D, headshot: bool) -> void:
	var lost: String = _purse(victim.slot).main
	if lost != "":
		# Beside the body, which falls away from the shot.
		var aside := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		if is_instance_valid(attacker) and attacker != victim:
			aside = (victim.global_position - attacker.global_position).cross(Vector3.UP)
		_drop_weapon(victim, lost, _main_ammo(victim), aside)
	Economy.lose_gear(_purse(victim.slot))
	if is_instance_valid(attacker) and attacker != victim:
		_pay(attacker.slot, Economy.KILL if attacker.team != victim.team else Economy.TEAMKILL)
	Net.tell("died", [victim.slot, attacker.slot if is_instance_valid(attacker) else -1, headshot, victim.hit_by])
	for flag in _flags:
		if flag.carrier == victim:
			flag.drop()
	if _bomb and _bomb.state == BombScript.State.CARRIED and _bomb.carrier == victim:
		_bomb.drop()
	if _bomb:
		_check_elimination.call_deferred()
	elif _phase == Phase.LIVE or _phase == Phase.FREEZE:
		_respawns.append({"left": respawn_delay, "slot": victim.slot})


## by: slot of the killer (-1: nobody). The killer's team gets the
## elimination, except for a teamkill. weapon: what did it (see player.gd).
func net_died(slot: int, by: int, headshot: bool, weapon: String) -> void:
	if not _roster.has(slot):
		return
	var victim: Dictionary = _roster[slot]
	var killer: Dictionary = _roster.get(by, {"name": "", "team": 0 if slot != _my_slot else 1})
	var teamkill: bool = by >= 0 and killer.team == victim.team
	var body: Node3D = _bodies.get(slot) if is_instance_valid(_bodies.get(slot)) else null
	var attacker: Node3D = _bodies.get(by) if is_instance_valid(_bodies.get(by)) else null
	if body and not Net.is_authority():
		if body == _player:
			_player.set_health(0, attacker, headshot)
		else:
			body.fall(body.global_position - attacker.global_position if attacker else Vector3.ZERO, headshot)
	if body:
		_team_rids[victim.team].erase(body.get_rid())
	_round_deaths += 1
	_stats_of(victim)[1] += 1
	if by >= 0 and by != slot:
		var line := _stats_of(killer)
		line[0] = maxi(line[0] + (-1 if teamkill else 1), 0)
	if by >= 0 and not teamkill:
		_round_kills[killer.team] += 1
		_hud.set_round_kills(_round_kills[0], _round_kills[1])
	_hud.add_kill(killer.name, killer.team, victim.name, victim.team, weapon, headshot, teamkill, slot == _my_slot or by == _my_slot)
	if slot == _my_slot:
		_show_my_death(killer.name, killer.team, teamkill)
	elif by == _my_slot:
		if teamkill:
			_kills = maxi(_kills - 1, 0)
			_hud.flash_message("Tir allié", "Tu as tué %s" % victim.name, 2.5, HudScript.TONE_WARNING)
		else:
			_kills += 1
			_announce_kill(headshot)
		_hud.set_kills(_kills)
	if body != null and body == _spectated:
		_spectate_next.call_deferred()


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
	# Everyone waits the same time: the first in is the first out.
	while not _respawns.is_empty() and _respawns[0].left <= 0.0:
		_respawn(_respawns.pop_front().slot)


## Host: back in the fight on their own side, a player with full health and
## ammo, a soldier as a new body with the same name and job (which also takes
## the place of a player who left).
func _respawn(slot: int) -> void:
	var old: Dictionary = _roster[slot]
	var peer: int = old.peer
	var job: int = old.job
	if peer != 0 and Net.online and not Net.players.has(peer):
		peer = 0
		job = TEAM_SIZE - 1 - slot % TEAM_SIZE  # the soldiers have the first ranks, the players the first slots
	_life += 1
	Net.tell("respawned", [_entry(slot, peer, job, _respawn_spot(old.team), 0.0 if old.team == 0 else PI)])
	if _orders[old.team].get("slot", -1) == slot:
		if peer == 0:
			_orders[old.team] = {}  # the player who gave it is gone
		_brief_team(old.team)  # those who follow them have a new body to follow
	else:
		_brief(slot)


func net_respawned(entry: Dictionary) -> void:
	var slot: int = entry.slot
	_roster[slot] = entry
	_spawn_body(entry)
	_team_rids[entry.team].append(_bodies[slot].get_rid())
	_share_team(slot)
	if slot == _my_slot:
		_my_respawn = 0.0
		_spectated = null
		_spectator.current = false
		_hud.set_respawn_in(0)
		_hud.set_spectating("")
		return
	_bodies[slot].active = true
	# Dead with nobody left to watch: this ally is the one to follow.
	if entry.team == _player.team and _spectator.current and not is_instance_valid(_spectated):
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


## Host. winner: 0 blue, 1 red, -1 draw. In `reason`, "{has}" stands for the
## one in slot `who` ("Tu as" on their own screen).
func _end_round(winner: int, reason: String, who := -1) -> void:
	if _phase != Phase.LIVE:
		return
	if winner >= 0:
		_score[winner] += 1
	Net.tell("round_ended", [winner, reason, who, _score])
	if who >= 0:
		_pay(who, Economy.OBJECTIVE)
	_pay_round(winner)


func net_round_ended(winner: int, reason: String, who: int, score: Array) -> void:
	_score = score
	if who >= 0:
		reason = reason.replace("{has}", _has(who))
	_hud.set_round_score(_score[0], _score[1])
	_player.frozen = true
	_my_respawn = 0.0
	_hud.set_respawn_in(0)  # nobody comes back before the next round
	for soldier in get_tree().get_nodes_in_group("soldiers"):
		soldier.active = false
	for flag in _flags:
		flag.active = false
	if _bomb:
		_bomb.active = false
	var mine: int = _player.team
	var title := "Manche nulle" if winner < 0 else ("Manche gagnée" if winner == mine else "Manche perdue")
	if _score[0] >= WIN_ROUNDS or _score[1] >= WIN_ROUNDS:
		var won: bool = _score[mine] > _score[1 - mine]
		_phase = Phase.MATCH_END
		_timer = 8.0
		_save_match(won)
		Sfx.announce_after("announce_victory" if won else "announce_defeat")
		_hud.show_message("Victoire" if won else "Défaite", "%s. Score final %d à %d, %d éliminations pour toi" % [
			reason, _score[0], _score[1], _kills], winner)
		return
	_phase = Phase.ROUND_END
	_timer = round_end_time
	if winner >= 0:
		Sfx.announce_after("announce_victory" if winner == mine else "announce_defeat")
	_hud.show_message(title, reason, winner)


# --- Flags --------------------------------------------------------------------

func _spawn_flags() -> void:
	for team in 2:
		var flag: Node3D = FlagScript.new()
		flag.team = team
		flag.color = BLUE_COLOR if team == 0 else RED_COLOR
		flag.position = _level.flag_bases[team]
		flag.mirror = not Net.is_authority()
		flag.taken.connect(func(_flag: Node3D, carrier: Node3D) -> void:
			Net.tell("flag_taken", [team, carrier.slot])
			if not carrier.human:
				_on_soldier_radio(carrier, "flag", carrier.global_position))
		flag.dropped.connect(func(_flag: Node3D, carrier_slot: int) -> void:
			Net.tell("flag_dropped", [team, carrier_slot, flag.spot]))
		flag.returned.connect(func(_flag: Node3D, by: Node3D) -> void:
			Net.tell("flag_returned", [team, by.slot if by else -1]))
		flag.captured.connect(_on_flag_captured)
		add_child(flag)
		_flags.append(flag)
	_flags[0].rival = _flags[1]
	_flags[1].rival = _flags[0]


## Start of a feed line: "Tu as" for you, "Rouge 2 a" for anybody else.
func _has(slot: int) -> String:
	return "Tu as" if slot == _my_slot else "%s a" % _roster[slot].name


func _flag_name(team: int) -> String:
	return "drapeau %s" % TEAM_ADJECTIVES[team]


## The body of a client that follows what the host says, or null.
func _mirrored_body(slot: int) -> Node3D:
	return _bodies[slot] if not Net.is_authority() and is_instance_valid(_bodies.get(slot)) else null


func net_flag_taken(team: int, slot: int) -> void:
	var body := _mirrored_body(slot)
	if body:
		_flags[team].give_to(body)
	_hud.add_event("%s pris le %s" % [_has(slot), _flag_name(team)], 1 - team, slot == _my_slot)
	if slot == _my_slot:
		_hud.flash_message("Drapeau %s pris" % TEAM_ADJECTIVES[team], "Ramène-le à ta base", 2.5, _player.team)
		Sfx.play("flag_taken")
	elif team == _player.team:
		_hud.flash_message("Drapeau %s volé" % TEAM_ADJECTIVES[team], "%s l'emporte vers sa base" % _roster[slot].name, 2.5, 1 - team)
		Sfx.play("flag_alarm")
	else:
		Sfx.play("flag_taken")


func net_flag_dropped(team: int, slot: int, where: Vector3) -> void:
	if not Net.is_authority():
		_flags[team].put_down(where)
	_hud.add_event("%s lâché le %s" % [_has(slot), _flag_name(team)], 1 - team, slot == _my_slot)


## slot: who sent it home (-1: by itself).
func net_flag_returned(team: int, slot: int) -> void:
	if not Net.is_authority():
		_flags[team].reset()
	if slot >= 0:
		_hud.add_event("%s renvoyé le %s à sa base" % [_has(slot), _flag_name(team)], team, slot == _my_slot)
	else:
		_hud.add_event("Le %s est revenu à sa base" % _flag_name(team), team)
	Sfx.play("flag_return")


func _on_flag_captured(flag: Node3D, carrier: Node3D) -> void:
	if _phase != Phase.LIVE:
		return
	Net.tell("flag_captured", [flag.team, carrier.slot])
	_end_round(carrier.team, "{has} capturé le %s" % _flag_name(flag.team), carrier.slot)


func net_flag_captured(team: int, slot: int) -> void:
	_hud.add_event("%s capturé le %s" % [_has(slot), _flag_name(team)], 1 - team, slot == _my_slot)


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
	elif _flags[_player.team].is_home():
		_hud.set_carrying("Ramène le %s sur ta base" % _flag_name(1 - _player.team))
	else:
		_hud.set_carrying("Ton équipe doit d'abord récupérer le %s" % _flag_name(_player.team))


# --- Bomb ---------------------------------------------------------------------

func _spawn_bomb() -> void:
	_bomb = BombScript.new()
	_bomb.mirror = not Net.is_authority()
	_bomb.picked_up.connect(func(_node: Node3D, carrier: Node3D) -> void:
		Net.tell("bomb_picked_up", [carrier.slot]))
	_bomb.dropped.connect(func(_node: Node3D, carrier_slot: int) -> void:
		Net.tell("bomb_dropped", [carrier_slot, _bomb.spot]))
	_bomb.planted.connect(func(_node: Node3D, by: Node3D, site: int) -> void:
		Net.tell("bomb_planted", [by.slot, site, _bomb.spot])
		_pay(by.slot, Economy.OBJECTIVE))
	_bomb.started.connect(func(_node: Node3D, by: Node3D, planting: bool) -> void:
		if not by.human:
			_on_soldier_radio(by, "planting" if planting else "defusing", by.global_position))
	_bomb.defused.connect(_on_bomb_defused)
	_bomb.exploded.connect(_on_bomb_exploded)
	add_child(_bomb)


func net_bomb_picked_up(slot: int) -> void:
	var body := _mirrored_body(slot)
	if body:
		_bomb.give_to(body)
	var team: int = _roster[slot].team
	_player.set_carrying_bomb(slot == _my_slot)
	_hud.add_event("%s ramassé la bombe" % _has(slot), team, slot == _my_slot, "bomb")
	if slot == _my_slot:
		_hud.flash_message("Tu as la bombe", "Prends-la en main (6) et pose-la sur le site A ou B", 2.5, HudScript.TONE_WARNING)
	if team == _player.team:
		Sfx.play("bomb_pickup")


func net_bomb_dropped(slot: int, where: Vector3) -> void:
	if not Net.is_authority():
		_bomb.put_down(where)
	_player.set_carrying_bomb(false)
	_hud.add_event("%s lâché la bombe" % _has(slot), _roster[slot].team, slot == _my_slot, "bomb")


func net_bomb_planted(slot: int, site: int, where: Vector3) -> void:
	if not Net.is_authority():
		_bomb.arm(where)
	_player.set_carrying_bomb(false)
	_forget_orders()
	var letter: String = BombScript.SITE_NAMES[site]
	_hud.add_event("%s posé la bombe sur %s" % [_has(slot), letter], _roster[slot].team, slot == _my_slot, "bomb")
	var detail := "Site %s, explosion dans %d s" % [letter, roundi(BombScript.FUSE_TIME)]
	detail += ". Défends-la" if _bomb.attackers == _player.team else ". Désamorce-la (E)"
	_hud.flash_message("Bombe posée", detail, 3.0, _bomb.attackers)
	Sfx.play("bomb_planted")


func _on_bomb_defused(_node: Node3D, by: Node3D) -> void:
	if _phase != Phase.LIVE:
		return
	Net.tell("bomb_defused", [by.slot])
	_end_round(by.team, "{has} désamorcé la bombe", by.slot)


func net_bomb_defused(slot: int) -> void:
	if not Net.is_authority():
		_bomb.disarm()
	_hud.add_event("%s désamorcé la bombe" % _has(slot), _roster[slot].team, slot == _my_slot, "bomb")


func _on_bomb_exploded(bomb: Node3D) -> void:
	Net.tell_others("bomb_exploded")
	_end_round(bomb.attackers, "La bombe a explosé")


## On the clients only (the host's bomb has just exploded by itself).
func net_bomb_exploded() -> void:
	_bomb.burst()


## After a death in bomb mode: a team with nobody left loses the round,
## except the attackers once the bomb is planted (it can still go off).
func _check_elimination() -> void:
	if not Net.is_authority() or _phase != Phase.LIVE or _bomb == null:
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
			strip = "Maintiens E pour désamorcer la bombe (%d s)" % (BombScript.KIT_TIME if _player.kit else BombScript.DEFUSE_TIME)
	_hud.set_carrying(strip, "bomb", bar)
	if _phase != Phase.MENU:
		_hud.set_alive(_alive(0).size(), _alive(1).size())
	# Not over the head of its carrier: the line under the score names them.
	_bomb.set_marker_visible(_bomb.state == BombScript.State.PLANTED or (attacking and _bomb.state != BombScript.State.CARRIED))


## Names whoever is under the crosshair, as in CS 1.6: an ally with their health, an
## opponent without it. Through the eyes of an ally, everyone's health shows.
func _name_target() -> void:
	var viewer: Node3D = _player
	var camera: Camera3D = _player.camera
	var watching: bool = not _player.is_alive()
	if watching:
		if _view != View.EYES or not _spectator.current or not is_instance_valid(_spectated):
			return
		viewer = _spectated
		camera = _spectator
	if _hud.is_blind():
		return
	var eye := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(eye, eye - camera.global_basis.z * NAME_RANGE)
	query.exclude = [viewer.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider.is_in_group("combatants"):
		return
	var target: Node3D = hit.collider
	if not target.is_alive() or Smoke.blocks(get_tree(), eye, hit.position):
		return
	var ally: bool = target.team == viewer.team
	_hud.set_target(target.display_name, target.team, ally, target.health if ally or watching else -1)


## Seen by you: red soldiers in your view with a clear line of sight show on the minimap.
func _mark_seen_by_player(delta: float) -> void:
	_sight_check -= delta
	if _sight_check > 0.0 or not _player.is_alive():
		return
	_sight_check = 0.2
	var camera: Camera3D = _player.camera
	if _hud.is_blind():
		return
	var eye := camera.global_position
	var now := Time.get_ticks_msec() / 1000.0
	_seen = 0
	for enemy in _alive(1 - _player.team):
		var point: Vector3 = enemy.aim_point()
		if camera.is_position_behind(point) or eye.distance_to(point) > 60.0 or Smoke.blocks(get_tree(), eye, point):
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, point)
		query.exclude = _player.teammate_rids
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.collider == enemy:
			enemy.spotted_until = now + 1.5
			_seen |= 1 << enemy.slot


# --- Money --------------------------------------------------------------------

## Host: the purse of a player (by peer) or of an AI soldier (peer 0).
func _purse_of(peer: int, team: int, job: int) -> Dictionary:
	var key: Variant = peer if peer != 0 else "%d/%d" % [team, job]
	if not _purses.has(key):
		_purses[key] = Economy.new_purse()
	return _purses[key]


func _purse(slot: int) -> Dictionary:
	return _purse_of(_roster[slot].peer, _roster[slot].team, _roster[slot].job)


## Host: money earned (or lost).
func _pay(slot: int, amount: int) -> void:
	var purse := _purse(slot)
	Economy.earn(purse, amount)
	if _roster[slot].peer != 0:
		Net.tell("money", [slot, purse.money])


## Host: what the round brings to each team. A lost round brings more after
## each other lost in a row; a draw counts as lost, without adding to them.
func _pay_round(winner: int) -> void:
	for team in 2:
		var amount := Economy.WIN
		if team == winner:
			_losses[team] = 0
			if _bomb and _bomb.state == BombScript.State.EXPLODED:
				amount = Economy.WIN_EXPLOSION
		else:
			if winner >= 0:
				_losses[team] += 1
			amount = Economy.loss_reward(_losses[team])
			if _bomb and team == _bomb.attackers \
					and _bomb.state in [BombScript.State.PLANTED, BombScript.State.DEFUSED, BombScript.State.EXPLODED]:
				amount += Economy.PLANTED
		for slot: int in _roster:
			if _roster[slot].team == team:
				_pay(slot, amount)


func net_money(slot: int, money: int) -> void:
	if slot == _my_slot:
		_show_money(money)


func _show_money(money: int) -> void:
	_money = money
	_hud.set_money(money)
	_shop.money = money


## Close enough to where the team starts to buy.
func _in_buy_zone(team: int, where: Vector3, margin := 0.0) -> bool:
	var south := team == (0 if _bomb == null else _attackers())
	for point: Vector3 in (_level.south_spawns if south else _level.north_spawns):
		if point.distance_to(where) < Economy.BUY_DISTANCE + margin:
			return true
	return false


func _can_buy() -> bool:
	return (_phase == Phase.FREEZE or _phase == Phase.LIVE) and _my_slot >= 0 and _buy_left > 0.0 \
		and _player.is_alive() and not _player.busy and _in_buy_zone(_player.team, _player.global_position)


func _update_shop(delta: float) -> void:
	_buy_left = maxf(_buy_left - delta, 0.0)
	var allowed := _can_buy()
	_shop.no_kit = "" if _defends(_player.team) else ("Réservé aux défenseurs" if _bomb else "Seulement en mode Bombe")
	_shop.seconds_left = ceili(_buy_left)
	if _shop.is_open() and not allowed:
		_shop.close()
	_hud.set_shop_hint("%s : acheter, %d s" % [_shop.key_hint(), ceili(_buy_left)] if allowed else "")


## Host: a player (this one included) wants to buy something.
func net_client_buy(peer: int, item: String) -> void:
	if _phase != Phase.FREEZE and _phase != Phase.LIVE:
		return
	for slot: int in _roster:
		if _roster[slot].peer != peer:
			continue
		var body: Variant = _bodies.get(slot)
		var purse := _purse(slot)
		# A little more time and room than the player's own game gives.
		if not is_instance_valid(body) or not body.is_alive() or Net.now() > purse.until + 1.0 \
				or not _in_buy_zone(body.team, body.global_position, 1.5):
			return
		if item == "kit" and not _defends(body.team):
			return
		var old: String = purse.main
		var left := _main_ammo(body)
		if Economy.buy(purse, item):
			if purse.main != old:
				if old != "":
					_drop_weapon(body, old, left, -body.global_basis.z)
				if body != _player:
					body.main_ammo = _full_ammo(item)
			Net.tell("bought", [slot, item, purse.money])
		return


func net_bought(slot: int, item: String, money: int) -> void:
	if slot != _my_slot:
		return
	_show_money(money)
	if _player.is_alive():
		_player.receive(item)
	Sfx.play("buy")
	_shop.refresh()


# --- Weapons on the ground ----------------------------------------------------

func _full_ammo(kind: String) -> Vector2i:
	return Vector2i(PlayerScript.WEAPONS[kind].magazine, PlayerScript.WEAPONS[kind].start)


## Host: magazine and reserve of someone's main weapon.
func _main_ammo(body: Node3D) -> Vector2i:
	var kind: String = _purse(body.slot).main
	if kind == "":
		return Vector2i.ZERO
	if body == _player:
		return _player.main_ammo()
	if not body.human:
		return Vector2i(body.magazine_left(), PlayerScript.WEAPONS[kind].start)
	return body.main_ammo.clamp(Vector2i.ZERO, Vector2i(PlayerScript.WEAPONS[kind].magazine, PlayerScript.WEAPONS[kind].max))


## Host: this main weapon falls beside `body`, on the side of `aside`.
func _drop_weapon(body: Node3D, kind: String, left: Vector2i, aside: Vector3, reach := 0.8) -> void:
	Net.tell("weapon_dropped", [_next_weapon_id, kind, left, _spot_beside(body, aside, reach),
		body.global_position + Vector3(0, 1.1, 0), randf() * TAU])
	_next_weapon_id += 1


## The floor `reach` metres from `body` towards `aside`, short of any wall.
func _spot_beside(body: Node3D, aside: Vector3, reach: float) -> Vector3:
	var chest := body.global_position + Vector3(0, 1.1, 0)
	aside.y = 0.0
	aside = aside.normalized() if aside.length() > 0.01 else Vector3.RIGHT
	var exclude: Array[RID] = []
	for other: Node3D in get_tree().get_nodes_in_group("combatants"):
		exclude.append(other.get_rid())
	for crate: RigidBody3D in _crates:
		exclude.append(crate.get_rid())  # it could move from under the weapon
	var space := get_world_3d().direct_space_state
	var out := PhysicsRayQueryParameters3D.create(chest, chest + aside * (reach + 0.5))
	out.exclude = exclude
	var wall := space.intersect_ray(out)
	var over := chest + aside * (clampf(chest.distance_to(wall.position) - 0.5, 0.0, reach) if wall else reach)
	var down := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 30.0)
	down.exclude = exclude
	var ground := space.intersect_ray(down)
	return ground.position if ground else body.global_position


## You throw what you have in hand: the bomb or your main weapon.
func _throw_away() -> void:
	if _player.current == "bomb":
		Net.drop("bomb")
	elif _player.current == _player.main_weapon:
		Net.drop("main")
	else:
		Sfx.play("empty")


## Host: a player throws their main weapon or the bomb in front of them.
func net_client_drop(peer: int, what: String) -> void:
	var body := _body_of(peer)
	if body == null:
		return
	var ahead := -body.global_basis.z
	if what == "bomb":
		if _bomb and _bomb.state == BombScript.State.CARRIED and _bomb.carrier == body and _bomb.worker != body:
			_bomb.throw_to(_spot_beside(body, ahead, THROW_REACH))
		return
	var kind: String = _purse(body.slot).main
	if what != "main" or kind == "":
		return
	var left := _main_ammo(body)
	_purse(body.slot).main = ""
	var id := _next_weapon_id
	_drop_weapon(body, kind, left, ahead, THROW_REACH)
	if _ground_weapons.has(id):
		_ground_weapons[id].thrown_by = body.slot
	Net.tell("weapon_lost", [body.slot])


func net_weapon_lost(slot: int) -> void:
	if slot == _my_slot:
		_player.lose_main_weapon()


## Host: the living body of a player during a round, or null.
func _body_of(peer: int) -> Node3D:
	if _phase != Phase.FREEZE and _phase != Phase.LIVE:
		return null
	for slot: int in _roster:
		if _roster[slot].peer == peer:
			var body: Variant = _bodies.get(slot)
			return body if is_instance_valid(body) and body.is_alive() else null
	return null


func net_weapon_dropped(id: int, kind: String, left: Vector2i, spot: Vector3, from: Vector3, yaw: float) -> void:
	var lying: Node3D = GroundWeapon.new()
	lying.id = id
	lying.kind = kind
	lying.ammo = left.x
	lying.reserve = left.y
	lying.spot = spot
	lying.from = from
	lying.yaw = yaw
	add_child(lying)
	_ground_weapons[id] = lying
	if _ground_weapons.size() > MAX_GROUND_WEAPONS:
		_remove_ground_weapon(_ground_weapons.keys()[0])


func _remove_ground_weapon(id: int) -> void:
	_ground_weapons[id].queue_free()
	_ground_weapons.erase(id)


## Host: whoever has no main weapon takes the one they walk over.
func _take_touched_weapons() -> void:
	for id: int in _ground_weapons.keys():
		var lying: Node3D = _ground_weapons[id]
		if lying.age < GroundWeapon.SETTLE:
			continue
		for slot: int in _bodies:
			var body: Variant = _bodies[slot]
			if slot == lying.thrown_by:
				if not is_instance_valid(body) or not lying.within(body.global_position, GroundWeapon.TOUCH + 0.3):
					lying.thrown_by = -1
				continue
			if is_instance_valid(body) and body.is_alive() and _purse(slot).main == "" \
					and lying.within(body.global_position, GroundWeapon.TOUCH):
				_give_ground_weapon(lying, slot)
				break


## Host: out of the ground, into the hands of `slot`.
func _give_ground_weapon(lying: Node3D, slot: int) -> void:
	_purse(slot).main = lying.kind
	Net.tell("weapon_taken", [lying.id, slot, lying.kind, Vector2i(lying.ammo, lying.reserve)])


func net_weapon_taken(id: int, slot: int, kind: String, left: Vector2i) -> void:
	if _ground_weapons.has(id):
		_remove_ground_weapon(id)
	var body: Variant = _bodies.get(slot)
	if not is_instance_valid(body) or not body.is_alive():
		return
	if body == _player:
		_player.take_weapon(kind, left.x, left.y)
	else:
		Sfx.play_at("switch", body.global_position)
		if not Net.is_authority():
			return
		if body.human:
			body.main_ammo = left
		else:
			body.take_weapon(kind, left.x)


## The nearest weapon you could take, in place of yours if you have one:
## another kind, or the same with more ammunition.
func _weapon_in_reach() -> Node3D:
	if not (_phase == Phase.LIVE or _phase == Phase.FREEZE) or not _player.is_alive() or _player.busy \
			or _player.in_menu:
		return null
	if _bomb and (_bomb.can_plant(_player) or _bomb.can_defuse(_player)):
		return null  # the same key does that
	var best: Node3D = null
	var mine: Vector2i = _player.main_ammo()
	for id: int in _ground_weapons:
		var lying: Node3D = _ground_weapons[id]
		if not lying.within(_player.global_position, GroundWeapon.REACH) \
				or (lying.kind == _player.main_weapon and lying.ammo + lying.reserve <= mine.x + mine.y):
			continue
		if best == null or lying.spot.distance_to(_player.global_position) < best.spot.distance_to(_player.global_position):
			best = lying
	return best


func _show_weapon_hint() -> void:
	var found := _weapon_in_reach()
	if found and _hud.is_strip_free():
		_hud.set_carrying("%s : prendre %s (%d balles)" % [_shop.use_hint(),
			PlayerScript.WEAPONS[found.kind].the, found.ammo + found.reserve], "")


## Host: a player swaps their main weapon with one on the ground.
func net_client_pick_up(peer: int, id: int) -> void:
	if not (_phase == Phase.LIVE or _phase == Phase.FREEZE) or not _ground_weapons.has(id):
		return
	var lying: Node3D = _ground_weapons[id]
	for slot: int in _roster:
		if _roster[slot].peer != peer:
			continue
		var body: Variant = _bodies.get(slot)
		if not is_instance_valid(body) or not body.is_alive() or not lying.within(body.global_position, GroundWeapon.REACH + 1.0):
			return
		var old: String = _purse(slot).main
		var left := _main_ammo(body)
		_give_ground_weapon(lying, slot)
		if old != "":
			_drop_weapon(body, old, left, -body.global_basis.z)
		return


# --- Orders -------------------------------------------------------------------

## In the fight, with no menu in the way.
func _can_act() -> bool:
	return (_phase == Phase.LIVE or _phase == Phase.FREEZE) and _player.is_alive() and not _player.busy \
		and not _shop.is_open() and not _pause_menu.is_open()


func _order_text(what: String, team: int) -> String:
	match what:
		"follow":
			return "Suivez-moi"
		"hold":
			return "Tenez cet endroit"
		"go":
			if _bomb == null:
				return "Prenez le drapeau"
			return "Attaquez" if _bomb.attackers == team else "Défendez les sites"
	return "Reprenez vos rôles"


func _update_orders_menu(delta: float) -> void:
	_orders_left = maxf(_orders_left - delta, 0.0) if _can_act() else 0.0
	var lines := []
	if _orders_left > 0.0:
		var current: String = _orders[_player.team].get("what", "")
		for i in ORDERS.size():
			var text: String = RADIO[SAYINGS[i]] if _radio_open else _order_text(ORDERS[i], _player.team)
			lines.append([ORDER_BUTTON_NAMES[i] if Shell._gamepad else str(i + 1), text,
				not _radio_open and current != "" and ORDERS[i] == current])
	_hud.set_orders(lines, "Radio" if _radio_open else "Ordres à tes soldats")


## To the soldiers of your team; the place to hold is the one you look at.
func _give_order(what: String) -> void:
	Net.give_order(what, _looked_at() if what == "hold" else _player.global_position)


## The place you look at, this side of a wall (or where you are, if it is too far).
func _looked_at() -> Vector3:
	var eye: Vector3 = _player.camera.global_position
	var ahead: Vector3 = -_player.camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(eye, eye + ahead * ORDER_RANGE)
	query.exclude = _player.teammate_rids + [_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position - ahead * 0.5 if hit else _player.global_position


## Host: a player gives an order to the AI soldiers of their team.
func net_client_order(peer: int, what: String, spot: Vector3) -> void:
	var body := _body_of(peer)
	if body == null or not ORDERS.has(what):
		return
	spot = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, spot)
	Net.tell("order_given", [body.slot, what, spot])
	_brief_team(body.team)
	_acknowledge(body)


func net_order_given(slot: int, what: String, spot: Vector3) -> void:
	var team: int = _roster[slot].team
	_orders[team] = {"what": what, "slot": slot, "spot": spot} if what != "" else {}
	if team != _player.team:
		return
	var by := "" if slot == _my_slot else "%s : " % _roster[slot].name
	_hud.add_event(by + _order_text(what, team), team, slot == _my_slot, "order")
	Sfx.play("bomb_pickup")
	if what == "hold":
		_show_order_spot(spot)


## A ring on the ground for a few seconds: the place to hold.
func _show_order_spot(spot: Vector3) -> void:
	var shape := TorusMesh.new()
	shape.inner_radius = 0.9
	shape.outer_radius = 1.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = HudScript.CanvasScript.AMBER
	var ring := MeshInstance3D.new()
	ring.mesh = shape
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = spot + Vector3(0, 0.05, 0)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE, 0.3).from(Vector3(2.5, 1.0, 2.5)).set_ease(Tween.EASE_OUT)
	tween.tween_interval(2.5)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(ring.queue_free)


## Host: every AI soldier of the team still alive gets its role and orders again.
func _brief_team(team: int) -> void:
	for slot: int in _roster:
		if _roster[slot].team == team and is_instance_valid(_bodies.get(slot)) and _bodies[slot].is_alive():
			_brief(slot)


## The bomb is planted: everyone knows what to do.
func _forget_orders() -> void:
	for team in 2:
		if not _orders[team].is_empty():
			_orders[team] = {}
			if Net.is_authority():
				_brief_team(team)


# --- Radio --------------------------------------------------------------------

func _say(what: String) -> void:
	Net.say(what, _looked_at() if what == "enemy" else _player.global_position)


## Host: a player speaks to their team. The soldiers listen: those close by
## come and look.
func net_client_radio(peer: int, what: String, spot: Vector3) -> void:
	var body := _body_of(peer)
	if body == null or not body.is_alive() or not SAYINGS.has(what) or not _radio_free(body.slot, RADIO_PLAYER_WAIT):
		return
	spot = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, spot)
	_radio_said[[body.team, what]] = Time.get_ticks_msec() / 1000.0
	Net.tell("radio", [body.slot, what, spot])
	if what != "enemy" and what != "help":
		return
	if what == "enemy":
		SoldierScript.intel_spot[body.team] = spot
		SoldierScript.intel_time[body.team] = Time.get_ticks_msec() / 1000.0
	var reach := ENEMY_CALL_RANGE if what == "enemy" else HELP_CALL_RANGE
	for soldier in _soldiers_of(body.team):
		if soldier.global_position.distance_to(spot) < reach:
			soldier.called(spot)
	if what == "help":
		_acknowledge(body, reach)


## Host: an AI soldier has something to say, if the radio isn't busy.
func _on_soldier_radio(who: Node3D, what: String, spot: Vector3) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _radio_said.get([who.team, what], -100.0) < RADIO_SAME_WAIT:
		return
	if _phase == Phase.LIVE and _radio_free(who.slot, RADIO_WAIT, "team%d" % who.team):
		_radio_said[[who.team, what]] = now
		Net.tell("radio", [who.slot, what, spot])


## Whether `slot` can speak now; if so, it does.
func _radio_free(slot: int, wait: float, team_key := "") -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _radio_times.get(slot, -100.0) < wait \
			or (team_key != "" and now - _radio_times.get(team_key, -100.0) < RADIO_TEAM_WAIT):
		return false
	_radio_times[slot] = now
	if team_key != "":
		_radio_times[team_key] = now
	return true


func _soldiers_of(team: int) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for slot: int in _roster:
		var body: Variant = _bodies.get(slot)
		if _roster[slot].team == team and _roster[slot].peer == 0 and is_instance_valid(body) and body.is_alive():
			found.append(body)
	return found


## Host: the soldier closest to `by` answers, after a moment.
func _acknowledge(by: Node3D, reach := INF) -> void:
	var closest: Node3D = null
	for soldier in _soldiers_of(by.team):
		var distance := soldier.global_position.distance_to(by.global_position)
		if distance < reach:
			reach = distance
			closest = soldier
	if closest == null:
		return
	await get_tree().create_timer(0.7, false).timeout
	if is_instance_valid(closest) and closest.is_alive() and (_phase == Phase.LIVE or _phase == Phase.FREEZE):
		Net.tell("radio", [closest.slot, "roger", closest.global_position])


func net_radio(slot: int, what: String, spot: Vector3) -> void:
	if not _roster.has(slot) or _roster[slot].team != _player.team or not RADIO.has(what):
		return
	var text: String = RADIO[what]
	var place := ""
	if RADIO_PLACES.has(what):
		place = _place_name(spot)
		if place != "":
			text += " (%s)" % place
		_minimap.ping(spot, what == "enemy")
	_hud.add_radio("Toi" if slot == _my_slot else _roster[slot].name, text, _player.team)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _radio_heard.get(what, -100.0) >= RADIO_ECHO:
		_radio_heard[what] = now
		Sfx.speak(slot % TEAM_SIZE, what)


## The objective close to that place, or "".
func _place_name(spot: Vector3) -> String:
	if _bomb != null:
		for i in _level.bomb_sites.size():
			if spot.distance_to(_level.bomb_sites[i]) < PLACE_RANGE:
				return "site %s" % BombScript.SITE_NAMES[i]
		return ""
	for team in 2:
		if spot.distance_to(_level.flag_bases[team]) < PLACE_RANGE:
			return "notre base" if team == _player.team else "leur base"
	return ""


# --- Scoreboard ---------------------------------------------------------------

## A player keeps their line when they change teams, an AI soldier when its
## slot changes.
func _stats_key(entry: Dictionary) -> String:
	return str(entry.peer) if entry.peer != 0 else "%d/%d" % [entry.team, entry.job]


func _stats_of(entry: Dictionary) -> Array:
	return _stats.get_or_add(_stats_key(entry), [0, 0])


## Shown while its key is held, and at the end of the match.
func _update_board() -> void:
	var held: bool = Input.is_action_pressed("scoreboard") and not _shop.is_open() and not _pause_menu.is_open()
	if _roster.is_empty() or not (held or _phase == Phase.MATCH_END):
		_hud.set_board([])
		return
	var teams := [[], []]
	for slot: int in _roster:
		var entry: Dictionary = _roster[slot]
		var body: Variant = _bodies.get(slot)
		var alive: bool = is_instance_valid(body) and body.is_alive()
		var note := ""
		if alive and _bomb and _bomb.attackers == _player.team and _bomb.state == BombScript.State.CARRIED and _bomb.carrier == body:
			note = "Bombe"
		for flag in _flags:
			if alive and flag.state == FlagScript.State.CARRIED and flag.carrier == body:
				note = "Drapeau"
		var stats := _stats_of(entry)
		teams[entry.team].append({"name": entry.name, "kills": stats[0], "deaths": stats[1], "alive": alive,
			"mine": slot == _my_slot, "note": note, "slot": slot})
	for lines: Array in teams:
		lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return [-a.kills, a.deaths, a.slot] < [-b.kills, b.deaths, b.slot])
	_hud.set_board(teams)


# --- Network ------------------------------------------------------------------

## Host: the players on other machines who are alive.
func _living_puppets() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for slot: int in _bodies:
		if _roster[slot].peer > 1 and is_instance_valid(_bodies[slot]) and _bodies[slot].is_alive():
			found.append(_bodies[slot])
	return found


func _puppet_of(peer: int) -> Node3D:
	for body in _living_puppets():
		if body.peer == peer:
			return body
	return null


## Many times a second: a client sends what it does, the host where everyone is.
func _synchronize(delta: float) -> void:
	_frame += 1
	if not Net.hosting:
		for i in _crates.size():
			_crates[i].transform = _crates[i].transform.interpolate_with(_crate_spots[i], minf(delta * 12.0, 1.0))
		if _frame % SEND_EVERY == 0 and _my_slot >= 0 and _player.is_alive():
			var flags := (PuppetScript.CROUCHED if _player.crouched else 0) | (PuppetScript.USING if _using else 0) \
				| (PuppetScript.PRIMED if _player.primed else 0)
			Net.send_state(_roster[_my_slot].life, _player.global_position, _player.rotation.y, _player.camera.rotation.x,
				flags, PlayerScript.ORDER.find(_player.current), _seen, _player.main_ammo())
		return
	if _frame % SEND_EVERY == 0:
		_send_snapshot()
	if _frame % CRATES_EVERY == 0:
		_send_crates()


func _send_snapshot() -> void:
	var now := Net.now()
	var worker := -1
	var progress := 0.0
	var fuse := 0.0
	if _bomb:
		worker = _bomb.worker.slot if is_instance_valid(_bomb.worker) else -1
		progress = _bomb.progress
		fuse = _bomb.fuse_left
	var bodies := PackedFloat32Array()
	for slot: int in _bodies:
		var body: Node3D = _bodies[slot] if is_instance_valid(_bodies[slot]) else null
		if body == null or not body.is_alive():
			continue
		var pitch := 0.0
		var crouched := false
		var primed: bool = body.human and body.primed
		if body.human:
			pitch = body.camera.rotation.x if body == _player else body.pitch
			crouched = body.crouched
		else:
			pitch = body.look_pitch()
		var weapon: String = body.current if body.human else body.weapon
		bodies.append_array([slot, body.global_position.x, body.global_position.y, body.global_position.z,
			body.rotation.y, pitch, (PuppetScript.CROUCHED if crouched else 0) | (PuppetScript.SPOTTED if body.spotted_until > now else 0) \
				| (PuppetScript.PRIMED if primed else 0),
			PlayerScript.ORDER.find(weapon), body.health])
	var grenades := PackedFloat32Array()
	for grenade: Node3D in get_tree().get_nodes_in_group("grenades"):
		if not grenade.is_queued_for_deletion():
			# Ids small enough to be exact in 32 bits.
			grenades.append_array([grenade.get_instance_id() % 1000003, grenade.global_position.x, grenade.global_position.y, grenade.global_position.z,
				Economy.THROWN.keys().find(grenade.kind)])
	Net.send_snapshot(PackedFloat32Array([_round, _phase, _timer, worker, progress, fuse]), bodies, grenades)


## Client: where everyone is, on the host's machine.
func net_snapshot(time: float, header: PackedFloat32Array, bodies: PackedFloat32Array, grenades: PackedFloat32Array) -> void:
	if header.size() != 6 or int(header[0]) != _round:
		return  # sent before the round that has just started here
	if int(header[1]) == _phase and absf(_timer - header[2]) > 0.15:
		_timer = header[2]
	if _bomb:
		var worker: Variant = _bodies.get(int(header[3]))
		_bomb.worker = worker if is_instance_valid(worker) and worker.is_alive() else null
		_bomb.progress = header[4]
		if _bomb.state == BombScript.State.PLANTED:
			_bomb.fuse_left = header[5]
	var now := Net.now()
	for i in range(0, bodies.size() - 8, 9):
		var body: Variant = _bodies.get(int(bodies[i]))
		if not is_instance_valid(body) or not body.is_alive():
			continue
		var flags := int(bodies[i + 6])
		if flags & PuppetScript.SPOTTED:
			body.spotted_until = maxf(body.spotted_until, now + 0.3)
		if body == _player:
			continue
		body.follow(time, Vector3(bodies[i + 1], bodies[i + 2], bodies[i + 3]), bodies[i + 4], bodies[i + 5], flags, int(bodies[i + 7]))
		body.health = maxi(int(bodies[i + 8]), 1)  # dying is an event of its own
	var flying := {}
	for i in range(0, grenades.size() - 4, 5):
		var id := int(grenades[i])
		var at := Vector3(grenades[i + 1], grenades[i + 2], grenades[i + 3])
		flying[id] = true
		if not _shown_grenades.has(id):
			var shown := Models.build_grenade(Economy.THROWN.keys()[clampi(int(grenades[i + 4]), 0, 2)])
			add_child(shown)
			shown.global_position = at
			_shown_grenades[id] = shown
		else:
			var tween := create_tween()
			tween.tween_property(_shown_grenades[id], "global_position", at, SEND_EVERY / 60.0)
	for id: int in _shown_grenades.keys():
		if not flying.has(id):
			_shown_grenades[id].queue_free()
			_shown_grenades.erase(id)


## Host: the crates that moved since the clients last heard of them.
func _send_crates() -> void:
	var all := _crate_spots.size() != _crates.size()
	if all:
		_crate_spots.resize(_crates.size())
	var moved := []
	for i in _crates.size():
		var spot := _crates[i].transform
		if all or spot.origin.distance_to(_crate_spots[i].origin) > 0.01 \
				or spot.basis.get_rotation_quaternion().angle_to(_crate_spots[i].basis.get_rotation_quaternion()) > 0.01:
			_crate_spots[i] = spot
			moved.append_array([i, spot])
	if not moved.is_empty():
		Net.tell_others("crates", [moved])


func net_crates(moved: Array) -> void:
	for i in range(0, moved.size() - 1, 2):
		if moved[i] < _crate_spots.size():
			_crate_spots[moved[i]] = moved[i + 1]


## Host: what a client does.
func net_state(peer: int, time: float, life: int, at: Vector3, yaw: float, pitch: float, flags: int, weapon: int, seen: int, main_ammo: Vector2i) -> void:
	var body := _puppet_of(peer)
	if body == null or body.life != life:
		return
	body.main_ammo = main_ammo
	body.follow(time, at, yaw, pitch, flags, weapon)
	var until := Net.now() + 0.3
	for slot: int in _bodies:
		if seen & (1 << slot) and is_instance_valid(_bodies[slot]) and _bodies[slot].team != body.team:
			_bodies[slot].spotted_until = maxf(_bodies[slot].spotted_until, until)


func net_client_shot(peer: int, weapon: int, from: Vector3, velocity: Vector3) -> void:
	var body := _puppet_of(peer)
	var thrown: bool = weapon >= 0 and weapon < PlayerScript.ORDER.size() and Economy.THROWN.has(PlayerScript.ORDER[weapon])
	if body and thrown:
		# Gone from their hands, even if it comes too late to count.
		var counted: String = Economy.THROWN[PlayerScript.ORDER[weapon]]
		if body.purse[counted] <= 0:
			return
		body.purse[counted] -= 1
	if body == null or _phase != Phase.LIVE or weapon < 0 or weapon >= PlayerScript.ORDER.size() \
			or from.distance_to(body.global_position) > 5.0:
		return
	var kind: String = PlayerScript.ORDER[weapon]
	if not thrown and velocity.length() > PlayerScript.WEAPONS[kind].get("speed", 1.0) * 1.01:
		return
	if thrown:
		GrenadeScript.throw(body, from, velocity.limit_length(PlayerScript.THROW_SPEED + 10.0), kind)
	elif (Economy.is_main(kind) and _purse(body.slot).main != kind) or (Economy.is_side(kind) and _purse(body.slot).side != kind):
		return
	elif PlayerScript.WEAPONS[kind].has("damage"):
		# Each shot (or pellet) can be followed by one hit (see net_client_hit).
		var damage: int = PlayerScript.WEAPONS[kind].damage
		body.shots[damage] = body.shots.get(damage, 0) + int(PlayerScript.WEAPONS[kind].get("pellets", 1))
	net_shot(body.slot, weapon, from, velocity)
	Net.send_shot(body.slot, weapon, from, velocity, peer)


func net_client_hit(peer: int, slot: int, damage: int, headshot: bool, direction: Vector3, zone: int, share: float) -> void:
	var attacker := _puppet_of(peer)
	var body: Node3D = _bodies.get(slot) if is_instance_valid(_bodies.get(slot)) else null
	if attacker == null or body == null or body == attacker or not body.is_alive() or attacker.shots.get(damage, 0) <= 0:
		return
	attacker.shots[damage] -= 1
	body.hit_by = ""
	# No two weapons do the same damage: this tells which one it was.
	var pierce := 0.5
	for kind: String in PlayerScript.WEAPONS:
		if PlayerScript.WEAPONS[kind].get("damage", 0) == damage:
			pierce = PlayerScript.WEAPONS[kind].pierce
			body.hit_by = kind
	body.hit_zone = zone
	body.hit_share = share
	if body == _player:
		_player.take_damage(damage, attacker, headshot, pierce)
	else:
		body.take_damage(damage, headshot, direction, attacker, pierce)


## Someone on another machine shoots: seen and heard here, without harm.
func net_shot(slot: int, weapon: int, from: Vector3, velocity: Vector3) -> void:
	var body: Variant = _bodies.get(slot)
	if not is_instance_valid(body) or body == _player or weapon < 0 or weapon >= PlayerScript.ORDER.size():
		return
	var stats: Dictionary = PlayerScript.WEAPONS[PlayerScript.ORDER[weapon]]
	if not stats.has("speed"):
		if stats.has("throw"):
			body.show_throw()
		Sfx.play_at("knife_swing", from)
		return
	if velocity.length() < 1.0:
		return
	ProjectileScript.shoot(body, PlayerScript.ORDER[weapon], stats, from, velocity, true)
	Sfx.play_at(stats.sound, from)


func net_health(health: int, armor: int) -> void:
	if health > 0:
		_player.set_gear(armor, _player.helmet, _player.kit)
		_player.set_health(health)


func net_hit_marker(headshot: bool, killed: bool) -> void:
	_player.notify_hit(headshot, killed)


func net_grenade_exploded(at: Vector3) -> void:
	Sfx.play_at("explosion", at, 1.35)
	Explosion.fireball(self, at + Vector3(0, 0.3, 0), false)
	# Those close by are stunned: you on your machine, the soldiers on the host.
	if _player.is_alive():
		_player.daze(Explosion.stun(get_tree(), at, _player.head_point()))
	if not Net.is_authority():
		return
	for soldier: Node3D in get_tree().get_nodes_in_group("soldiers"):
		if soldier.has_method("daze"):
			soldier.daze(Explosion.stun(get_tree(), at, soldier.head_point()))


## A flash went off: dazzles everyone who sees it, whichever their team.
func net_flash_popped(at: Vector3) -> void:
	Sfx.play_at("flash", at)
	Explosion.glint(self, at)
	if _player.is_alive():
		var glare := GrenadeScript.glare(get_tree(), at, _player.camera.global_position, -_player.camera.global_basis.z)
		if glare > 0.05:
			_hud.blind(glare)
			if glare > 0.35:
				Sfx.play("ringing")
	if not Net.is_authority():
		return
	for soldier: Node3D in get_tree().get_nodes_in_group("soldiers"):
		if soldier.has_method("blind"):
			var glare := GrenadeScript.glare(get_tree(), at, soldier.head_point(), -soldier.global_basis.z)
			if glare > 0.15:
				soldier.blind(glare * 3.2)


func net_smoke_popped(at: Vector3) -> void:
	Sfx.play_at("smoke", at)
	Smoke.spread(self, at)


## Host: a player is gone. Their body falls; an AI soldier takes their place
## when they would have come back.
func _on_player_left(peer: int) -> void:
	if _phase == Phase.MENU:
		return
	for slot: int in _roster:
		if _roster[slot].peer == peer:
			Net.tell("player_left", [slot])
	var body := _puppet_of(peer)
	if body:
		body.hit_by = ""
		body.take_damage(1000)


func net_player_left(slot: int) -> void:
	_hud.add_event("%s a quitté la partie" % _roster[slot].name, _roster[slot].team, false, "kill")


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
	if Net.hosting:
		Net.start_match(mode, map)
		return
	_next_mode = mode
	get_tree().paused = false
	get_tree().reload_current_scene()


## Back to the start screen, to pick the mode and the map again.
func _change_mode() -> void:
	if Net.hosting:
		Net.to_lobby()
		return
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
	_add_action("walk", [_key(KEY_SHIFT)])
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
	_add_action("buy", [_key(KEY_B), _joy_button(JOY_BUTTON_DPAD_UP)])
	_add_action("drop", [_key(KEY_X), _joy_button(JOY_BUTTON_DPAD_DOWN)])
	_add_action("orders", [_key(KEY_V), _joy_button(JOY_BUTTON_DPAD_LEFT)])
	_add_action("radio", [_key(KEY_T), _joy_button(JOY_BUTTON_DPAD_RIGHT)])
	_add_action("scoreboard", [_key(KEY_TAB), _joy_button(JOY_BUTTON_BACK)])
	_add_action("weapon_next", [_mouse_button(MOUSE_BUTTON_WHEEL_DOWN), _joy_button(JOY_BUTTON_Y)])
	_add_action("weapon_prev", [_mouse_button(MOUSE_BUTTON_WHEEL_UP)])
	# Godot gives the menus no gamepad button to confirm or go back.
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var event := _joy_button(pair[1])
		if not InputMap.action_has_event(pair[0], event):
			InputMap.action_add_event(pair[0], event)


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
	_environment = env
	_sky = sky_material

	# Warm low sun: long, soft-edged shadows.
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.5
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = SHADOW_DISTANCE
	add_child(sun)


## The desert has a higher, brighter sun and dust in the air.
func _light_map() -> void:
	var desert := LevelScript.theme_of(map) == "desert"
	_sun.rotation_degrees.x = -52.0 if desert else -38.0
	_sun.light_energy = 1.9 if desert else 1.5
	_sky.sky_horizon_color = Color(0.86, 0.76, 0.6) if desert else Color(0.78, 0.72, 0.66)
	_environment.fog_light_color = Color(0.82, 0.71, 0.54) if desert else Color(0.7, 0.68, 0.66)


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
			_crates.append(_make_box(Vector3.ONE, spot + offset, color, true))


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
	_player.fired.connect(func(kind: String, from: Vector3, velocity: Vector3) -> void:
		if Economy.THROWN.has(kind) and Net.is_authority():
			_purse(_player.slot)[Economy.THROWN[kind]] -= 1
		Net.send_shot(_player.slot, PlayerScript.ORDER.find(kind), from, velocity))
	_player.ammo_changed.connect(_hud.set_ammo)
	_player.hit_landed.connect(_hud.show_hit)
	_player.weapon_changed.connect(_hud.set_weapon)
	_player.scope_changed.connect(_hud.set_scoped)
	_player.gear_changed.connect(_hud.set_gear)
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
	if Net.is_authority():
		_on_combatant_died(_player, _player.killed_by, _player.killed_by_headshot)


## You died: who did it, and until you are back, you watch your allies.
func _show_my_death(killer_name: String, killer_team: int, teamkill: bool) -> void:
	_hud.blind(0.0)
	_player.collision_layer = 0  # the body no longer stops shots or soldiers
	if teamkill:
		_hud.flash_message("Tu es mort", "Tir allié de %s" % killer_name, 2.0, HudScript.TONE_WARNING)
	elif killer_name != "":
		_hud.flash_message("Tu es mort", "Tué par %s" % killer_name, 2.0, killer_team)
	else:
		_hud.flash_message("Tu es mort", "", 2.0, HudScript.TONE_RED)
	Sfx.announce("announce_you_died")
	# Dying breaks the streak: the next elimination counts as the first again.
	_streak = 0
	_last_kill_time = -100.0
	_player.busy = false
	if _bomb == null and _phase == Phase.LIVE:
		_my_respawn = respawn_delay
		_hud.set_respawn_in(ceili(respawn_delay))
	if _phase != Phase.LIVE or respawn_delay > 0.0 or _bomb:
		_spectate_next()


# --- Spectating ---------------------------------------------------------------

func _spectate_next(step := 1) -> void:
	if _player.is_alive():
		return
	var allies := _alive(_player.team)
	if allies.is_empty():
		_spectated = null
		_spectator.current = true  # keep looking from where we were
		_hud.set_spectating(HudScript.NOBODY)
		return
	var at := allies.find(_spectated)
	_spectated = allies[posmod(at + step, allies.size()) if at >= 0 else 0]
	_view_place = Vector3.INF
	_view_angles = Vector2(_spectated.rotation.y, VIEW_PITCH)
	_spectator.current = true
	_show_spectated()


func _show_spectated() -> void:
	_hud.set_spectating(_spectated.display_name, VIEW_NAMES[_view], _view == View.EYES)


func _turn_view(amount: Vector2) -> void:
	if _view != View.AROUND:
		return
	_view_angles.x = wrapf(_view_angles.x - amount.x, -PI, PI)
	_view_angles.y = clampf(_view_angles.y + (amount.y if Settings.invert_y else -amount.y), -1.4, 1.2)


func _update_spectator(delta: float) -> void:
	for hidden in _unseen:
		if is_instance_valid(hidden[0]):
			hidden[0].layers = hidden[1]
	_unseen.clear()
	var watching := _spectator.current and is_instance_valid(_spectated)
	if _view_gun:
		_view_gun.visible = watching and _view == View.EYES
	if not watching:
		return
	var there := _spectated.global_position
	if not _view_place.is_finite() or _view_place.distance_to(there) > 3.0:
		_view_place = there
	_view_place = _view_place.lerp(there, 1.0 - exp(-delta * 25.0))
	if _view == View.EYES:
		_look_through_eyes(delta)
		return
	_spectator.fov = 80.0
	if _view == View.BEHIND:
		var ease_in := 1.0 - exp(-delta * 10.0)
		_view_angles = Vector2(lerp_angle(_view_angles.x, _spectated.rotation.y, ease_in), lerpf(_view_angles.y, VIEW_PITCH, ease_in))
	elif not _player.in_menu:
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_turn_view(stick * _player.gamepad_look_speed * Settings.stick_sensitivity * delta)
	var target := _view_place + Vector3(0, 1.5, 0)
	var facing := Basis.from_euler(Vector3(_view_angles.y, _view_angles.x, 0))
	# Don't put the camera inside a wall: stop short of whatever is in the way.
	var query := PhysicsRayQueryParameters3D.create(target, target + facing.z * (VIEW_DISTANCE + 0.3))
	query.exclude = _player.teammate_rids + [_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var room := maxf(target.distance_to(hit.position) - 0.3, 0.1) if hit else VIEW_DISTANCE
	_view_back = minf(lerpf(_view_back, VIEW_DISTANCE, 1.0 - exp(-delta * 8.0)), room)
	_spectator.global_transform = Transform3D(facing, target + facing.z * _view_back)


## The camera in the head of the ally, who is left out of the picture (but
## keeps their shadow), with their weapon in front of it.
func _look_through_eyes(delta: float) -> void:
	var working: bool = _bomb != null and _bomb.worker == _spectated
	var ease_in := 1.0 - exp(-delta * 18.0)
	var pitch: float = _spectated.pitch if "pitch" in _spectated else _spectated.look_pitch()
	_view_angles = Vector2(lerp_angle(_view_angles.x, _spectated.rotation.y, ease_in), lerpf(_view_angles.y, pitch, ease_in))
	var height: float = PlayerScript.CROUCH_EYE_HEIGHT if working else _spectated.head_point().y - _spectated.global_position.y
	_spectator.fov = Settings.fov
	_spectator.global_transform = Transform3D(Basis.from_euler(Vector3(_view_angles.y, _view_angles.x, 0)),
		_view_place + Vector3(0, height, 0))
	for part: VisualInstance3D in _spectated.find_children("*", "VisualInstance3D", true, false):
		_unseen.append([part, part.layers])
		part.layers = PlayerScript.Models.BODY_LAYER

	var kind: String = _spectated.current if "current" in _spectated else _spectated.weapon
	if working and _bomb.carrier == _spectated:
		kind = "bomb"
	if _view_gun_of != [kind, _spectated.color]:
		_view_gun_of = [kind, _spectated.color]
		if _view_gun:
			_view_gun.queue_free()
		_view_gun = PlayerScript.Models.build_weapon(kind, _spectated.color)
		_spectator.add_child(_view_gun)
	var stats: Dictionary = PlayerScript.WEAPONS[kind]
	_hud.set_watched_weapon(kind)
	# Jumps back with each shot, like yours.
	var since: float = (Time.get_ticks_msec() - int(_spectated.get_meta("shot_at", -100000))) / 1000.0
	var kick: float = stats.get("kick", 0.0) * exp(-since * 12.0)
	_view_gun.position = stats.rest + Vector3(0, 0, kick)
	_view_gun.rotation = stats.get("tilt", Vector3.ZERO) + Vector3(kick * 2.0, 0, 0)

