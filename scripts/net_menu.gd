extends CanvasLayer
## Local network screen, over the same slow flight around the arena as the
## start screen. First: your name, the games found on the network, creating
## one, or joining one by its address. Then the lobby: the two teams, the map
## and the mode (picked by the host), until the host starts the match.

signal back_requested

const HudCanvas := preload("res://scripts/hud_canvas.gd")
const ModeMenu := preload("res://scripts/mode_menu.gd")
const Level := preload("res://scripts/level.gd")

const INK := HudCanvas.INK
const AMBER := HudCanvas.AMBER
const MODE_NAMES := {"ctf": "Capture du drapeau", "bomb": "Bombe"}
const TEAM_TITLES := ["Bleus", "Rouges"]

## Map of the start screen, offered first when creating a game.
var map := Level.DEFAULT_MAP

var _stencil: Font
var _data: Font
var _small: Font
var _column: VBoxContainer
var _name_field: LineEdit
var _address_field: LineEdit
var _games_box: VBoxContainer
var _message: Label
var _busy := false


func _ready() -> void:
	layer = 9
	_stencil = HudCanvas._font("SairaStencilOne-Regular.ttf")
	_data = HudCanvas._font("BarlowCondensed-SemiBold.ttf")
	_small = HudCanvas._font("BarlowCondensed-Medium.ttf")
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	_column = VBoxContainer.new()
	_column.custom_minimum_size.x = 760
	_column.add_theme_constant_override("separation", 14)
	center.add_child(_column)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.games_changed.connect(_list_games)
	Net.failed.connect(_on_failed)
	Net.lobby_changed.connect(_show_lobby)
	if Net.online:
		_show_lobby()
	else:
		_show_connect(Net.farewell)
		Net.farewell = ""


func _exit_tree() -> void:
	Net.stop_search()


func _clear() -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()


# ----------------------------------------------------------------- finding --

func _show_connect(message := "") -> void:
	_clear()
	_busy = false
	_column.add_child(_label("Réseau local", _stencil, 68))
	_column.add_child(_label("Jusqu'à 10 joueurs sur le même réseau ; des soldats IA complètent les équipes", _data, 24, 0.8))

	var name_row := _row()
	name_row.add_child(_label("Ton nom", _data, 26))
	_name_field = _field(Net.my_name, "Joueur", 300)
	_name_field.max_length = Net.NAME_LENGTH
	name_row.add_child(_name_field)
	var create := _button("Créer une partie", _create)
	name_row.add_child(create)

	_column.add_child(_label("Parties sur le réseau", _stencil, 30))
	_games_box = VBoxContainer.new()
	_games_box.custom_minimum_size.y = 190
	_games_box.add_theme_constant_override("separation", 8)
	_column.add_child(_games_box)

	var address_row := _row()
	address_row.add_child(_label("Par adresse", _data, 26))
	_address_field = _field(Net.last_address, "192.168.1.20", 300)
	_address_field.text_submitted.connect(func(_text: String) -> void: _join(_address_field.text))
	address_row.add_child(_address_field)
	address_row.add_child(_button("Rejoindre", func() -> void: _join(_address_field.text)))

	_message = _label(message, _data, 24)
	_message.add_theme_color_override("font_color", AMBER)
	_message.custom_minimum_size.y = 34
	_column.add_child(_message)
	var back := _button("Retour", _go_back)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(back)
	_focus(create)
	Net.start_search()
	_list_games()


func _list_games() -> void:
	if not is_instance_valid(_games_box):
		return
	# Keeps the selection of the keyboard or the gamepad when the list is redrawn.
	var focused := ""
	for child in _games_box.get_children():
		if child.has_focus():
			focused = child.get_meta("id", "")
		_games_box.remove_child(child)
		child.queue_free()
	if Net.games.is_empty():
		_games_box.add_child(_label("Recherche en cours. Aucune partie trouvée pour l'instant", _small, 22, 0.7))
		return
	for id: String in Net.games:
		var found: Dictionary = Net.games[id]
		var button := _button("Partie de %s   %d / %d joueurs%s   %s" % [found.name, found.players, Net.MAX_PLAYERS,
			"   en cours" if found.running else "", found.address], func() -> void: _join(found.address))
		button.set_meta("id", id)
		_games_box.add_child(button)
		if id == focused:
			button.grab_focus()


func _create() -> void:
	if _busy:
		return
	Net.set_my_name(_name_field.text)
	var problem := Net.host(map, "ctf")
	if problem != "":
		_message.text = problem


func _join(address: String) -> void:
	if _busy:
		return
	_busy = true
	Net.set_my_name(_name_field.text)
	_message.text = "Connexion à %s" % address
	Net.join(address)


func _on_failed(reason: String) -> void:
	_show_connect(reason)


func _go_back() -> void:
	if Net.online:
		Net.leave()  # still connecting: the start screen comes back with the scene
	else:
		back_requested.emit()


# ------------------------------------------------------------------- lobby --

func _show_lobby() -> void:
	if not Net.online or Net.players.is_empty():
		return
	Net.stop_search()
	_clear()
	_column.add_child(_label("Salon", _stencil, 68))
	if Net.hosting:
		var addresses := Net.local_addresses()
		_column.add_child(_label("Les autres te trouvent dans leur liste, ou par ton adresse : %s" % (
			" ou ".join(addresses) if not addresses.is_empty() else "aucun réseau détecté"), _data, 24, 0.8))
	else:
		_column.add_child(_label("Partie de %s" % Net.players[1].name, _data, 24, 0.8))

	var teams := _row()
	for team in 2:
		teams.add_child(_team_panel(team))
	var switch := _button("Changer d'équipe", Net.switch_team)
	switch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(switch)

	var first: Button = switch
	if Net.hosting:
		var maps := _row()
		maps.add_child(_label("Carte", _stencil, 28))
		for map_id: String in Level.MAPS:
			maps.add_child(_choice(Level.MAPS[map_id].name, map_id == Net.lobby_map,
				func() -> void: Net.set_lobby(map_id, Net.lobby_mode)))
		var modes := _row()
		modes.add_child(_label("Mode", _stencil, 28))
		for mode: String in MODE_NAMES:
			modes.add_child(_choice(MODE_NAMES[mode], mode == Net.lobby_mode,
				func() -> void: Net.set_lobby(Net.lobby_map, mode)))
		first = _button("Lancer la partie", func() -> void: Net.start_match(Net.lobby_mode, Net.lobby_map))
		first.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_column.add_child(first)
	else:
		_column.add_child(_label("%s, %s" % [Level.MAPS.get(Net.lobby_map, {"name": "Carte inconnue"}).name,
			MODE_NAMES.get(Net.lobby_mode, "")], _data, 28))
		_column.add_child(_label("Partie en cours : tu entres en jeu à la prochaine manche" if Net.match_on
			else "En attente du lancement par l'hôte", _data, 24, 0.8))
	var leave := _button("Fermer la partie" if Net.hosting else "Quitter le salon", func() -> void: Net.leave())
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(leave)
	_focus(first)


func _team_panel(team: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = ModeMenu.GLASS
	style.border_color = HudCanvas.TEAM[team]
	style.border_width_left = 6
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := _label(TEAM_TITLES[team], _stencil, 32)
	title.add_theme_color_override("font_color", HudCanvas.TEAM[team])
	box.add_child(title)
	var names: Array[String] = []
	var peers := Net.players.keys()
	peers.sort()
	for peer: int in peers:
		if Net.players[peer].team == team:
			names.append(Net.players[peer].name + (" (toi)" if peer == Net.my_id() else "") + (" · hôte" if peer == 1 else ""))
	for i in Net.TEAM_SIZE:
		box.add_child(_label(names[i], _data, 24) if i < names.size() else _label("Soldat IA", _small, 24, 0.45))
	return panel


# ----------------------------------------------------------------- helpers --

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not Net.online:
		get_viewport().set_input_as_handled()
		_go_back()


## The screen may have been redrawn, or be gone, by the time this happens.
func _focus(button: Button) -> void:
	await get_tree().process_frame
	if is_instance_valid(button) and button.is_inside_tree():
		button.grab_focus()


func _label(text: String, font: Font, font_size: int, strength := 1.0) -> Label:
	return ModeMenu._label(text, font, font_size, Color(INK, strength), true)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_column.add_child(row)
	return row


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	ModeMenu.style_button(button, _data)
	button.pressed.connect(action)
	return button


func _choice(text: String, selected: bool, action: Callable) -> Button:
	var button := _button(text, action)
	button.toggle_mode = true
	button.set_pressed_no_signal(selected)
	return button


func _field(text: String, hint: String, width: float) -> LineEdit:
	var field := LineEdit.new()
	field.text = text
	field.placeholder_text = hint
	field.custom_minimum_size = Vector2(width, 52)
	field.add_theme_font_override("font", _data)
	field.add_theme_font_size_override("font_size", 26)
	return field
