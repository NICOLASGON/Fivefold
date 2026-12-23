extends HBoxContainer
## Lobby of a network game: a team on each side of the model of the map. The
## mode, the map and the opponents are in the deck: picked there by the host,
## told to the others, until the host starts the match.

const Kit := preload("res://scripts/menu_kit.gd")
const Level := preload("res://scripts/level.gd")
const TEAM_TITLES := ["Bleus", "Rouges"]

var _places := [[], []]  # per team: its lines, {name, tag}
var _switch: Button
var _options := {}  # the host's, see Kit.match_deck
var _facts := {}  # the others': what -> Label
var _status: Label


func _init() -> void:
	add_theme_constant_override("separation", 40)
	add_child(_team_panel(0))
	var middle := Kit.column(12)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(middle)
	add_child(_team_panel(1))

	var title := Kit.heading("Ta partie" if Net.hosting else "Chez %s" % Net.players[1].name, 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	middle.add_child(title)
	if Net.hosting:
		_build_address(middle)
	middle.add_child(Kit.spacer())
	_switch = Kit.button("", Net.switch_team, "Page")
	_switch.custom_minimum_size.x = 300
	_switch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	middle.add_child(_switch)

	if Net.hosting:
		_options = Kit.match_deck(func(mode: String) -> void: Net.set_lobby(Net.lobby_map, mode),
			func(map: String) -> void: Net.set_lobby(map, Net.lobby_mode), _pick_skill,
			func() -> void: Net.start_match(Net.lobby_mode, Net.lobby_map))
		set_meta("deck", _options.root)
		set_meta("first_focus", _options.start)
	else:
		set_meta("deck", _told())
		set_meta("first_focus", _switch)


## What the host picked.
func _told() -> Control:
	var line := Kit.row(56)
	for what: String in ["Mode", "Carte", "Soldats IA"]:
		var fact := Kit.column(4)
		fact.add_child(Kit.label(what, 18, Kit.SOFT))
		_facts[what] = Kit.heading("", 24)
		fact.add_child(_facts[what])
		line.add_child(fact)
	_status = Kit.paragraph("", 2, Kit.TEXT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_status)
	return Kit.deck(line)


func _pick_skill(skill: String) -> void:
	Settings.change(&"last_skill", skill)
	Net.set_lobby(Net.lobby_map, Net.lobby_mode, skill)


func _enter_tree() -> void:
	Net.lobby_changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	Net.lobby_changed.disconnect(_refresh)


## What to tell the others, one press away from the clipboard.
func _build_address(into: Control) -> void:
	var addresses := Net.local_addresses()
	var text := Kit.paragraph("Les autres te trouvent dans leur liste de parties, ou avec ton adresse. Clique dessus pour la copier." if not addresses.is_empty() \
		else "Aucun réseau détecté : vérifie ta connexion pour que les autres puissent te rejoindre.", 0, Kit.TEXT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size.x = 520
	text.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	into.add_child(text)
	# On several networks at once, only the player knows which one is shared.
	var line := Kit.row()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	into.add_child(line)
	for address: String in addresses.slice(0, 2):
		var copy := Kit.button(address, func() -> void: DisplayServer.clipboard_set(address), "Page")
		copy.custom_minimum_size.x = 210
		copy.pressed.connect(_say_copied.bind(copy, address))
		line.add_child(copy)


func _say_copied(copy: Button, address: String) -> void:
	copy.text = "Adresse copiée"
	await get_tree().create_timer(1.5).timeout
	copy.text = address


func _team_panel(team: int) -> Control:
	var whole := Kit.column(0)
	whole.custom_minimum_size.x = 330
	var top := Kit.panel(Kit.TEAM[team], 20, 10, 20, 10)
	top.add_child(Kit.heading(TEAM_TITLES[team], 27, Color.WHITE))
	whole.add_child(top)
	var panel := Kit.panel(Kit.SURFACE, 20, 10, 20, 10)
	whole.add_child(panel)
	var box := Kit.column(0)
	panel.add_child(box)
	for i in Net.TEAM_SIZE:
		var line := Kit.row(8)
		line.custom_minimum_size.y = 46
		box.add_child(line)
		var name_label := Kit.label("", 21)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(name_label)
		var tag := Kit.label("", 18, Kit.TEAM_LIGHT[team])
		line.add_child(tag)
		_places[team].append({"name": name_label, "tag": tag})
	return whole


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
			place.name.add_theme_color_override("font_color", Kit.TEXT if taken else Color(Kit.SOFT, 0.8))
			var mine: bool = taken and members[i] == Net.my_id()
			place.tag.text = "toi" if mine else ("hôte" if taken and members[i] == 1 else "")
	var other: int = 1 - Net.players[Net.my_id()].team
	_switch.disabled = counts[other] >= Net.TEAM_SIZE
	_switch.text = "L'autre équipe est complète" if _switch.disabled else "Passer chez les %s" % TEAM_TITLES[other].to_lower()
	if Net.hosting:
		_options.modes[Net.lobby_mode].button_pressed = true
		_options.maps[Net.lobby_map].button_pressed = true
		_options.skills[Net.lobby_skill].button_pressed = true
	else:
		_facts["Mode"].text = Kit.MODES.get(Net.lobby_mode, {"name": ""}).name
		_facts["Carte"].text = Level.MAPS.get(Net.lobby_map, {"name": "Inconnue"}).name
		_facts["Soldats IA"].text = Kit.Skills.LEVELS[Net.lobby_skill].name
		_status.text = "Un match est en cours : tu entres en jeu à la prochaine manche." if Net.match_on else "L'hôte n'a pas encore lancé la partie."
