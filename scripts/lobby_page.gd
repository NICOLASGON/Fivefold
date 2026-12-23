extends VBoxContainer
## Lobby of a network game: the two teams, the mode and the map (picked by the
## host), until the host starts the match.

const Kit := preload("res://scripts/menu_kit.gd")
const Level := preload("res://scripts/level.gd")
const TEAM_TITLES := ["Bleus", "Rouges"]

var _places := [[], []]  # per team: its lines, {name, tag}
var _switch: Button
var _mode_buttons := {}
var _map_buttons := {}
var _skill_buttons := {}
var _status: Label


func _init() -> void:
	add_theme_constant_override("separation", 11)
	if Net.hosting:
		add_child(Kit.heading("Ta partie"))
		_build_address()
	else:
		add_child(Kit.heading("Chez %s" % Net.players[1].name, 38))

	var teams := Kit.row()
	add_child(teams)
	for team in 2:
		teams.add_child(_team_panel(team))
	_switch = Kit.button("Changer d'équipe", Net.switch_team)
	add_child(_switch)

	if Net.hosting:
		_mode_buttons = Kit.mode_choices(self, true, func(mode: String) -> void: Net.set_lobby(Net.lobby_map, mode))
		_map_buttons = Kit.map_choices(self, true, func(map: String) -> void: Net.set_lobby(map, Net.lobby_mode))
		_skill_buttons = Kit.skill_choices(self, _pick_skill)
		add_child(Kit.spacer())
		var start := Kit.button("Lancer la partie", func() -> void: Net.start_match(Net.lobby_mode, Net.lobby_map), "Primary")
		add_child(start)
		set_meta("first_focus", start)
	else:
		_status = Kit.paragraph("", 0, Kit.INK)
		add_child(_status)
		set_meta("first_focus", _switch)


func _pick_skill(skill: String) -> void:
	Settings.change(&"last_skill", skill)
	Net.set_lobby(Net.lobby_map, Net.lobby_mode, skill)


func _enter_tree() -> void:
	Net.lobby_changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	Net.lobby_changed.disconnect(_refresh)


## What to tell the others, one press away from the clipboard.
func _build_address() -> void:
	var addresses := Net.local_addresses()
	if addresses.is_empty():
		add_child(Kit.paragraph("Aucun réseau détecté : vérifie ta connexion pour que les autres puissent te rejoindre."))
		return
	add_child(Kit.paragraph("Les autres te trouvent dans leur liste de parties, ou avec ton adresse. Clique dessus pour la copier."))
	# On several networks at once, only the player knows which one is shared.
	var line := Kit.row()
	add_child(line)
	for address: String in addresses.slice(0, 2):
		var copy := Kit.button(address, func() -> void: DisplayServer.clipboard_set(address))
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.pressed.connect(_say_copied.bind(copy, address))
		line.add_child(copy)


func _say_copied(copy: Button, address: String) -> void:
	copy.text = "Adresse copiée"
	await get_tree().create_timer(1.5).timeout
	copy.text = address


func _team_panel(team: int) -> PanelContainer:
	var color: Color = Kit.HudCanvas.TEAM[team]
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Kit.RAISED
	style.border_color = color
	style.border_width_top = 5
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	var box := Kit.column(2)
	panel.add_child(box)
	box.add_child(Kit.heading(TEAM_TITLES[team], 28))
	for i in Net.TEAM_SIZE:
		var line := Kit.row(8)
		box.add_child(line)
		var name_label := Kit.label("", 22)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(name_label)
		var tag := Kit.label("", 19, Kit.AMBER)
		line.add_child(tag)
		_places[team].append({"name": name_label, "tag": tag})
	return panel


func _refresh() -> void:
	if not Net.online or not Net.players.has(Net.my_id()):
		return
	var peers := Net.players.keys()
	peers.sort()
	var counts := [0, 0]
	for team in 2:
		var members := peers.filter(func(peer: int) -> bool: return Net.players[peer].team == team)
		counts[team] = members.size()
		for i in Net.TEAM_SIZE:
			var place: Dictionary = _places[team][i]
			var taken: bool = i < members.size()
			place.name.text = Net.players[members[i]].name if taken else "Soldat IA"
			place.name.add_theme_color_override("font_color", Kit.INK if taken else Color(Kit.SOFT, 0.7))
			var mine: bool = taken and members[i] == Net.my_id()
			place.tag.text = "toi" if mine else ("hôte" if taken and members[i] == 1 else "")
	var other: int = 1 - Net.players[Net.my_id()].team
	_switch.disabled = counts[other] >= Net.TEAM_SIZE
	_switch.text = "L'autre équipe est complète" if _switch.disabled else "Passer chez les %s" % TEAM_TITLES[other].to_lower()
	if Net.hosting:
		_mode_buttons[Net.lobby_mode].button_pressed = true
		_map_buttons[Net.lobby_map].button_pressed = true
		_skill_buttons[Net.lobby_skill].button_pressed = true
	else:
		_status.text = "%s, %s, soldats IA : %s.\n%s" % [Kit.MODES.get(Net.lobby_mode, {"name": ""}).name,
			Level.MAPS.get(Net.lobby_map, {"name": "carte inconnue"}).name,
			Kit.Skills.LEVELS[Net.lobby_skill].name.to_lower(),
			"Un match est en cours : tu entres en jeu à la prochaine manche." if Net.match_on else "L'hôte n'a pas encore lancé la partie."]
