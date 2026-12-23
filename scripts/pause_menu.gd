extends "res://scripts/menu_shell.gd"
## Pause menu toggled with Escape (or Start on a gamepad), in the same frame as
## the start screen: the score and the rules of the match, preferences and
## controls; in the deck, resume and the ways out, which ask first. Keeps running while the tree is
## paused. In a network game nothing stops: the match goes on behind the menu,
## and only the host can restart it or go back to the lobby.

signal restart_requested
signal mode_change_requested
signal quit_requested
## Network game: leave it, back to the start screen.
signal leave_requested
## The menu opens (true) or closes.
signal toggled(open: bool)

const Level := preload("res://scripts/level.gd")

## Off on the start screen (Escape does nothing here then).
var enabled := true
## The match, as shown: {mode, map, score: [blue, red], kills}. Set by main.gd.
var match_info := {}

var _network := false
var _hosting := false
var _resume: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	super()
	root.visible = false


## The game shows through, out of focus; clicks don't reach it.
func _build_background() -> void:
	var glass := ColorRect.new()
	var frosted := ShaderMaterial.new()
	frosted.shader = preload("res://shaders/frosted.gdshader")
	frosted.set_shader_parameter("tint", Kit.GROUND)
	glass.material = frosted
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(glass)


func set_network(online: bool, hosting: bool) -> void:
	_network = online
	_hosting = hosting


func _fill() -> void:
	clear_entries()
	set_title("Menu" if _network else "Pause")
	add_page("match", "Match", _match_page)
	add_common_pages()


## The same on every page: the way back to the game is always there.
func _common_deck() -> Control:
	var line := Kit.row(12)
	var ways := []
	if _hosting or not _network:
		ways.append(["Recommencer", _ask_restart])
		ways.append(["Retour au salon" if _network else "Retour au menu", _ask_change])
	if _network:
		ways.append(["Fermer la partie" if _hosting else "Quitter la partie", _ask_leave])
	ways.append(["Quitter le jeu", _ask_quit])
	for way: Array in ways:
		var button := Kit.button(way[0], way[1])
		button.custom_minimum_size = Vector2(200, 64)
		line.add_child(button)
	_resume = Kit.button("Reprendre", close, "Primary")
	return Kit.deck(line, _resume)


func _focus_first() -> void:
	if page == "match":
		focus(_resume)
	else:
		super()


## The rules on the left, the score on the right.
func _match_page() -> Control:
	var line := Kit.row(64)
	var mode: Dictionary = Kit.MODES.get(match_info.get("mode", ""), {"name": "", "text": ""})
	var about := Kit.column(18)
	about.custom_minimum_size.x = 440
	about.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(about)
	var title := Kit.heading(mode.name, 50)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.add_child(title)
	about.add_child(Kit.label("%s, soldats IA : %s" % [Level.MAPS.get(match_info.get("map", ""), {"name": ""}).name,
		Kit.Skills.LEVELS[Kit.Skills.known(match_info.get("skill", ""))].name.to_lower()], 21))
	about.add_child(Kit.paragraph(mode.text, 0, Kit.TEXT))
	if _network:
		about.add_child(Kit.label("Le match continue pendant que ce menu est ouvert.", 18, Kit.RED_LIGHT))

	var result := Kit.column(24)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(result)
	var sides := Kit.row(8)
	sides.alignment = BoxContainer.ALIGNMENT_CENTER
	result.add_child(sides)
	for team in 2:
		var side := Kit.panel(Kit.TEAM[team], 28, 22, 28, 18)
		side.custom_minimum_size = Vector2(330, 330)
		sides.add_child(side)
		var inside := Kit.column(0)
		side.add_child(inside)
		var who := Kit.heading(["Bleus", "Rouges"][team], 27, Color.WHITE)
		var points := Kit.heading(str(match_info.get("score", [0, 0])[team]), 230, Color.WHITE)
		points.size_flags_vertical = Control.SIZE_EXPAND_FILL
		points.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for text: Label in [who, points]:
			# Face to face, on both sides of the middle.
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if team == 0 else HORIZONTAL_ALIGNMENT_LEFT
			inside.add_child(text)
	var kills := Kit.label("Tes éliminations : %d" % match_info.get("kills", 0), 21)
	kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_child(kills)
	return line


# ---------------------------------------------------------------- questions --

func _ask_restart() -> void:
	ask("Recommencer la partie ?", "Le score repart à zéro%s, avec le même mode et la même carte." % (" pour tous les joueurs" if _network else ""),
		"Recommencer", func() -> void: restart_requested.emit())


func _ask_change() -> void:
	if _network:
		ask("Retourner au salon ?", "Le match s'arrête pour tous les joueurs.", "Retour au salon", func() -> void: mode_change_requested.emit())
	else:
		ask("Retourner au menu ?", "La partie en cours sera perdue.", "Retour au menu", func() -> void: mode_change_requested.emit())


func _ask_leave() -> void:
	ask("Fermer la partie ?" if _hosting else "Quitter la partie ?",
		"Tous les joueurs seront déconnectés." if _hosting else "Un soldat IA prendra ta place.",
		"Fermer la partie" if _hosting else "Quitter la partie", func() -> void: leave_requested.emit())


func _ask_quit() -> void:
	ask("Quitter le jeu ?", "La partie en cours sera perdue%s." % (" et tous les joueurs déconnectés" if _hosting else ""),
		"Quitter le jeu", func() -> void: quit_requested.emit())


# ------------------------------------------------------------ open and close --

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		get_viewport().set_input_as_handled()
		Settings.toggle_fullscreen()
	elif not enabled:
		return
	elif event.is_action_pressed("pause") and (not is_open() or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
		toggle()
	else:
		super(event)


## One step back: from a page to the match, then to the game.
func _back() -> void:
	if page == "match":
		close()
	else:
		open_page("match")


func is_open() -> bool:
	return root.visible


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	toggled.emit(true)
	root.visible = true
	get_tree().paused = not _network
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill()
	open_page("match")


func close() -> void:
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	toggled.emit(false)
