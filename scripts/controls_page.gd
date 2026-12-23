extends VBoxContainer
## Page that lists the controls, with the names the keys have on this keyboard.

const Kit := preload("res://scripts/menu_kit.gd")

var _columns: HBoxContainer
var _rows: VBoxContainer  # of the current column


func _init() -> void:
	add_theme_constant_override("separation", 40)
	add_child(Kit.heading("Commandes", 58))
	_columns = Kit.row(56)
	add_child(_columns)
	var move := ""
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		move += Kit.key_name(key)
	_group("Se déplacer")
	_line("Se déplacer", [move], ["Stick gauche"])
	_line("Regarder", ["Souris"], ["Stick droit"])
	_line("Sauter", ["Espace"], ["A"])
	_line("Pas silencieux", ["Maj"], ["Stick à moitié"])
	_line("S'agenouiller", ["Ctrl", Kit.key_name(KEY_C)], ["Clic stick gauche"])

	_group("Combattre")
	_line("Tirer", ["Clic gauche"], ["RT"])
	_line("Lunette", ["Clic droit"], ["LT"])
	_line("Recharger", [Kit.key_name(KEY_R)], ["X"])
	_line("Changer d'arme", ["Molette"], ["Y"])
	_line("Couteau, armes", ["1", "2", "3"], ["RB (couteau)"])
	_line("Grenades", ["5", Kit.key_name(KEY_G)], ["LB"])
	_line("Bombe en main", ["6"], [])
	_line("Poser, désamorcer", [Kit.key_name(KEY_E)], ["B"])
	_group("Équipe et partie")
	_line("Acheter", [Kit.key_name(KEY_B)], ["Croix haut"])
	_line("Prendre au sol", [Kit.key_name(KEY_E)], ["B"])
	_line("Jeter son arme", [Kit.key_name(KEY_X)], ["Croix bas"])
	_line("Ordres aux soldats", [Kit.key_name(KEY_V)], ["Croix gauche"])
	_line("Messages radio", [Kit.key_name(KEY_T)], ["Croix droite"])
	_line("Scores", ["Tab"], ["Select"])
	_line("Pause", ["Échap"], ["Start"])
	_line("Plein écran", ["F11"], [])

## A column of the page, with the names of its two kinds of keys.
func _group(text: String) -> void:
	_rows = Kit.column(0)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.size_flags_stretch_ratio = 1.0
	_columns.add_child(_rows)
	_rows.add_child(Kit.heading(text, 27))
	_line("", ["Clavier, souris"], ["Manette"], true)


func _line(what: String, keys: Array, buttons: Array, header := false) -> void:
	var line := Kit.row(8)
	line.custom_minimum_size.y = 50
	_rows.add_child(line)
	var name_label := Kit.label(what, 19)
	name_label.custom_minimum_size.x = 180
	line.add_child(name_label)
	for column: Array in [keys, buttons]:
		var cell := Kit.row(5)
		cell.custom_minimum_size.x = 118
		line.add_child(cell)
		for text: String in column:
			var piece := Kit.label(text, 16, Kit.SOFT) if header else Kit.cap(text)
			piece.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(piece)
	if not header:
		var rule := ColorRect.new()
		rule.color = Color(Kit.TEXT, 0.1)
		rule.custom_minimum_size.y = 1
		_rows.add_child(rule)
