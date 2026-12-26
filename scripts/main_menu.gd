extends "res://scripts/menu_shell.gd"
## Start screen: the match to play (mode, map and opponents, the last ones
## offered first) under a scale model of the map picked, the local network, the
## preferences and the controls, and under the bar the news of a new version
## of the game (see update_banner.gd). In a network game it becomes the lobby.
## Shortcuts: 1 and 2 for the mode, C for the map.

signal chosen(mode: String)
signal map_chosen(map: String)
signal quit_requested

const NetPage := preload("res://scripts/net_page.gd")
const LobbyPage := preload("res://scripts/lobby_page.gd")
const Stage := preload("res://scripts/menu_stage.gd")
const MapPictures := preload("res://scripts/map_pictures.gd")
const Level := preload("res://scripts/level.gd")
const UpdateBanner := preload("res://scripts/update_banner.gd")
## Pages with the scale model behind them.
const ON_STAGE := ["play", "lobby"]
## Before the real arena, hidden behind the menu, stops being drawn: long
## enough for the graphics card to get ready for it.
const WARM_UP := 1.0

var map := Level.DEFAULT_MAP
var mode := "ctf"

var _stage: Stage
var _update: UpdateBanner
var _done := false
var _options := {}  # see Kit.match_deck
var _mode_title: Label
var _rules: Label


func _ready() -> void:
	layer = 9
	super()
	mode = Settings.last_mode if Kit.MODES.has(Settings.last_mode) else "ctf"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(MapPictures.new())
	get_tree().create_timer(WARM_UP).timeout.connect(_hide_arena)
	_update = UpdateBanner.new()
	_update.allowed = false
	_update.focus_dropped.connect(_focus_first)
	add_band(_update)
	Net.lobby_changed.connect(_on_lobby_changed)
	if Net.online and not Net.players.is_empty():
		_on_lobby_changed()
		return
	set_title("Fivefold")
	add_page("play", "Jouer", _play_page)
	add_page("network", "Réseau local", _network_page)
	add_common_pages()
	add_action("Quitter le jeu", func() -> void: quit_requested.emit())
	open_page("play" if Net.farewell == "" else "network")
	_update.allowed = true
	Updater.menu_open = true


func _hide_arena() -> void:
	if is_inside_tree() and not _done:
		get_viewport().disable_3d = true


func _exit_tree() -> void:
	Updater.menu_open = false
	get_viewport().disable_3d = false


func _build_background() -> void:
	super()
	_stage = Stage.new()
	_stage.map = map
	_stage.mode = mode
	root.add_child(_stage)


func _on_page(id: String) -> void:
	_stage.visible = ON_STAGE.has(id)
	_stage.centred = id == "lobby"


func _process(_delta: float) -> void:
	var in_lobby := Net.online and not Net.players.is_empty()
	_stage.mode = Net.lobby_mode if in_lobby else mode
	_stage.map = Net.lobby_map if in_lobby else map


# --------------------------------------------------------------------- play --

func _play_page() -> Control:
	var box := Kit.column(18)
	_mode_title = Kit.heading("", 52)
	_mode_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules = Kit.paragraph("", 0, Kit.TEXT)
	for text: Label in [_mode_title, _rules, Kit.paragraph("5 contre 5, première équipe à 5 manches gagnées.")]:
		text.custom_minimum_size.x = 372
		text.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(text)
	_options = Kit.match_deck(_pick_mode, _pick_map, func(skill: String) -> void: Settings.change(&"last_skill", skill), _start)
	box.set_meta("deck", _options.root)
	box.set_meta("first_focus", _options.start)
	_options.maps[map].button_pressed = true
	_options.skills[Kit.Skills.known(Settings.last_skill)].button_pressed = true
	_pick_mode(mode)
	return box


func _pick_mode(picked: String) -> void:
	mode = picked
	_options.modes[mode].button_pressed = true
	_mode_title.text = Kit.MODES[mode].name
	_rules.text = Kit.MODES[mode].text


func _pick_map(picked: String) -> void:
	map = picked
	_options.maps[map].button_pressed = true


## Only the first press counts. The button answers first: building the arena
## takes a moment.
func _start() -> void:
	if _done:
		return
	_done = true
	_options.start_title.text = "Préparation…"
	for i in 2:
		await get_tree().process_frame
	map_chosen.emit(map)
	Settings.change(&"last_mode", mode)
	Settings.change(&"last_map", map)
	get_viewport().disable_3d = false
	chosen.emit(mode)


# ------------------------------------------------------------------ network --

func _network_page() -> Control:
	var made := NetPage.new()
	made.map = map
	made.mode = mode
	return made


## In a lobby (just now, or back from a match): the menu becomes the lobby.
func _on_lobby_changed() -> void:
	if not Net.online or Net.players.is_empty() or _builders.has("lobby"):
		return
	# No restart here: it would throw the players out of the lobby.
	Updater.menu_open = false
	_update.allowed = false
	clear_entries()
	set_title("Salon")
	add_page("lobby", "Équipes", func() -> Control: return LobbyPage.new())
	add_common_pages()
	add_action("Fermer la partie" if Net.hosting else "Quitter le salon", _ask_leave)
	open_page("lobby")


func _ask_leave() -> void:
	if Net.hosting:
		if Net.players.size() == 1:
			Net.leave()
			return
		ask("Fermer la partie ?", "Tous les joueurs du salon seront déconnectés.", "Fermer la partie", Net.leave)
	else:
		ask("Quitter le salon ?", "Tu pourras le rejoindre tant que l'hôte le garde ouvert.", "Quitter le salon", Net.leave)


# -------------------------------------------------------------------- input --

func _back() -> void:
	if _builders.has("lobby"):
		if page == "lobby":
			_ask_leave()
		else:
			open_page("lobby")
	elif page == "network" and Net.online:
		Net.cancel_join()
	elif page != "play":
		open_page("play")


func _unhandled_input(event: InputEvent) -> void:
	if page == "play" and not _done and not _asking and event is InputEventKey and event.pressed and not event.echo:
		var modes := Kit.MODES.keys()
		for i in modes.size():
			if event.is_action_pressed("weapon_%d" % (i + 1)):
				get_viewport().set_input_as_handled()
				_pick_mode(modes[i])
				return
		if event.physical_keycode == KEY_C:
			get_viewport().set_input_as_handled()
			var ids := Level.MAPS.keys()
			_pick_map(ids[(ids.find(map) + 1) % ids.size()])
			return
	super(event)
