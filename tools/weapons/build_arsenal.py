"""Builds the weapons and the bomb in Blender: models them (arsenal.py), bakes
their textures and exports them.

    blender --background --factory-startup --python tools/weapons/build_arsenal.py -- SET [options]

    SET             guns, gear or support (see SETS in arsenal.py); each has its own
                    files, so they can be built at the same time
    --only NAMES    only these ones, separated by commas (for previews)
    --preview DIR   only renders pictures into DIR (fast, writes nothing else)

Writes assets/weapons/<SET>.glb and its three textures. In the .glb every
piece has up to three meshes, <piece>_<shell|team|glow>, like the soldiers.
"""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(os.path.dirname(HERE), "characters")]
sys.dont_write_bytecode = True
import arsenal  # noqa: E402
import build_soldier as studio  # noqa: E402
import kit  # noqa: E402

OUT = os.path.join(studio.ROOT, "assets", "weapons")
studio.FINISHES["hazard"] = ((0.62, 0.27, 0.025), 0.42, 0.05, 0.8, (0.30, 0.31, 0.33))
LAYERS = ("team", "glow")


def assemble(materials):
    groups = {}
    for piece, kind, obj in kit.PARTS:
        obj.data.materials.clear()
        obj.data.materials.append(materials[kind])
        groups.setdefault((piece, kind if kind in LAYERS else "shell"), []).append(obj)
    return {key: studio.join(objects, "%s_%s" % key) for key, objects in groups.items()}


def preview(folder, parts):
    """Each piece from its right side and in perspective from the front left."""
    studio.use_cycles(20)
    scene = bpy.context.scene
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1100, 620
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("studio")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.40, 0.48, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    for at, power, size in (((1.6, 1.8, -0.8), 45, 0.8), ((-1.8, 1.2, -1.4), 40, 1.0), ((0.4, 1.6, 1.8), 40, 0.8)):
        light = bpy.data.lights.new("light", "AREA")
        light.energy, light.size = power, size
        obj = bpy.data.objects.new("light", light)
        obj.location = kit.to_blender(at)
        obj.rotation_euler = (-obj.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = "ORTHO"
    camera.data.clip_start = 0.01
    pieces = {}
    for (piece, _layer), obj in parts.items():
        pieces.setdefault("bomb" if piece.startswith("bomb") else piece, []).append(obj)
    for piece, objects in pieces.items():
        for obj in parts.values():
            obj.hide_render = obj not in objects
        corners = [obj.matrix_world @ v.co for obj in objects for v in obj.data.vertices]
        low = Vector([min(c[k] for c in corners) for k in range(3)])
        high = Vector([max(c[k] for c in corners) for k in range(3)])
        for name, way in (("side", (1, 0, 0)), ("angle", (-0.75, 0.5, 0.55) if piece not in arsenal.SETS["gear"] else (0.5, 0.9, 0.8))):
            way = kit.to_blender(way).normalized()
            turn = way.to_track_quat("Z", "Y")
            camera.rotation_euler = turn.to_euler()
            camera.location = (low + high) / 2 + way * 3
            seen = [turn.inverted() @ (c - (low + high) / 2) for c in corners]
            camera.data.ortho_scale = max(max(abs(p.x) for p in seen) * 2, max(abs(p.y) for p in seen) * 2 * 1100 / 620) * 1.06
            scene.render.filepath = os.path.join(folder, f"{piece}_{name}.png")
            bpy.ops.render.render(write_still=True)


def main():
    options = sys.argv[sys.argv.index("--") + 1:]
    chosen = options[0]
    names = arsenal.SETS[chosen]
    if "--only" in options:
        names = options[options.index("--only") + 1].split(",")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in names:
        getattr(arsenal, name)()
    made = {name: studio.make_material(name) for name in studio.FINISHES}
    parts = assemble({name: entry[0] for name, entry in made.items()})
    studio.cull(parts)
    for key, obj in sorted(parts.items()):
        print("  ", *key, sum(len(f.vertices) - 2 for f in obj.data.polygons))
    if "--preview" in options:
        preview(options[options.index("--preview") + 1], parts)
        return

    baked = [obj for (_piece, layer), obj in parts.items() if layer != "glow"]
    studio.unwrap(baked)
    # Side by side while baking, or they would shade one another.
    spots = {piece: k for k, piece in enumerate(sorted({piece for piece, _layer in parts}))}
    for (piece, _layer), obj in parts.items():
        obj.location.x = 0.0 if piece.startswith("bomb") else 3.0 * (spots[piece] + 1)
    bpy.context.view_layer.update()
    images = studio.bake(baked, [entry for name, entry in made.items() if name != "glow"], OUT, chosen)
    for obj in parts.values():
        obj.location.x = 0.0
    plain = studio.textured(images, "Plain", (1, 1, 1))
    for (_piece, layer), obj in parts.items():
        if layer != "glow":
            studio.replace_material(obj, plain)
    studio.activate(list(parts.values()))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, chosen + ".glb"), export_format="GLB", use_selection=True,
        export_materials="NONE", export_animations=False, export_yup=True)
    print("written", OUT)


main()
