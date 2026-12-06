"""Render outfits on a linen_<sex>.blend in the relaxed pose.

python render_outfits.py -- <linen_x.blend> <out_prefix> <outfit>[,<outfit>...] [views=front,back,side_r] [samples=24] [tpose]
outfit = garment names joined by '+', e.g. linen_tunic+linen_trousers
Writes <out_prefix>_<i>_<view>.png
"""
import math, os
import sys

import bpy
from mathutils import Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, PRE, OUTFITS = argv[0], argv[1], argv[2].split(",")
VIEWS = argv[3].split(",") if len(argv) > 3 else ["front", "back", "side_r"]
SAMPLES = int(argv[4]) if len(argv) > 4 else 24
TPOSE = len(argv) > 5 and argv[5] == "tpose"
bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
arm = bpy.data.objects["Armature"]; body = bpy.data.objects["Body"]
H = body.dimensions.z
garments = [o for o in bpy.data.objects if o.get("garment")]


def rot(bone, axis, deg):
    pb = arm.pose.bones["mixamorig:" + bone]
    m = pb.bone.matrix_local.to_3x3().inverted()
    q = Quaternion(m @ Vector(axis), math.radians(deg))
    pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = q @ pb.rotation_quaternion


if not TPOSE:
    for side, sg in (("Left", 1), ("Right", -1)):
        rot(side + "Arm", (0, 1, 0), 68 * sg)
        rot(side + "ForeArm", (0, 1, 0), 6 * sg)
        # elbows a little forward, as the cloak was cut round
        rot(side + "ForeArm", (1, 0, 0), float(os.environ.get("ELBOW", "25")))
        rot(side + "UpLeg", (0, 1, 0), 3.5 * sg)
        rot(side + "Leg", (0, 1, 0), -1 * sg)
    bpy.context.view_layer.update()

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"; scene.cycles.samples = SAMPLES; scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x, scene.render.resolution_y = 560, 1000
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w"); scene.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.09, 0.12, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.0


def light(name, loc, energy, color=(1, 1, 1), size=1.5):
    l = bpy.data.lights.new(name, "AREA"); l.energy = energy; l.color = color; l.size = size
    o = bpy.data.objects.new(name, l); scene.collection.objects.link(o)
    o.location = loc
    d = Vector((0, 0, H * 0.55)) - Vector(loc)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return o


cam_d = bpy.data.cameras.new("cam"); cam_d.type = "ORTHO"; cam_d.ortho_scale = H * 1.12
cam = bpy.data.objects.new("cam", cam_d); scene.collection.objects.link(cam); scene.camera = cam
rig = bpy.data.objects.new("rig", None); scene.collection.objects.link(rig)
cam.parent = rig; cam.location = (0, -6, H * 0.5); cam.rotation_euler = (math.radians(90), 0, 0)
for o in (light("key", (-2.5, -4, 3.0), 380, (1.0, 0.96, 0.9)), light("fill", (3, -3, 1.5), 170, (0.9, 0.9, 1.0)),
          light("rim", (1.5, 4, 2.5), 700, (0.85, 0.7, 1.0)), light("rim2", (-2.5, 3.5, 1.5), 400, (0.8, 0.65, 1.0))):
    o.parent = rig
VIEW_DEG = {"front": 0, "back": 180, "side_r": 90, "side_l": -90, "three_q": 35, "high": 0,
            "bust": 25, "bust_back": 155}
for i, outfit in enumerate(OUTFITS):
    want = set(outfit.split("+")) if outfit else set()
    for o in garments:
        o.hide_render = o.name not in want
    for v in VIEWS:
        rig.rotation_euler = (0, 0, math.radians(VIEW_DEG[v]))
        cam_d.ortho_scale = H * (0.5 if v.startswith("bust") else 1.12)
        if v.startswith("bust"):
            cam.location = (0, -6, H * 0.8); cam.rotation_euler = (math.radians(90), 0, 0)
        elif v == "high":
            cam.location = (0, -6, H * 0.5 + 4.2); cam.rotation_euler = (math.radians(55), 0, 0)
        else:
            cam.location = (0, -6, H * 0.5); cam.rotation_euler = (math.radians(90), 0, 0)
        scene.render.filepath = f"{PRE}_{i}_{v}.png"
        bpy.ops.render.render(write_still=True)
print("done")
