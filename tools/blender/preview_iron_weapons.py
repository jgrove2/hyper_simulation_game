"""Pixel previews of the iron longsword and iron spear on the void creature: carried (longsword in its
scabbard on the left hip, spear slung across the back) and drawn in the right hand, at the game's 128 px
from six sides, plus a smooth close-up next to the plain sword for scale.

blender -b -P tools/blender/preview_iron_weapons.py -- <void_creature.glb> <iron_longsword.blend> \
    <iron_spear.blend> <sword.blend> <out_dir>
(the .blend files are written by build_iron_weapons.py and build_sword.py.)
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

RIG, LONGSWORD, SPEAR, SWORD, OUT = script_args()[:5]
os.makedirs(OUT, exist_ok=True)
# Where the guard sits above the scabbard's mouth (build_iron_weapons.py's L_GUARD_BOTTOM * SCALE).
GUARD_BOTTOM = 0.08 * 0.81
YAWS = (0, 45, 90, 135, 180, 270)

scene, arm = load_rig(RIG)
relax_arms(arm)
longsword, sheath = append_objects(LONGSWORD, ["IronLongsword", "IronLongswordSheath"])
(spear,) = append_objects(SPEAR, ["IronSpear"])
(sword,) = append_objects(SWORD, ["Sword"])
sword.hide_render = True
hidden = []


def show(*objs):
    for o in (longsword, sheath, spear):
        o.hide_render = o not in objs


def hips():
    return arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head


def grip_point():
    pb = arm.pose.bones["mixamorig:RightHand"]
    return (arm.matrix_world @ pb.matrix) @ Vector((0, 0.06, -0.008))


def longsword_carried():
    show(longsword, sheath)
    # as the sword: left hip, hilt forward and up, scabbard running down and back
    place(sheath, frame(hips() + Vector((0.14, -0.04, 0.025)), (-0.12, -0.55, 0.83), (0, 0, 1)))
    place(longsword, sheath.matrix_world @ Matrix.Translation((0, 0, GUARD_BOTTOM)) @ Matrix.Rotation(math.pi, 4, "Y"))


def longsword_drawn():
    show(longsword, sheath)
    place(longsword, frame(grip_point(), (-0.2, -1.0, 0.45), (1, 0, 0)))


def spear_carried():
    show(spear)
    # across the back: the grip behind the left hip, the head up over the right shoulder
    place(spear, frame(hips() + Vector((0.12, 0.17, 0.0)), (-0.42, 0.06, 0.9), (1, 0, 0.4)))


def spear_drawn():
    show(spear)
    # point forward and a little down, ready to thrust
    place(spear, frame(grip_point(), (-0.08, -1.0, 0.12), (1, 0, 0)))


studio = Studio(scene)
for name, poses in (("iron_longsword", (("carried", longsword_carried), ("drawn", longsword_drawn))),
                    ("iron_spear", (("carried", spear_carried), ("drawn", spear_drawn)))):
    rows = []
    for state, pose in poses:
        pose()
        rows.append([
            pixelize(studio.shoot(f"{name}_{state}_{y}", y, 35, 2.4, 128 * 8, Vector((0, 0, 0.8))), 128)
            for y in YAWS
        ])
    save_sheet(rows, 128, 3, os.path.join(OUT, f"{name}_on_body_128px.png"))

# close-up: plain sword, iron longsword, its scabbard and the spear side by side, laid flat to the camera
for o in (arm, *arm.children):
    o.hide_render = True
for o in (sword, longsword, sheath, spear):
    o.hide_render = False
sword.matrix_world = Matrix.Translation((-0.45, 0, 0.0))
longsword.matrix_world = Matrix.Translation((-0.15, 0, 0.0))
sheath.matrix_world = Matrix.Translation((0.12, 0, 0.62))
spear.matrix_world = Matrix.Translation((0.42, 0, 0.6))
views = [studio.shoot(f"close_{y}", y, p, 2.0, 900, Vector((0.0, 0, 0.42))) for y, p in ((0, 5), (60, 20))]
save_side_by_side(views, os.path.join(OUT, "iron_weapons_closeup.png"))
print("done")
