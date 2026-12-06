"""Export each garment of a linen_<sex>.blend as a game-scale glb (garment + Armature).

python export_glb.py -- <linen_x.blend> <out_dir> [game_male_h=1.5]
"""
import os
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
GAME_MALE_H = float(argv[2]) if len(argv) > 2 else 1.5
bpy.ops.wm.open_mainfile(filepath=SRC)
arm = bpy.data.objects["Armature"]
garments = [o for o in bpy.data.objects if o.get("garment")]
s = GAME_MALE_H / 1.80
arm.scale = (s, s, s)
bpy.ops.object.select_all(action="DESELECT")
for o in [arm, bpy.data.objects["Body"], *garments]:
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
os.makedirs(OUT, exist_ok=True)
for g in garments:
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True); g.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(OUT, f"{g.name}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_skins=True, export_animations=False, export_apply=False,
                              export_yup=True, export_vertex_color="ACTIVE",
                              export_active_vertex_color_when_no_material=True)
    print("wrote", path, round(os.path.getsize(path) / 1024), "KB")
