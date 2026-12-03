"""Previews of the health potion and bread: smooth close-ups, 128 px pixel views (object filling
the frame, as PixelModel draws a pickup), and in-game scale beside the void creature.

python preview_consumables.py <void_creature.glb> <consumables.blend> <out_dir>
"""
import sys, os, math
import bpy
from mathutils import Vector, Matrix
from PIL import Image
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
RIG, SRC, OUT = argv[:3]
os.makedirs(OUT, exist_ok=True)
TMP = "/tmp/cons/render"; os.makedirs(TMP, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=RIG)
arm = next(o for o in sc.objects if o.type == "ARMATURE")


def rot_world(bone, axis, deg):
    pb = arm.pose.bones["mixamorig:" + bone]
    head = pb.head.copy()
    pb.matrix = Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-head) @ pb.matrix
    bpy.context.view_layer.update()


rot_world("RightArm", "Y", -72); rot_world("LeftArm", "Y", 72)
rot_world("RightForeArm", "X", -35); rot_world("LeftForeArm", "X", -20)
body = [arm, *arm.children_recursive]

with bpy.data.libraries.load(SRC) as (src_lib, dst):
    dst.objects = ["HealthPotion", "Bread"]
potion, bread = dst.objects
for o in (potion, bread):
    sc.collection.objects.link(o)

sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = False
sc.view_settings.view_transform = "Standard"
sc.render.film_transparent = True
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.4, 0.4, 0.42, 1)


def light(name, rot, energy):
    l = bpy.data.lights.new(name, "SUN"); l.energy = energy; l.angle = math.radians(10)
    o = bpy.data.objects.new(name, l); o.rotation_euler = [math.radians(r) for r in rot]
    sc.collection.objects.link(o)


light("key", (40, 0, -35), 4.0)
light("fill", (60, 0, 150), 0.8)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
sc.camera = cam; cam.data.type = "ORTHO"


def shoot(path, yaw, pitch, scale, res, center):
    d = Vector((-math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)),
                -math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)),
                math.sin(math.radians(pitch))))
    cam.location = center + d * 6
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = scale
    sc.render.resolution_x = sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return Image.open(path).convert("RGBA")


BG = (96, 110, 84, 255)


def pixelize(big, res):
    a = np.array(big.resize((res, res), Image.BOX))
    m = a[..., 3] > 90
    a[..., 3] = np.where(m, 255, 0)
    ring = np.zeros_like(m)
    ring[1:] |= m[:-1]; ring[:-1] |= m[1:]; ring[:, 1:] |= m[:, :-1]; ring[:, :-1] |= m[:, 1:]
    ring &= ~m
    a[ring] = (15, 5, 26, 255)
    return Image.fromarray(a)


def only(*objs):
    for o in sc.objects:
        if o.type == "MESH":
            o.hide_render = o not in objs


YAWS = (0, 45, 90, 135)

# 1) smooth close-ups, two angles each
only(potion, bread)
potion.matrix_world = Matrix.Translation((-0.1, 0, 0))
bread.matrix_world = Matrix.Translation((0.1, 0, 0))
views = [shoot(os.path.join(TMP, f"close_{y}.png"), y, p, 0.42, 720, Vector((0, 0, 0.11))) for y, p in ((0, 10), (35, 30))]
close = Image.new("RGBA", (1440, 720), (110, 110, 112, 255))
for i, v in enumerate(views):
    close.alpha_composite(v, (720 * i, 0))
close.convert("RGB").save(os.path.join(OUT, "consumables_closeup.png"))

# 2) 128 px, each object filling the frame (35 deg camera like the game), four yaws
rows = []
for obj, centre in ((potion, 0.115), (bread, 0.07)):
    only(obj)
    obj.matrix_world = Matrix.Identity(4)
    rows.append([pixelize(shoot(os.path.join(TMP, f"{obj.name}_{y}.png"), y, 35, 0.34, 1024,
                                Vector((0, 0, centre))), 128) for y in YAWS])
sheet = Image.new("RGBA", (128 * len(YAWS), 256), BG)
for r, row in enumerate(rows):
    for c, im in enumerate(row):
        sheet.alpha_composite(im, (128 * c, 128 * r))
sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).convert("RGB").save(
    os.path.join(OUT, "consumables_pixel128.png"))

# 3) in-game scale (~53 px/m) beside the creature: on the ground, and at 1.5x pickup size
only(*[o for o in body if o.type == "MESH"], potion, bread)
tiles = []
for s in (1.0, 1.5):
    potion.matrix_world = Matrix.Translation((-0.35, -0.15, 0)) @ Matrix.Scale(s, 4)
    bread.matrix_world = Matrix.Translation((0.35, -0.15, 0)) @ Matrix.Scale(s, 4)
    tiles.append(pixelize(shoot(os.path.join(TMP, f"scale_{s}.png"), 20, 35, 2.4, 1024, Vector((0, 0, 0.75))), 128))
sheet = Image.new("RGBA", (256, 128), BG)
for i, t in enumerate(tiles):
    sheet.alpha_composite(t, (128 * i, 0))
sheet.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).convert("RGB").save(
    os.path.join(OUT, "consumables_ingame_scale.png"))
print("done")
