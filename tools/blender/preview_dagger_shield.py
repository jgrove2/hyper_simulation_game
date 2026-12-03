"""Pixel previews of the dagger and wooden shield on the void creature: dagger sheathed on the
right hip with the shield slung on the back, then dagger drawn with the shield on the left arm,
at the game's 128 px from six sides, plus a smooth close-up.

blender -b -P tools/blender/preview_dagger_shield.py -- <void_creature.glb> <dagger_shield.blend> <out_dir>
(dagger_shield.blend is written by build_dagger_shield.py.)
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

RIG, SOURCE, OUT = script_args()[:3]
os.makedirs(OUT, exist_ok=True)
# Where the guard sits above the sheath's mouth (build_dagger_shield.py's guard * SCALE).
GUARD_BOTTOM = 0.055 * 0.81
YAWS = (0, 45, 90, 135, 180, 270)

scene, arm = load_rig(RIG)
relax_arms(arm, left_forearm=-70)
dagger, sheath, shield = append_objects(SOURCE, ["Dagger", "DaggerSheath", "Shield"])


def sheathed():
    # Dagger: right hip, hilt up and a little forward, blade down. Shield: slung on the back.
    hips = arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head
    place(sheath, frame(hips + Vector((-0.15, -0.02, 0.0)), (0.1, -0.35, 0.93), (0, 0, 1)))
    place(dagger, sheath.matrix_world @ Matrix.Translation((0, 0, GUARD_BOTTOM)) @ Matrix.Rotation(math.pi, 4, "Y"))
    chest = arm.matrix_world @ arm.pose.bones["mixamorig:Spine2"].head
    # face pointing back (+Y in Blender), handle vertical, a little tilted
    m = frame(chest + Vector((0.0, 0.17, -0.12)), (0.15, 0.0, 1.0), (1, 0, 0))
    place(shield, m @ Matrix.Rotation(math.pi, 4, "Z"))


def drawn():
    pb = arm.pose.bones["mixamorig:RightHand"]
    grip = (arm.matrix_world @ pb.matrix) @ Vector((0, 0.05, -0.008))
    place(dagger, frame(grip, (-0.15, -1.0, 0.35), (1, 0, 0)))
    lh = arm.pose.bones["mixamorig:LeftHand"]
    lgrip = (arm.matrix_world @ lh.matrix) @ Vector((0, 0.05, 0.0))
    # shield held in front of the left side, face forward (-Y), handle vertical
    place(shield, frame(lgrip, (0.0, -0.25, 1.0), (1, 0, 0)))


studio = Studio(scene)
rows = []
for state, pose in (("sheathed", sheathed), ("drawn", drawn)):
    pose()
    rows.append([
        pixelize(studio.shoot(f"{state}_{y}", y, 35, 2.4, 128 * 8, Vector((0, 0, 0.75))), 128)
        for y in YAWS
    ])
save_sheet(rows, 128, 3, os.path.join(OUT, "dagger_shield_on_body_128px.png"))

# close-up of the three props on their own
for o in (arm, *arm.children):
    o.hide_render = True
dagger.matrix_world = Matrix.Translation((-0.2, 0, 0.05))
sheath.matrix_world = Matrix.Translation((-0.08, 0, 0.32))
shield.matrix_world = Matrix.Translation((0.28, 0.1, 0.22))
views = [studio.shoot(f"close_{y}", y, p, 0.9, 720, Vector((0.05, 0, 0.2))) for y, p in ((0, 5), (155, 15))]
save_side_by_side(views, os.path.join(OUT, "dagger_shield_closeup.png"))
print("done")
