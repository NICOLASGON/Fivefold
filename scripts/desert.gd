extends RefCounted
## What makes a desert town of a map: doorways and windows in its walls (see
## level.gd for their characters), then cornices, shutters and awnings on the
## fronts of its buildings, only for show.

const Surfaces := preload("res://scripts/surfaces.gd")

const DOOR_HEIGHT := 3.0
const POST := 0.35  # width of the stone on each side of a doorway
const LEAF := Vector3(0.1, 2.9, 1.1)
const SILL := 1.15
const WINDOW_TOP := 2.4
const CLOTHS := [Color(0.55, 0.16, 0.1), Color(0.12, 0.3, 0.38), Color(0.72, 0.6, 0.4)]
const SIDES := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]

var _level: Node3D
var _cell: float


func _init(level: Node3D) -> void:
	_level = level
	_cell = level.CELL


func build() -> void:
	for row in range(1, _level.rows() - 1):
		for col in range(1, _level.columns() - 1):
			match _level.ground[row][col]:
				"D": _doorway(col, row)
				"W": _window(col, row)
	_dress_fronts()


# --------------------------------------------------------------- openings --

## How high the wall goes there: as high as the buildings it stands between.
func _top(col: int, row: int) -> float:
	for side: Vector2i in SIDES:
		if _level.ground[row + side.y][col + side.x] == "X":
			return _level.OUTER_HEIGHT
	return _level.WALL_HEIGHT


## Turned so that its own X axis runs along the wall.
func _along_wall(col: int, row: int) -> Basis:
	return Basis.IDENTITY if _level.is_wall_cell(col - 1, row) else Basis(Vector3.UP, PI / 2.0)


func _part(col: int, row: int, size: Vector3, at: Vector3, kind: String) -> StaticBody3D:
	var turned := _along_wall(col, row)
	var body: StaticBody3D = _level.static_box(size, _level.cell_center(col, row) + turned * at, Surfaces.get_material(kind))
	body.basis = turned
	return body


## A gap in the wall, its two wooden leaves open towards the attackers.
func _doorway(col: int, row: int) -> void:
	var over := _top(col, row) - DOOR_HEIGHT
	_part(col, row, Vector3(_cell, over, _cell), Vector3(0, DOOR_HEIGHT + over / 2.0, 0), Surfaces.WALL)
	for side: float in [-1.0, 1.0]:
		_part(col, row, Vector3(POST, DOOR_HEIGHT, _cell), Vector3(side * (_cell - POST) / 2.0, DOOR_HEIGHT / 2.0, 0), Surfaces.WALL)
		_part(col, row, LEAF, Vector3(side * (_cell / 2.0 - POST + LEAF.x / 2.0), LEAF.y / 2.0, (_cell + LEAF.z) / 2.0),
			Surfaces.PLATFORM).set_meta("thin", true)  # shots can go through


## A gap too high to walk through, but not to shoot through.
func _window(col: int, row: int) -> void:
	var over := _top(col, row) - WINDOW_TOP
	_part(col, row, Vector3(_cell, SILL, _cell), Vector3(0, SILL / 2.0, 0), Surfaces.WALL)
	_part(col, row, Vector3(_cell, over, _cell), Vector3(0, WINDOW_TOP + over / 2.0, 0), Surfaces.WALL)


# ----------------------------------------------------------------- fronts --

func _dress_fronts() -> void:
	var cornices: Array[Transform3D] = []
	var shutters: Array[Transform3D] = []
	var frames: Array[Transform3D] = []
	var cloths: Array = [[], [], []]
	var count := 0
	for row in range(1, _level.rows() - 1):
		for col in range(1, _level.columns() - 1):
			if _level.is_wall_cell(col, row) or "DW".contains(_level.ground[row][col]):
				continue
			for side: Vector2i in SIDES:
				if _level.ground[row + side.y][col + side.x] != "X":
					continue
				count += 1
				# Z out of the wall, from the foot of the front.
				var out := Vector3(-side.x, 0, -side.y)
				var turned := Basis(Vector3.UP, atan2(out.x, out.z))
				var foot: Vector3 = _level.cell_center(col, row) - out * _cell / 2.0
				cornices.append(Transform3D(turned, foot + Vector3(0, _level.OUTER_HEIGHT - 0.2, 0)))
				if count % 2 == 0:
					shutters.append(Transform3D(turned, foot + Vector3(0, 5.9, 0)))
					frames.append(Transform3D(turned, foot + Vector3(0, 5.0, 0)))
				if count % 5 == 0 and _level.upper_at(col, row) == " ":
					cloths[count % CLOTHS.size()].append(Transform3D(turned * Basis(Vector3.RIGHT, 0.4), foot + out * 0.6 + Vector3(0, 3.2, 0)))
	_many(cornices, Vector3(_cell + 0.24, 0.4, 0.24), Surfaces.get_material(Surfaces.UPPER))
	_many(shutters, Vector3(1.1, 1.6, 0.1), Surfaces.get_material(Surfaces.PLATFORM))
	_many(frames, Vector3(1.4, 0.16, 0.3), Surfaces.get_material(Surfaces.UPPER))
	for i in CLOTHS.size():
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = CLOTHS[i]
		cloth.roughness = 1.0
		_many(cloths[i], Vector3(2.4, 0.04, 1.3), cloth)


func _many(places: Array, size: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = box
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = material
	_level.add_child(shown)
