extends RefCounted
## The railway of a map: tracks, quays, and the wagons and engines standing on
## them, built from the ground plan (see level.gd for its characters). A run
## of characters of the same kind along a row makes one wagon.
## What stops people and shots goes through level.static_box, so that the
## navigation mesh knows about it; the rest is only for show.

const Surfaces := preload("res://scripts/surfaces.gd")

const KINDS := {"box": "wdb", "flat": "lak", "tank": "h", "engine": "L"}
const PAINTS := [Color(0.42, 0.16, 0.11), Color(0.2, 0.3, 0.2), Color(0.45, 0.33, 0.14), Color(0.17, 0.25, 0.36)]
const DARK := Color(0.07, 0.07, 0.08)
const STEEL := Color(0.45, 0.44, 0.43)
const WOOD := Color(0.2, 0.15, 0.11)
const YELLOW := Color(0.85, 0.65, 0.1)
const GAUGE := 1.5
const SLEEPER_GAP := 0.65
const DECK := 0.25  # thickness of the floor of a wagon
const SIDE := 0.12  # thickness of the sides of a covered wagon

var _level: Node3D
var _cell: float
var _deck_height: float
var _ceiling: float
var _plain := {}


func _init(level: Node3D) -> void:
	_level = level
	_cell = level.CELL
	_deck_height = level.QUAY_HEIGHT
	_ceiling = level.UPPER_HEIGHT - level.SLAB


## The kind of wagon that has this character, or "".
static func kind_of(ch: String) -> String:
	for kind: String in KINDS:
		if KINDS[kind].contains(ch):
			return kind
	return ""


func build() -> void:
	var count := 0
	for row in _level.rows():
		var line: String = _level.ground[row]
		var tracks := false
		var col := 0
		while col < line.length():
			var kind := kind_of(line[col])
			tracks = tracks or kind != "" or line[col] == "="
			var end := col
			while kind != "" and end + 1 < line.length() and kind_of(line[end + 1]) == kind:
				end += 1
			if kind != "":
				_wagon(kind, row, col, end, PAINTS[count % PAINTS.size()])
				count += 1
			elif line[col] == "g":
				_gangway(row, col)
			col = end + 1
		if tracks:
			_track(row)
	_quays()


# ------------------------------------------------------------------ wagons --

func _wagon(kind: String, row: int, from: int, to: int, paint: Color) -> void:
	var length := (to - from + 1) * _cell
	var center: Vector3 = (_level.cell_center(from, row) + _level.cell_center(to, row)) / 2.0
	var dark := _plain_material(DARK, 0.4, 0.6)
	_solid(Vector3(length - 0.4, _deck_height - DECK - 0.15, 1.4), center + Vector3(0, (_deck_height - DECK + 0.15) / 2.0, 0), dark)
	_solid(Vector3(length, DECK, _cell), center + Vector3(0, _deck_height - DECK / 2.0, 0),
		Surfaces.get_material(Surfaces.RAMP) if kind == "flat" else dark)
	_wheels(center, length)
	match kind:
		"box": _covered(row, from, to, paint)
		"tank": _tank(center, length)
		"engine": _engine(center, length)
		"flat":
			for col in range(from, to + 1):
				if _level.ground[row][col] == "k":
					var load_size := Vector3(2.0, 1.2, 2.2)
					_solid(load_size, _level.cell_center(col, row) + Vector3(0, _deck_height + load_size.y / 2.0, 0),
						Surfaces.painted(Color(0.25, 0.28, 0.17)))


## Four axles, in a pair at each end.
func _wheels(center: Vector3, length: float) -> void:
	var steel := _plain_material(STEEL.darkened(0.45), 0.8, 0.45)
	for end in [-1.0, 1.0]:
		for axle in [1.0, 2.5]:
			for side in [-1.0, 1.0]:
				var wheel := CylinderMesh.new()
				wheel.top_radius = 0.44
				wheel.bottom_radius = 0.44
				wheel.height = 0.14
				wheel.radial_segments = 20
				var shown := _show(wheel, center + Vector3(end * (length / 2.0 - axle), 0.52, side * (GAUGE / 2.0 + 0.09)), steel)
				shown.rotation.x = PI / 2.0


## Closed sides except at its doors, ends open onto whatever continues its
## floor (a gangway, a quay). Its roof is on the upper plan.
func _covered(row: int, from: int, to: int, paint: Color) -> void:
	var material := Surfaces.painted(paint)
	var height := _ceiling - _deck_height
	var middle := _deck_height + height / 2.0
	var line: String = _level.ground[row]
	for side in [-1.0, 1.0]:
		var z: float = side * (_cell - SIDE) / 2.0
		var col := from
		while col <= to:
			if line[col] != "w":
				# The door, slid open along the side of the next cell.
				var leaf := BoxMesh.new()
				leaf.size = Vector3(_cell * 0.9, height - 0.2, 0.06)
				var beside := col + 1 if col + 1 <= to and line[col + 1] == "w" else col - 1
				if beside >= from and line[beside] == "w":
					_show(leaf, _level.cell_center(beside, row) + Vector3(0, middle, side * (_cell / 2.0 + 0.03)), Surfaces.painted(paint.darkened(0.25)))
				col += 1
				continue
			var end := col
			while end + 1 <= to and line[end + 1] == "w":
				end += 1
			var center: Vector3 = (_level.cell_center(col, row) + _level.cell_center(end, row)) / 2.0
			_thin(Vector3((end - col + 1) * _cell, height, SIDE), center + Vector3(0, middle, z), material)
			col = end + 1
	for step in [-1, 1]:
		var last := from if step < 0 else to
		if _level.is_raised(last + step, row):
			continue
		_thin(Vector3(SIDE, height, _cell - 2.0 * SIDE),
			_level.cell_center(last, row) + Vector3(step * (_cell - SIDE) / 2.0, middle, 0), material)


func _tank(center: Vector3, length: float) -> void:
	var radius := 1.3
	var at := center + Vector3(0, _deck_height + radius + 0.08, 0)
	var shell := _plain_material(Color(0.5, 0.51, 0.52), 0.55, 0.42)
	var body := StaticBody3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = length - 0.7
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = shape.height
	mesh.radial_segments = 40
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = shell
	body.add_child(shown)
	body.position = at
	body.rotation.z = PI / 2.0
	body.set_meta("metal", true)
	_level.add_solid(body)
	for i in 4:
		var band := CylinderMesh.new()
		band.top_radius = radius + 0.03
		band.bottom_radius = radius + 0.03
		band.height = 0.12
		band.radial_segments = 40
		var hoop := _show(band, at + Vector3((i - 1.5) * (length - 2.0) / 3.0, 0, 0),
			_plain_material(YELLOW if i in [0, 3] else DARK, 0.3, 0.6))
		hoop.rotation.z = PI / 2.0
	var dome := CylinderMesh.new()
	dome.top_radius = 0.4
	dome.bottom_radius = 0.45
	dome.height = 0.35
	_show(dome, at + Vector3(0, radius + 0.1, 0), shell)


## A diesel engine, its nose to the west, its cab over the last cell.
func _engine(center: Vector3, length: float) -> void:
	var paint := Surfaces.painted(Color(0.5, 0.13, 0.08))
	var glass := _plain_material(Color(0.03, 0.05, 0.07), 0.6, 0.12)
	var dark := _plain_material(DARK, 0.4, 0.6)
	var front := center.x - length / 2.0
	var hood := Vector3(length - _cell - 0.4, 2.2, 2.3)
	var hood_x := front + 0.4 + hood.x / 2.0
	_solid(hood, Vector3(hood_x, _deck_height + hood.y / 2.0, center.z), paint)
	var cab := Vector3(_cell - 0.1, 2.95, _cell - 0.1)
	var cab_at := Vector3(center.x + length / 2.0 - _cell / 2.0, _deck_height + cab.y / 2.0, center.z)
	_solid(cab, cab_at, paint)
	for side in [-1.0, 1.0]:
		_show_box(Vector3(1.7, 0.8, 0.04), cab_at + Vector3(0, 0.75, side * cab.z / 2.0), glass)
		_show_box(Vector3(0.04, 0.42, 0.9), cab_at + Vector3(-cab.x / 2.0, 1.1, side * 0.65), glass)
		_show_box(Vector3(hood.x, 0.22, 0.03), Vector3(hood_x, _deck_height + 0.55, center.z + side * hood.z / 2.0),
			_plain_material(YELLOW, 0.0, 0.6))
		for i in 4:
			_show_box(Vector3(0.9, 0.9, 0.03), Vector3(hood_x + (i - 1.5) * hood.x / 4.0, _deck_height + 1.45, center.z + side * hood.z / 2.0), dark)
		var lamp := _show_box(Vector3(0.05, 0.24, 0.24), Vector3(front + 0.39, _deck_height + 1.6, center.z + side * 0.7), _headlight())
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_show_box(Vector3(cab.x + 0.2, 0.08, cab.z + 0.1), cab_at + Vector3(0, cab.y / 2.0, 0), dark)
	_show_box(Vector3(0.7, 0.35, 0.35), Vector3(hood_x + 1.0, _deck_height + hood.y + 0.15, center.z), dark)
	# Snowplough and lights in front.
	_show_box(Vector3(0.12, 0.6, 2.6), Vector3(front - 0.04, 0.55, center.z), _plain_material(YELLOW, 0.1, 0.6))
	var beam := SpotLight3D.new()
	beam.position = Vector3(front + 0.2, _deck_height + 1.6, center.z)
	beam.rotation.y = PI / 2.0
	beam.rotation.z = 0.0
	beam.light_color = Color(1.0, 0.9, 0.7)
	beam.light_energy = 3.0
	beam.spot_range = 16.0
	beam.spot_angle = 28.0
	_level.add_child(beam)


## The plate between two wagons, over their coupling.
func _gangway(row: int, col: int) -> void:
	_solid(Vector3(_cell, DECK, _cell), _level.cell_center(col, row) + Vector3(0, _deck_height - DECK / 2.0, 0),
		Surfaces.get_material(Surfaces.RAMP))
	_solid(Vector3(_cell, 0.3, 0.4), _level.cell_center(col, row) + Vector3(0, 0.5, 0), _plain_material(DARK, 0.4, 0.6))


# ---------------------------------------------------------- tracks and quays --

## Ballast, sleepers and rails along a whole row (hidden where a quay covers
## them), going into the buildings at both ends through a tunnel.
func _track(row: int) -> void:
	var width: float = (_level.columns() - 2) * _cell
	var center: Vector3 = (_level.cell_center(0, row) + _level.cell_center(_level.columns() - 1, row)) / 2.0
	_show_box(Vector3(width, 0.02, _cell), center + Vector3(0, 0.01, 0), Surfaces.get_material(Surfaces.BALLAST))
	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.24, 0.05, 2.4)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = sleeper
	many.instance_count = int(width / SLEEPER_GAP)
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, center + Vector3((i + 0.5) * SLEEPER_GAP - width / 2.0, 0.035, 0)))
	var sleepers := MultiMeshInstance3D.new()
	sleepers.multimesh = many
	sleepers.material_override = _plain_material(WOOD, 0.0, 0.9)
	_level.add_child(sleepers)
	for side in [-1.0, 1.0]:
		_show_box(Vector3(width, 0.07, 0.07), center + Vector3(0, 0.09, side * GAUGE / 2.0), _plain_material(STEEL, 0.85, 0.35))
		var mouth := center + Vector3(side * width / 2.0, 0, 0)
		_show_box(Vector3(0.06, 4.4, _cell + 0.6), mouth + Vector3(0, 2.2, 0), Surfaces.get_material(Surfaces.UPPER))
		_show_box(Vector3(0.1, 4.0, _cell - 0.1), mouth + Vector3(0, 2.0, 0), _plain_material(Color(0.004, 0.004, 0.005), 0.0, 1.0))


## Concrete quays, with a yellow line along the edges.
func _quays() -> void:
	for row in _level.rows():
		var col := 0
		while col < _level.columns():
			if not _is_quay(col, row):
				col += 1
				continue
			var end := col
			while _is_quay(end + 1, row):
				end += 1
			var center: Vector3 = (_level.cell_center(col, row) + _level.cell_center(end, row)) / 2.0
			_level.static_box(Vector3((end - col + 1) * _cell, _deck_height, _cell), center + Vector3(0, _deck_height / 2.0, 0),
				Surfaces.get_material(Surfaces.UPPER))
			for at in range(col, end + 1):
				for step in [-1, 1]:
					var next: String = _level.ground[row + step][at]
					if Surfaces.theme == "" and not _is_quay(at, row + step) and not "^v<>#X".contains(next):
						_show_box(Vector3(_cell, 0.01, 0.14),
							_level.cell_center(at, row) + Vector3(0, _deck_height + 0.005, step * (_cell / 2.0 - 0.3)),
							_plain_material(YELLOW, 0.0, 0.7))
			col = end + 1


func _is_quay(col: int, row: int) -> bool:
	return col < _level.columns() and _level.QUAY_CHARS.contains(_level.ground[row][col])


# ----------------------------------------------------------------- helpers --

func _solid(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body: StaticBody3D = _level.static_box(size, at, material)
	body.set_meta("metal", true)
	return body


## Sheet metal: shots can go through.
func _thin(size: Vector3, at: Vector3, material: Material) -> void:
	_solid(size, at, material).set_meta("thin", true)


func _show(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.position = at
	_level.add_child(shown)
	return shown


func _show_box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _show(mesh, at, material)


func _plain_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	if not _plain.has(color):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.metallic = metallic
		made.roughness = roughness
		_plain[color] = made
	return _plain[color]


func _headlight() -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.95, 0.8)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.9, 0.7)
	glow.emission_energy_multiplier = 5.0
	return glow
