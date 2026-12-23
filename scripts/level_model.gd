extends "res://scripts/level.gd"
## A map to look at, not to play on (menus): the real one, with its crates and
## the light of the match, without what only the game needs nor what would hide
## its floor: the buildings all around, and the top of the others.

## The only layer its own sun lights, so that it doesn't reach what is around.
const LAYER := 2


## The buildings are cut at this height, as low as the walls.
const CUT := WALL_HEIGHT


func _ready() -> void:
	# The look of the surfaces goes by the last map built: give it back to the real one.
	var theme: String = Surfaces.theme
	super()
	_build_low_buildings()
	_drop_what_hung()
	_pile_crates()
	for piece: VisualInstance3D in find_children("*", "GeometryInstance3D", true, false):
		piece.layers = LAYER
	Surfaces.theme = theme


## What is shown of a map: all but the row of buildings that closes it, so that
## its floor is seen up to the edge.
static func shown_size(map_id: String) -> Vector2:
	return map_size(map_id) - Vector2.ONE * 2.0 * CELL


## The floor stops where the outer buildings were, and nothing is higher than CUT
## but what stands on the upper floor.
func static_box(size: Vector3, pos: Vector3, material: Material) -> StaticBody3D:
	var world := world_size()
	if size.x == world.x and size.z == world.y:
		size -= Vector3(2.0 * CELL, 0, 2.0 * CELL)
	elif size.y == OUTER_HEIGHT:
		size = Vector3.ONE * 0.01  # a building: see _build_low_buildings
		pos.y = -0.5
	elif is_equal_approx(pos.y + size.y / 2.0, OUTER_HEIGHT):
		# Over a doorway.
		var bottom := pos.y - size.y / 2.0
		size.y = maxf(CUT - bottom, 0.01)
		pos.y = bottom + size.y / 2.0
	return super(size, pos, material)


func _build_low_buildings() -> void:
	for row in range(1, rows() - 1):
		var col := 1
		while col < columns() - 1:
			if ground[row][col] != "X":
				col += 1
				continue
			var end := col
			while end + 1 < columns() - 1 and ground[row][end + 1] == "X":
				end += 1
			var center := (cell_center(col, row) + cell_center(end, row)) / 2.0
			center.y = CUT / 2.0
			super.static_box(Vector3((end - col + 1) * CELL, CUT, CELL), center, Surfaces.get_material(Surfaces.WALL))
			col = end + 1


## Lamps, awnings, tunnels... that were on the walls taken away.
func _drop_what_hung() -> void:
	var half := shown_size(map) / 2.0 - Vector2.ONE * 0.7
	var hung := func(at: Vector3) -> bool: return absf(at.x) > half.x or absf(at.z) > half.y
	for child in get_children():
		if child is MultiMeshInstance3D:
			var many: MultiMesh = child.multimesh
			for i in many.instance_count:
				var at := many.get_instance_transform(i)
				if at.origin.y > CUT or (at.origin.y > 1.0 and hung.call(at.origin)):
					many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		elif child is Node3D and child != _nav_region and child.position.y > 1.0 and hung.call(child.position):
			child.visible = false


func _bake_navigation() -> void:
	pass


## The same piles, of the same colours, as in the match (see _spawn_crates in main.gd).
func _pile_crates() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var layout := [Vector3(-0.53, 0.5, -0.53), Vector3(0.53, 0.5, -0.53), Vector3(-0.53, 0.5, 0.53), Vector3(0.0, 1.52, -0.2)]
	for spot: Vector3 in crate_piles:
		var hue := rng.randf()
		for offset: Vector3 in layout:
			var crate := MeshInstance3D.new()
			crate.mesh = BoxMesh.new()
			crate.material_override = Surfaces.crate(Color.from_hsv(fmod(hue + rng.randf_range(-0.06, 0.06) + 1.0, 1.0), 0.6, 0.75))
			crate.position = spot + offset
			add_child(crate)


## The low warm sun of the match (see _setup_environment in main.gd).
static func sun() -> DirectionalLight3D:
	var made := DirectionalLight3D.new()
	made.rotation_degrees = Vector3(-38, 35, 0)
	made.light_color = Color(1.0, 0.88, 0.72)
	made.light_energy = 1.9
	made.light_cull_mask = LAYER
	made.shadow_enabled = true
	made.shadow_blur = 1.2
	return made
