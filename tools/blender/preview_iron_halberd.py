"""Pixel previews of the iron halberd on the void creature: carried (slung across the back) and drawn in
the right hand, at the game's 128 px from six sides, plus a smooth close-up next to the iron spear for
scale and a close-up of the head.

blender -b -P tools/blender/preview_iron_halberd.py -- <void_creature.glb> <iron_halberd.blend> \
    <iron_spear.blend> <out_dir>
(the .blend files are written by build_iron_halberd.py and build_iron_weapons.py.)
"""
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args  # noqa: E402
from preview_kit import (  # noqa: E402
    Studio, append_objects, frame, load_rig, pixelize, place, relax_arms, save_sheet, save_side_by_side,
)

RIG, HALBERD, SPEAR, OUT = script_args()[:4]
os.makedirs(OUT, exist_ok=True)
YAWS = (0, 45, 90, 135, 180, 270)

scene, arm = load_rig(RIG)
relax_arms(arm)
(halberd,) = append_objects(HALBERD, ["IronHalberd"])
(spear,) = append_objects(SPEAR, ["IronSpear"])
spear.hide_render = True


def hips():
    return arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head


def grip_point():
    pb = arm.pose.bones["mixamorig:RightHand"]
    return (arm.matrix_world @ pb.matrix) @ Vector((0, 0.06, -0.008))


def carried():
    # across the back like the spear: the grip behind the left hip, the head up over the right shoulder,
    # the axe facing out
    place(halberd, frame(hips() + Vector((0.12, 0.17, 0.0)), (-0.42, 0.06, 0.9), (1, 0, 0.4)))


def drawn():
    # held upright and a little forward, axe edge facing the enemy
    place(halberd, frame(grip_point(), (0.0, -0.35, 1.0), (0, -1, 0)))


studio = Studio(scene)
rows = []
for state, pose in (("carried", carried), ("drawn", drawn)):
    pose()
    rows.append([
        pixelize(studio.shoot(f"iron_halberd_{state}_{y}", y, 35, 2.6, 128 * 8, Vector((0, 0, 0.85))), 128)
        for y in YAWS
    ])
save_sheet(rows, 128, 3, os.path.join(OUT, "iron_halberd_on_body_128px.png"))

# close-up: the spear and the halberd side by side, laid flat to the camera
for o in (arm, *arm.children):
    o.hide_render = True
spear.hide_render = False
spear.matrix_world = Matrix.Translation((-0.2, 0, 0.6))
halberd.matrix_world = Matrix.Translation((0.15, 0, 0.6))
views = [studio.shoot(f"close_{y}", y, p, 2.3, 900, Vector((0.0, 0, 0.75))) for y, p in ((0, 5), (60, 20))]
save_side_by_side(views, os.path.join(OUT, "iron_halberd_closeup.png"))

# the head, up close from the flat and at an angle
spear.hide_render = True
halberd.matrix_world = Matrix.Translation((0, 0, 0))
head = Vector((0.0, 0, 0.98))
views = [studio.shoot(f"head_{y}", y, p, 0.6, 900, head) for y, p in ((0, 5), (40, 25), (90, 10))]
save_side_by_side(views, os.path.join(OUT, "iron_halberd_head.png"))
print("done")
