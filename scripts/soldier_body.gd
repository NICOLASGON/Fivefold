extends RefCounted
## The soldier's body: modelled in Blender, put on the pivots the game animates.
##
## The meshes and their textures come from tools/characters/build_soldier.py
## (assets/characters). In soldier.glb each pivot has up to three meshes:
## <pivot>_shell (neutral parts), <pivot>_team (painted in the team's colour)
## and <pivot>_glow (visor and lights).

const Meshes := preload("res://assets/characters/soldier.glb")
const Albedo := preload("res://assets/characters/soldier_albedo.png")
const Normals := preload("res://assets/characters/soldier_normal.png")
## Red: occlusion, green: roughness, blue: metal.
const Surface := preload("res://assets/characters/soldier_orm.png")

const GLOW_ENERGY := 2.6


## Baked maps, tinted by the material's colour.
static func painted() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = Albedo
	material.normal_enabled = true
	material.normal_texture = Normals
	material.roughness_texture = Surface
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic = 1.0
	material.metallic_texture = Surface
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.ao_enabled = true
	material.ao_texture = Surface
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return material


## Colour of the lights of a team: its own, much lighter.
static func light_up(glow: StandardMaterial3D, color: Color) -> void:
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = color.lerp(Color.WHITE, 0.4)
	glow.emission_energy_multiplier = GLOW_ENERGY


## Dresses the pivots (name in soldier.glb -> pivot).
static func dress(pivots: Dictionary, team: Material, glow: Material) -> void:
	var layers := {"shell": painted(), "team": team, "glow": glow}
	var source := Meshes.instantiate()
	for pivot_name: String in pivots:
		for layer: String in layers:
			var part := source.find_child("%s_%s" % [pivot_name, layer], true, false) as MeshInstance3D
			if part == null:
				continue
			var shown := MeshInstance3D.new()
			shown.name = layer.capitalize()
			shown.mesh = part.mesh
			shown.material_override = layers[layer]
			pivots[pivot_name].add_child(shown)
	source.free()
