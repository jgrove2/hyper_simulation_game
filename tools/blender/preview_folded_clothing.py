"""Previews of the folded clothes: a smooth close-up of all six, 128 px views of each from the game's
35 degree camera at four yaws, and the pile at in-game scale beside the void creature.

blender -b -P tools/blender/preview_folded_clothing.py -- <void_creature.glb> <folded_clothing.blend> <out_dir>
(folded_clothing.blend is written by build_folded_clothing.py.)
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
NAMES = ["LinenShirtFolded", "LinenTunicFolded", "LinenTrousersFolded",
         "LinenBreechesFolded", "LinenShortsFolded", "LinenHoodedCapeFolded"]
YAWS = (0, 45, 90, 180)

scene, arm = load_rig(RIG)
relax_arms(arm)
body = [o for o in (arm, *arm.children_recursive) if o.type == "MESH"]
clothes = append_objects(SOURCE, NAMES)
studio = Studio(scene)


def only(*objs):
    for o in scene.objects:
        if o.type == "MESH":
            o.hide_render = o not in objs


# 1) close-up of all six laid out in two rows, from two angles
only(*clothes)
for i, o in enumerate(clothes):
    o.matrix_world = Matrix.Translation(((i % 3) * 0.32 - 0.32, (i // 3) * -0.32 + 0.16, 0))
views = [studio.shoot(f"close_{y}", y, p, 1.05, 900, Vector((0, 0, 0.02))) for y, p in ((0, 55), (25, 35))]
save_side_by_side(views, os.path.join(OUT, "folded_clothing_closeup.png"))

# 2) 128 px, each filling the frame, game camera pitch, four yaws
rows = []
for o in clothes:
    only(o)
    o.matrix_world = Matrix.Identity(4)
    rows.append([pixelize(studio.shoot(f"{o.name}_{y}", y, 35, 0.36, 1024, Vector((0, 0, 0.02))), 128)
                 for y in YAWS])
save_sheet(rows, 128, 2, os.path.join(OUT, "folded_clothing_pixel128.png"))

# 3) in-game scale (~53 px/m): the creature with the six on the ground in front of it
only(*body, *clothes)
for i, o in enumerate(clothes):
    o.matrix_world = Matrix.Translation(((i % 3) * 0.32 - 0.32, -0.35 - (i // 3) * 0.3, 0))
tiles = [pixelize(studio.shoot(f"scale_{y}", y, 35, 2.4, 1024, Vector((0, -0.3, 0.7))), 128) for y in (0, 30)]
save_sheet([tiles], 128, 4, os.path.join(OUT, "folded_clothing_ingame_scale.png"))
print("done")
