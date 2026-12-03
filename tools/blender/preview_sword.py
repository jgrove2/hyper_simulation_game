"""Pixel previews of the sword on the void creature: sheathed on the left hip and drawn in the
right hand, at the game's 128 px from six sides, plus a smooth close-up.

blender -b -P tools/blender/preview_sword.py -- <void_creature.glb> <sword.blend> <out_dir>
(sword.blend is written by build_sword.py.)
"""
import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args  # noqa: E402
from preview_kit import (  # noqa: E402
    Studio, append_objects, frame, load_rig, pixelize, place, relax_arms, save_sheet,
    save_side_by_side,
)

RIG, SWORD, OUT = script_args()[:3]
os.makedirs(OUT, exist_ok=True)
# Where the guard sits above the scabbard's mouth (build_sword.py's GUARD_BOTTOM * SCALE).
GUARD_BOTTOM = 0.09 * 0.81
YAWS = (0, 45, 90, 135, 180, 270)

scene, arm = load_rig(RIG)
relax_arms(arm)
sword, sheath = append_objects(SWORD, ["Sword", "SwordSheath"])


def sheathed():
    # Left hip: mouth at the waist beside the hip, hilt forward and up for a right-hand cross draw;
    # scabbard runs down and back (~35 deg from vertical) and a little out from the leg.
    hips = arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head
    place(sheath, frame(hips + Vector((0.14, -0.04, 0.025)), (-0.12, -0.55, 0.83), (0, 0, 1)))
    place(sword, sheath.matrix_world @ Matrix.Translation((0, 0, GUARD_BOTTOM)) @ Matrix.Rotation(math.pi, 4, "Y"))


def drawn():
    pb = arm.pose.bones["mixamorig:RightHand"]
    grip = (arm.matrix_world @ pb.matrix) @ Vector((0, 0.06, -0.008))
    # relaxed guard: blade forward and a little up and out
    place(sword, frame(grip, (-0.2, -1.0, 0.45), (1, 0, 0)))


studio = Studio(scene)
rows = []
for state, pose in (("sheathed", sheathed), ("drawn", drawn)):
    pose()
    rows.append([
        pixelize(studio.shoot(f"{state}_{y}", y, 35, 2.4, 128 * 8, Vector((0, 0, 0.75))), 128)
        for y in YAWS
    ])
save_sheet(rows, 128, 3, os.path.join(OUT, "sword_on_body_128px.png"))

# close-up of the sword and scabbard on their own
for o in (arm, *arm.children):
    o.hide_render = True
sword.matrix_world = Matrix.Identity(4)
sheath.matrix_world = Matrix.Translation((0.25, 0, 0.75))
views = [studio.shoot(f"close_{y}", y, p, 1.2, 720, Vector((0.12, 0, 0.36))) for y, p in ((0, 5), (60, 20))]
save_side_by_side(views, os.path.join(OUT, "sword_closeup.png"))
print("done")
