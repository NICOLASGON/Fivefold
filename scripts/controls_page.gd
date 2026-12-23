extends VBoxContainer
## Page that lists the controls, with the names the keys have on this keyboard.

const Kit := preload("res://scripts/menu_kit.gd")


func _init() -> void:
	add_theme_constant_override("separation", 3)
	add_child(Kit.heading("Commandes"))
	var move := ""
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		move += Kit.key_name(key)
	_line("", ["Clavier et souris"], ["Manette"], true)
	_line("Se déplacer", [move], ["Stick gauche"])
	_line("Regarder", ["Souris"], ["Stick droit"])
	_line("Sauter", ["Espace"], ["A"])
	_line("Pas silencieux", ["Maj"], ["Stick à moitié"])
	_line("S'agenouiller", ["Ctrl", Kit.key_name(KEY_C)], ["Clic stick gauche"])
	_line("Tirer", ["Clic gauche"], ["RT"])
	_line("Lunette (sniper, Scout)", ["Clic droit"], ["LT"])
	_line("Recharger", [Kit.key_name(KEY_R)], ["X"])
	_line("Poser, désamorcer", [Kit.key_name(KEY_E)], ["B"])
	_line("Acheter", [Kit.key_name(KEY_B)], ["Croix haut"])
	_line("Prendre au sol", [Kit.key_name(KEY_E)], ["B"])
	_line("Jeter son arme", [Kit.key_name(KEY_X)], ["Croix bas"])
	_line("Ordres aux soldats", [Kit.key_name(KEY_V)], ["Croix gauche"])
	_line("Messages radio", [Kit.key_name(KEY_T)], ["Croix droite"])
	_line("Scores", ["Tab"], ["Select"])
	_line("Changer d'arme", ["Molette"], ["Y"])
	_line("Couteau, armes", ["1", "2", "3"], ["RB (couteau)"])
	_line("Grenades", ["5", Kit.key_name(KEY_G)], ["LB"])
	_line("Bombe en main", ["6"], [])
	_line("Pause", ["Échap"], ["Start"])
	_line("Plein écran", ["F11"], [])


func _line(what: String, keys: Array, buttons: Array, header := false) -> void:
	var line := Kit.row(8)
	line.custom_minimum_size.y = 30
	add_child(line)
	var name_label := Kit.label(what, 22)
	name_label.custom_minimum_size.x = 164
	line.add_child(name_label)
	for column: Array in [keys, buttons]:
		var cell := Kit.row(6)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size.x = 145
		line.add_child(cell)
		for text: String in column:
			var piece := Kit.label(text, 20, Kit.SOFT) if header else Kit.cap(text)
			piece.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(piece)
