extends VBoxContainer
## Page of the preferences. Everything applies at once.

const Kit := preload("res://scripts/menu_kit.gd")
const Graphics := preload("res://scripts/graphics.gd")

var _refreshers: Array[Callable] = []
var _rows: VBoxContainer  # of the current section


func _init() -> void:
	add_theme_constant_override("separation", 0)
	add_child(Kit.heading("Réglages", 58))
	add_child(Kit.gap(16))
	_section("Visée")
	var first := _slider("Sensibilité de la souris", &"mouse_sensitivity", 0.2, 3.0, 0.05, _percent)
	_slider("Sensibilité du stick", &"stick_sensitivity", 0.2, 3.0, 0.05, _percent)
	_switch("Axe vertical inversé", func() -> bool: return Settings.invert_y,
		func() -> void: Settings.change(&"invert_y", not Settings.invert_y))
	_section("Image")
	_quality()
	_slider("Champ de vision", &"fov", 70.0, 110.0, 1.0, func(value: float) -> String: return "%d°" % roundi(value))
	_switch("Plein écran (F11)", Settings.is_fullscreen, Settings.toggle_fullscreen)
	_section("Son")
	_slider("Volume général", &"volume", 0.0, 1.0, 0.05, _percent)
	_slider("Voix (annonceur, radio)", &"voice_volume", 0.0, 1.0, 0.05, _percent)
	add_child(Kit.gap(24))
	var reset := Kit.button("Rétablir les réglages d'origine", Settings.reset, "Page")
	reset.custom_minimum_size.x = 340
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(reset)
	set_meta("first_focus", first)


func _enter_tree() -> void:
	Settings.changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	Settings.changed.disconnect(_refresh)


func _refresh() -> void:
	for refresher in _refreshers:
		refresher.call()


func _percent(value: float) -> String:
	return "%d %%" % roundi(value * 100.0)


## Its name on the left, its lines on the right.
func _section(text: String) -> void:
	add_child(Kit.gap(16))
	var rule := ColorRect.new()
	rule.color = Color(Kit.TEXT, 0.2)
	rule.custom_minimum_size.y = 1
	add_child(rule)
	add_child(Kit.gap(12))
	var line := Kit.row(0)
	add_child(line)
	var title := Kit.heading(text, 27)
	title.custom_minimum_size = Vector2(300, 46)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(title)
	_rows = Kit.column(2)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_rows)


func _line(text: String) -> HBoxContainer:
	var line := Kit.row(24)
	line.custom_minimum_size.y = 46
	_rows.add_child(line)
	var name_label := Kit.label(text, 21)
	name_label.custom_minimum_size.x = 340
	line.add_child(name_label)
	return line


func _slider(text: String, what: StringName, lowest: float, highest: float, step: float, show: Callable) -> HSlider:
	var line := _line(text)
	var slider := HSlider.new()
	slider.min_value = lowest
	slider.max_value = highest
	slider.step = step
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Kit.clickable(slider)
	line.add_child(slider)
	var value_label := Kit.label("")
	value_label.custom_minimum_size.x = 80
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void: Settings.change(what, value))
	_refreshers.append(func() -> void:
		slider.set_value_no_signal(Settings.get(what))
		value_label.text = show.call(slider.value))
	if what == &"voice_volume":
		# Hear the result once the slider is let go.
		slider.drag_ended.connect(func(moved: bool) -> void:
			if moved:
				Sfx.announce("announce_headshot"))
	return slider


## The three levels, and what the chosen one is for.
func _quality() -> void:
	var line := _line("Qualité graphique")
	var options := Kit.row(8)
	options.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(options)
	var about := Kit.label("", 18, Kit.SOFT)
	line.add_child(about)
	var group := ButtonGroup.new()
	for level: String in Graphics.LEVELS:
		var option := Kit.choice(Graphics.LEVELS[level].name, group, func() -> void: Settings.change(&"quality", level))
		option.theme_type_variation = "PageChoice"
		option.custom_minimum_size = Vector2(120, 40)
		options.add_child(option)
		_refreshers.append(func() -> void:
			option.set_pressed_no_signal(Settings.quality == level)
			if Settings.quality == level:
				about.text = Graphics.LEVELS[level].text)


func _switch(text: String, is_on: Callable, flip: Callable) -> void:
	var line := _line(text)
	var button := Kit.button("", flip, "PageChoice")
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(150, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(button)
	_refreshers.append(func() -> void:
		var on: bool = is_on.call()
		button.set_pressed_no_signal(on)
		button.text = "Activé" if on else "Désactivé")
