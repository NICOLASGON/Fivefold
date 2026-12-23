extends CanvasLayer
## Where you buy weapons, grenades and ammunition (key B near the start area).
## The game goes on behind it: it is a band at the bottom, like the deck of the
## menus but of dark glass, clear of the minimap, of the score and of the middle of the screen. Two pages, weapons and gear (Tab goes from one
## to the other); the number keys buy at once, like a click. It only
## asks (`bought`); the host decides (see net_client_buy in main.gd).

signal bought(item: String)

const Kit := preload("res://scripts/menu_kit.gd")
const Shell := preload("res://scripts/menu_shell.gd")
const Economy := preload("res://scripts/economy.gd")
const PlayerScript := preload("res://scripts/player.gd")
const Models := preload("res://scripts/models.gd")

const SIDE := 28
const PAGES: Array[String] = ["Armes", "Équipement"]
const PICTURE := Vector2i(166, 74)
const CELL_HEIGHT := 192

var player: Node3D
var money := 0:
	set(value):
		money = value
		refresh()
## Why a defuse kit is of no use now, or "".
var no_kit := ""
## Before it closes by itself.
var seconds_left := 0

var _root: Control
var _money_label: Label
var _time_label: Label
var _hints: HBoxContainer
var _hints_for := -1
var _page := 0
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _rows := {}  # item -> {button, inside, text, price}


## Rounds, for the ammunition.
class Rounds extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(PICTURE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in 5:
			var x := size.x / 2.0 - 39.0 + i * 17.0
			draw_rect(Rect2(x, 32, 11, 28), Color(0.79, 0.57, 0.18))
			draw_colored_polygon(PackedVector2Array([Vector2(x, 30), Vector2(x + 2, 21), Vector2(x + 5.5, 15),
				Vector2(x + 9, 21), Vector2(x + 11, 30)]), Color(0.66, 0.36, 0.2))


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.theme = Kit.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # a click beside the shop doesn't go to the game
	_root.visible = false
	add_child(_root)

	# Dark glass: the game is guessed behind it, out of focus.
	var panel := Kit.panel(Kit.SURFACE, SIDE, 14, SIDE, 20)
	Kit.glass(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(panel)
	var box := Kit.column(12)
	panel.add_child(box)

	var header := Kit.row(8)
	box.add_child(header)
	var group := ButtonGroup.new()
	for page in PAGES.size():
		var tab := Kit.choice(PAGES[page], group, show_page.bind(page))
		tab.custom_minimum_size = Vector2(160, 46)
		tab.size_flags_horizontal = Control.SIZE_FILL
		tab.focus_mode = Control.FOCUS_NONE
		header.add_child(tab)
		_tabs.append(tab)
	var apart := Control.new()
	apart.custom_minimum_size.x = 16
	header.add_child(apart)
	_hints = Kit.row(8)
	header.add_child(_hints)
	header.add_child(Kit.spacer())
	_time_label = Kit.label("", 19, Kit.SOFT)
	header.add_child(_time_label)
	_money_label = Kit.heading("", 36)
	_money_label.custom_minimum_size.x = 226
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_money_label)
	for page in PAGES.size():
		var cells := Kit.row(8)
		box.add_child(cells)
		_pages.append(cells)
	for item: String in Economy.ITEMS:
		var cells := _pages[int(Economy.ITEMS[item].has("gear"))]
		cells.add_child(_build_cell(item, cells.get_child_count() + 1))


func _build_cell(item: String, number: int) -> Button:
	var about: Dictionary = Economy.ITEMS[item]
	var button := Button.new()
	button.custom_minimum_size.y = CELL_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_choose.bind(item))
	Kit.clickable(button)
	var inside := Kit.column(0)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(inside)
	var top := Kit.row(0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(top)
	top.add_child(Kit.cap(str(number)))
	top.add_child(Kit.spacer())
	var price := Kit.label("", 21)
	price.add_theme_font_override("font", Kit.font(700, 105))
	top.add_child(price)
	var picture := Rounds.new() if item == "ammo" else _picture(item)
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inside.add_child(picture)
	inside.add_child(Kit.spacer())
	var title := Kit.label(about.get("name", PlayerScript.WEAPONS.get(item, {}).get("name", "")), 19)
	title.clip_text = true
	inside.add_child(title)
	var text := Kit.label(about.text, 16, Kit.SOFT)
	text.add_theme_font_override("font", Kit.medium())
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_constant_override("line_spacing", 0)
	text.custom_minimum_size.y = 42
	inside.add_child(text)
	_rows[item] = {"button": button, "inside": inside, "text": text, "price": price}
	return button


## The weapon itself, seen from the side.
func _picture(item: String) -> Control:
	var view := SubViewport.new()
	view.size = PICTURE * 2
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var weapon: Node3D
	if Economy.THROWN.has(item):
		weapon = Models.build_grenade(item)
	elif item in ["vest", "helmet", "kit"]:
		weapon = Models.build_gear(item)
	else:
		weapon = Models.build_held_weapon(item)
	view.add_child(weapon)
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = weapon.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = part if first else bounds.merge(part)
		first = false
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(bounds.size.y, bounds.size.z * PICTURE.y / PICTURE.x) * 1.1
	view.add_child(camera)
	camera.look_at_from_position(bounds.get_center() + Vector3(2, 0, 0), bounds.get_center())
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.9, 0.95)
	environment.ambient_light_energy = 1.9
	camera.environment = environment
	var light := DirectionalLight3D.new()
	light.light_energy = 2.8
	light.rotation_degrees = Vector3(-40, 60, 0)
	view.add_child(light)
	var shown := TextureRect.new()
	shown.texture = view.get_texture()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.custom_minimum_size = Vector2(PICTURE)
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shown


# ------------------------------------------------------------------- state --

## Why this can't be bought now, or "".
func _obstacle(item: String) -> String:
	if item == player.main_weapon or item == player.sidearm:
		return "Déjà dans ton équipement"
	if Economy.THROWN.has(item) and player.grenade_count(item) >= Economy.MAX_THROWN[item]:
		return "Tu en portes déjà %d" % Economy.MAX_THROWN[item]
	if item == "vest" and player.armor >= Economy.MAX_ARMOR or item == "helmet" and player.armor >= Economy.MAX_ARMOR and player.helmet:
		return "Déjà dans ton équipement"
	if item == "kit" and (player.kit or no_kit != ""):
		return no_kit if no_kit != "" else "Déjà dans ton équipement"
	if item == "ammo" and player.has_full_reserves():
		return "Tes réserves sont pleines"
	var missing: int = Economy.price(item, player.armor) - money
	if missing > 0:
		return "Il te manque %s" % Economy.dollars(missing)
	return ""


func refresh() -> void:
	if _root == null or player == null or not _root.visible:
		return
	_money_label.text = Economy.dollars(money)
	for item: String in _rows:
		var row: Dictionary = _rows[item]
		var obstacle := _obstacle(item)
		var text: String = Economy.ITEMS[item].text
		if obstacle != "":
			text = obstacle
		elif Economy.ITEMS[item].has("main") and player.main_weapon != "":
			text = "Remplace : %s" % PlayerScript.WEAPONS[player.main_weapon].name.to_lower()
		row.text.text = text
		row.price.text = Economy.dollars(Economy.price(item, player.armor))
		row.button.disabled = obstacle != ""
		row.inside.modulate.a = 1.0 if obstacle == "" else 0.5


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_press")
	show_page(0)


## Always opens on the weapons, so the same keys always buy the same things.
func show_page(page: int) -> void:
	_page = page
	_hints_for = -1
	for i in _pages.size():
		_pages[i].visible = i == page
	_tabs[page].button_pressed = true
	refresh()
	for item: String in _items():
		if not _rows[item].button.disabled:
			_rows[item].button.grab_focus(not Shell._gamepad)
			break


func _items() -> Array:
	return _rows.keys().filter(func(item: String) -> bool: return int(Economy.ITEMS[item].has("gear")) == _page)


func close() -> void:
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _choose(item: String) -> void:
	if _obstacle(item) == "":
		bought.emit(item)
	else:
		Sfx.play("empty")


## The key or button to take a weapon from the ground.
static func use_hint() -> String:
	return "B" if Shell._gamepad else Kit.key_name(KEY_E)


## The key or button that opens the shop.
static func key_hint() -> String:
	return "Croix haut" if Shell._gamepad else Kit.key_name(KEY_B)


func _process(_delta: float) -> void:
	if not is_open():
		return
	_time_label.text = "Encore %d s pour acheter ici" % seconds_left
	if _hints_for == int(Shell._gamepad):
		return
	_hints_for = int(Shell._gamepad)
	for child in _hints.get_children():
		child.queue_free()
	var other := PAGES[1 - _page]
	var hints := [["A", "Acheter"], ["RB", other], ["B", "Fermer"]] if Shell._gamepad \
		else [["1", ""], [str(_items().size()), "Acheter"], ["Tab", other], [Kit.key_name(KEY_B), "Fermer"]]
	for hint: Array in hints:
		var key := Kit.cap(hint[0])
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_hints.add_child(key)
		_hints.add_child(Kit.label(hint[1] if hint[1] != "" else "à", 17, Kit.SOFT))


## Before the buttons, which would take Tab to go from one to the next.
func _input(event: InputEvent) -> void:
	if not is_open() or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.keycode == KEY_TAB \
			or event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		Sfx.play("ui_press")
		show_page(1 - _page)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("buy") and event is InputEventKey or event.is_action_pressed("ui_cancel") \
			or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	# By their place on the keyboard: no Shift needed on AZERTY.
	for first: Key in [KEY_1, KEY_KP_1]:
		var at: int = event.physical_keycode - first
		if at >= 0 and at < _items().size():
			get_viewport().set_input_as_handled()
			_choose(_items()[at])
			return
