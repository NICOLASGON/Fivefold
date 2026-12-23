extends "res://scripts/menu_shell.gd"
## Start screen: the match to play (mode and map, the last ones offered
## first), the local network, the preferences and the controls, beside the
## arena itself, which shows the map and the objectives picked. In a network
## game it becomes the lobby. Shortcuts: 1 and 2 for the mode, C for the map.

signal chosen(mode: String)
signal map_chosen(map: String)
signal quit_requested

const NetPage := preload("res://scripts/net_page.gd")
const LobbyPage := preload("res://scripts/lobby_page.gd")
const ArenaMarkers := preload("res://scripts/arena_markers.gd")
const Level := preload("res://scripts/level.gd")

var map := Level.DEFAULT_MAP
var mode := "ctf"
## The arena behind the menu.
var level: Node3D:
	set(value):
		level = value
		if _markers:
			_markers.level = value

var _markers: Control
var _built_map := ""  # the one main.gd has built
var _done := false
var _mode_buttons := {}
var _map_buttons := {}
var _skill_buttons := {}
var _rules: Label


func _ready() -> void:
	layer = 9
	super()
	_built_map = map
	mode = Settings.last_mode if Kit.MODES.has(Settings.last_mode) else "ctf"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.lobby_changed.connect(_on_lobby_changed)
	if Net.online and not Net.players.is_empty():
		_on_lobby_changed()
		return
	set_title("FpsGame")
	add_page("play", "Jouer", _play_page)
	add_page("network", "Réseau local", _network_page)
	add_common_pages()
	add_action("Quitter le jeu", func() -> void: quit_requested.emit(), true)
	open_page("play" if Net.farewell == "" else "network")


func _build_background() -> void:
	_markers = ArenaMarkers.new()
	_markers.level = level
	root.add_child(_markers)


func _process(_delta: float) -> void:
	_markers.mode = Net.lobby_mode if Net.online and not Net.players.is_empty() else mode


# --------------------------------------------------------------------- play --

func _play_page() -> Control:
	var box := Kit.column(10)
	box.add_child(Kit.heading("Nouvelle partie"))
	box.add_child(Kit.paragraph("5 contre 5, première équipe à 5 manches gagnées.", 1))
	box.add_child(Kit.gap(4))
	box.add_child(Kit.heading("Mode", 26))
	_mode_buttons = Kit.mode_choices(box, false, _pick_mode)
	_rules = Kit.paragraph("", 3, Kit.INK)
	box.add_child(_rules)
	box.add_child(Kit.gap(4))
	box.add_child(Kit.heading("Carte", 26))
	_map_buttons = Kit.map_choices(box, false, _pick_map)
	box.add_child(Kit.gap(4))
	box.add_child(Kit.heading("Adversaires IA", 26))
	_skill_buttons = Kit.skill_choices(box, func(skill: String) -> void: Settings.change(&"last_skill", skill))
	box.add_child(Kit.spacer())
	var start := Kit.button("Lancer la partie", _start, "Primary")
	box.add_child(start)
	box.set_meta("first_focus", start)
	_mode_buttons[mode].button_pressed = true
	_map_buttons[map].button_pressed = true
	_skill_buttons[Kit.Skills.known(Settings.last_skill)].button_pressed = true
	_rules.text = Kit.MODES[mode].text
	return box


func _pick_mode(picked: String) -> void:
	mode = picked
	_mode_buttons[mode].button_pressed = true
	_rules.text = Kit.MODES[mode].text


## The button lights up first: building the arena takes a moment.
func _pick_map(picked: String) -> void:
	map = picked
	_map_buttons[map].button_pressed = true
	for i in 2:
		await get_tree().process_frame
	_build_map()


func _build_map() -> void:
	if not _done and map != _built_map:
		_built_map = map
		map_chosen.emit(map)


## Only the first press counts.
func _start() -> void:
	if _done:
		return
	_build_map()
	_done = true
	Settings.change(&"last_mode", mode)
	Settings.change(&"last_map", map)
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
	clear_entries()
	set_title("Salon")
	add_page("lobby", "Équipes", func() -> Control: return LobbyPage.new())
	add_common_pages()
	add_action("Fermer la partie" if Net.hosting else "Quitter le salon", _ask_leave, true)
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
	if page == "play" and not _asking and event is InputEventKey and event.pressed and not event.echo:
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
