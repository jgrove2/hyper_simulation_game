"""Pixel previews of the sword on the void creature: sheathed on the left hip and drawn in the right hand.

python preview_sword.py <rigged.blend> <idle.fbx> <sword.blend> <out_dir>
"""
import sys, os, math
import bpy
from mathutils import Vector, Matrix, Euler
from PIL import Image
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
RIG, IDLE, SWORD, OUT = argv[:4]   # SWORD = dagger_shield.blend here
os.makedirs(OUT, exist_ok=True)
TMP = "/tmp/sw/render"; os.makedirs(TMP, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=RIG)      # the in-game void_creature.glb
arm = next(o for o in sc.objects if o.type == "ARMATURE")

# relaxed stance: arms down from the T-pose, forearms bent a little forward
def rot_world(bone, axis, deg):
    pb = arm.pose.bones["mixamorig:" + bone]
    head = pb.head.copy()
    pb.matrix = Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-head) @ pb.matrix
    bpy.context.view_layer.update()


rot_world("RightArm", "Y", -72); rot_world("LeftArm", "Y", 72)
rot_world("RightForeArm", "X", -35); rot_world("LeftForeArm", "X", -70)
with bpy.data.libraries.load(SWORD) as (src_lib, dst):
    dst.objects = ["Dagger", "DaggerSheath", "Shield"]
sword, sheath, shield = dst.objects
for o in (sword, sheath, shield):
    sc.collection.objects.link(o)
GUARD_BOTTOM = 0.055 * 0.81


def bone_world(name):
    return arm.matrix_world @ arm.pose.bones["mixamorig:" + name].matrix


def place(obj, world):
    obj.parent = None
    obj.matrix_world = world


def frame(origin, z_dir, x_hint):
    """World matrix with origin, local +Z along z_dir, local X as close to x_hint as possible."""
    z = Vector(z_dir).normalized()
    y = z.cross(Vector(x_hint)).normalized()
    x = y.cross(z)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = origin
    return m


def sheathed():
    # Dagger: right hip, hilt up and a little forward, blade down. Shield: slung on the back.
    hips = arm.matrix_world @ arm.pose.bones["mixamorig:Hips"].head
    place(sheath, frame(hips + Vector((-0.15, -0.02, 0.0)), (0.1, -0.35, 0.93), (0, 0, 1)))
    place(sword, sheath.matrix_world @ Matrix.Translation((0, 0, GUARD_BOTTOM)) @ Matrix.Rotation(math.pi, 4, "Y"))
    chest = arm.matrix_world @ arm.pose.bones["mixamorig:Spine2"].head
    # face pointing back (+Y in Blender), handle vertical, a little tilted
    m = frame(chest + Vector((0.0, 0.17, -0.12)), (0.15, 0.0, 1.0), (1, 0, 0))
    place(shield, m @ Matrix.Rotation(math.pi, 4, "Z"))


def drawn():
    pb = arm.pose.bones["mixamorig:RightHand"]
    grip = (arm.matrix_world @ pb.matrix) @ Vector((0, 0.05, -0.008))
    place(sword, frame(grip, (-0.15, -1.0, 0.35), (1, 0, 0)))
    lh = arm.pose.bones["mixamorig:LeftHand"]
    lgrip = (arm.matrix_world @ lh.matrix) @ Vector((0, 0.05, 0.0))
    # shield held in front of the left side, face forward (-Y), handle vertical
    place(shield, frame(lgrip, (0.0, -0.25, 1.0), (1, 0, 0)))


sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = False
sc.view_settings.view_transform = "Standard"
sc.render.film_transparent = True
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.4, 0.4, 0.42, 1)
for o in [o for o in sc.objects if o.type in ("LIGHT", "CAMERA")]:
    bpy.data.objects.remove(o, do_unlink=True)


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


BG = (96, 110, 84, 255)   # grass-ish so the outline reads like in game


def pixel(tag, yaw, res=128, ss=8):
    big = shoot(os.path.join(TMP, f"{tag}_{yaw}.png"), yaw, 35, 2.4, res * ss, Vector((0, 0, 0.75)))
    small = big.resize((res, res), Image.BOX)
    a = np.array(small)
    m = a[..., 3] > 90
    a[..., 3] = np.where(m, 255, 0)
    ring = np.zeros_like(m)
    ring[1:] |= m[:-1]; ring[:-1] |= m[1:]; ring[:, 1:] |= m[:, :-1]; ring[:, :-1] |= m[:, 1:]
    ring &= ~m
    a[ring] = (15, 5, 26, 255)
    return Image.fromarray(a)


YAWS = (0, 45, 90, 135, 180, 270)
rows = []
for state, fn in (("sheathed", sheathed), ("drawn", drawn)):
    fn()
    rows.append([pixel(state, y) for y in YAWS])
sheet = Image.new("RGBA", (128 * len(YAWS), 128 * len(rows)), BG)
for r, row in enumerate(rows):
    for c, im in enumerate(row):
        sheet.alpha_composite(im, (128 * c, 128 * r))
sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).convert("RGB").save(os.path.join(OUT, "dagger_shield_on_body_128px.png"))

# close-up
for o in (arm, *arm.children):
    o.hide_render = True
sword.matrix_world = Matrix.Translation((-0.2, 0, 0.05))
sheath.matrix_world = Matrix.Translation((-0.08, 0, 0.32))
shield.matrix_world = Matrix.Translation((0.28, 0.1, 0.22))
views = [shoot(os.path.join(TMP, f"close_{y}.png"), y, p, 0.9, 720, Vector((0.05, 0, 0.2))) for y, p in ((0, 5), (155, 15))]
close = Image.new("RGBA", (1440, 720), (110, 110, 112, 255))
for i, v in enumerate(views):
    close.alpha_composite(v, (720 * i, 0))
close.convert("RGB").save(os.path.join(OUT, "dagger_shield_closeup.png"))
print("done")
