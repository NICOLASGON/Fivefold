extends "res://scripts/menu_shell.gd"
## Pause menu toggled with Escape (or Start on a gamepad), in the same panel as
## the start screen: resume, the score and the rules of the match, preferences,
## controls, and ways out, which ask first. Keeps running while the tree is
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


## The game stays visible, dimmed; clicks don't reach it.
func _build_background() -> void:
	var dim := ColorRect.new()
	dim.color = Color(Kit.DARK, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)


func set_network(online: bool, hosting: bool) -> void:
	_network = online
	_hosting = hosting


func _fill() -> void:
	clear_entries()
	set_title("Menu" if _network else "Pause")
	_resume = add_action("Reprendre", close)
	add_common_pages()
	if _hosting or not _network:
		add_action("Recommencer", _ask_restart)
		add_action("Retour au salon" if _network else "Retour au menu", _ask_change)
	if _network:
		add_action("Fermer la partie" if _hosting else "Quitter la partie", _ask_leave)
	add_action("Quitter le jeu", _ask_quit, true)
	_builders["match"] = _match_page


func _match_page() -> Control:
	var box := Kit.column(14)
	var mode: Dictionary = Kit.MODES.get(match_info.get("mode", ""), {"name": "", "text": ""})
	box.add_child(Kit.heading(mode.name, 38))
	box.add_child(Kit.label("%s, soldats IA : %s" % [Level.MAPS.get(match_info.get("map", ""), {"name": ""}).name,
		Kit.Skills.LEVELS[Kit.Skills.known(match_info.get("skill", ""))].name.to_lower()], 24, Kit.SOFT))
	var line := Kit.row()
	box.add_child(line)
	for team in 2:
		var side := PanelContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style := StyleBoxFlat.new()
		style.bg_color = Kit.HudCanvas.TEAM[team].darkened(0.35)
		style.set_content_margin_all(12)
		side.add_theme_stylebox_override("panel", style)
		line.add_child(side)
		var inside := Kit.column(0)
		side.add_child(inside)
		var points := Kit.heading(str(match_info.get("score", [0, 0])[team]), 84)
		var who := Kit.label(["Bleus", "Rouges"][team])
		for text: Label in [points, who]:
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			inside.add_child(text)
	box.add_child(Kit.label("Tes éliminations : %d" % match_info.get("kills", 0), 24))
	box.add_child(Kit.paragraph(mode.text))
	if _network:
		box.add_child(Kit.paragraph("Le match continue pendant que ce menu est ouvert.", 0, Kit.AMBER))
	box.set_meta("first_focus", _resume)
	return box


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
