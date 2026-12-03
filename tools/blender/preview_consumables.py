"""Previews of the health potion and bread: smooth close-ups, 128 px pixel views (object filling
the frame, as PixelModel draws a pickup), and in-game scale beside the void creature.

blender -b -P tools/blender/preview_consumables.py -- <void_creature.glb> <consumables.blend> <out_dir>
(consumables.blend is written by build_consumables.py.)
"""
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args  # noqa: E402
from preview_kit import (  # noqa: E402
    Studio, append_objects, load_rig, pixelize, relax_arms, save_sheet, save_side_by_side,
)

RIG, SOURCE, OUT = script_args()[:3]
os.makedirs(OUT, exist_ok=True)
YAWS = (0, 45, 90, 135)

scene, arm = load_rig(RIG)
relax_arms(arm)
body = [arm, *arm.children_recursive]
potion, bread = append_objects(SOURCE, ["HealthPotion", "Bread"])
studio = Studio(scene)


def only(*objs):
    """Renders only these meshes."""
    for o in scene.objects:
        if o.type == "MESH":
            o.hide_render = o not in objs


# 1) smooth close-ups, two angles each
only(potion, bread)
potion.matrix_world = Matrix.Translation((-0.1, 0, 0))
bread.matrix_world = Matrix.Translation((0.1, 0, 0))
views = [studio.shoot(f"close_{y}", y, p, 0.42, 720, Vector((0, 0, 0.11))) for y, p in ((0, 10), (35, 30))]
save_side_by_side(views, os.path.join(OUT, "consumables_closeup.png"))

# 2) 128 px, each object filling the frame (35 deg camera like the game), four yaws
rows = []
for obj, centre in ((potion, 0.115), (bread, 0.07)):
    only(obj)
    obj.matrix_world = Matrix.Identity(4)
    rows.append([
        pixelize(studio.shoot(f"{obj.name}_{y}", y, 35, 0.34, 1024, Vector((0, 0, centre))), 128)
        for y in YAWS
    ])
save_sheet(rows, 128, 3, os.path.join(OUT, "consumables_pixel128.png"))

# 3) in-game scale (~53 px/m) beside the creature: on the ground, and at 1.5x pickup size
only(*[o for o in body if o.type == "MESH"], potion, bread)
tiles = []
for s in (1.0, 1.5):
    potion.matrix_world = Matrix.Translation((-0.35, -0.15, 0)) @ Matrix.Scale(s, 4)
    bread.matrix_world = Matrix.Translation((0.35, -0.15, 0)) @ Matrix.Scale(s, 4)
    tiles.append(pixelize(studio.shoot(f"scale_{s}", 20, 35, 2.4, 1024, Vector((0, 0, 0.75))), 128))
save_sheet([tiles], 128, 4, os.path.join(OUT, "consumables_ingame_scale.png"))
print("done")
