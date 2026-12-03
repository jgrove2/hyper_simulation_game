"""Shared helpers for the headless Blender preview scripts (preview_*.py).

A preview loads the in-game void_creature.glb in a relaxed stance, places a
prop on or beside it, and renders it the way the game sees it: an
orthographic camera 35 degrees down, then shrunk to 128 px with a one-pixel
dark outline (PixelModel's look). Run the previews with
`blender -b -P tools/blender/<script>.py -- <args>`; they put this folder on
sys.path so `from preview_kit import ...` works.
"""
import math
import os
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image

# Grass-ish, so the outline reads like in game.
BACKGROUND = (96, 110, 84, 255)
OUTLINE = (15, 5, 26, 255)


def load_rig(path):
    """Empties the scene, imports the rigged .glb and returns (scene, armature)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=path)
    armature = next(o for o in scene.objects if o.type == "ARMATURE")
    return scene, armature


def rot_world(armature, bone, axis, deg):
    """Turns a Mixamo bone deg degrees about a world axis through its head."""
    pb = armature.pose.bones["mixamorig:" + bone]
    head = pb.head.copy()
    pb.matrix = (
        Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, axis)
        @ Matrix.Translation(-head) @ pb.matrix
    )
    bpy.context.view_layer.update()


def relax_arms(armature, left_forearm=-20):
    """Arms down from the T-pose, forearms bent a little forward."""
    rot_world(armature, "RightArm", "Y", -72)
    rot_world(armature, "LeftArm", "Y", 72)
    rot_world(armature, "RightForeArm", "X", -35)
    rot_world(armature, "LeftForeArm", "X", left_forearm)


def append_objects(blend_path, names):
    """Appends the named objects from a .blend into the scene, in that order."""
    with bpy.data.libraries.load(blend_path) as (_, dst):
        dst.objects = list(names)
    for o in dst.objects:
        bpy.context.scene.collection.objects.link(o)
    return dst.objects


def bone_world(armature, name):
    return armature.matrix_world @ armature.pose.bones["mixamorig:" + name].matrix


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


class Studio:
    """Cycles render settings, a key and fill sun and the orthographic camera.

    Renders go to a temporary folder; only the sheets the script saves are kept.
    """

    def __init__(self, scene):
        self.scene = scene
        self.tmp = tempfile.mkdtemp(prefix="hsg_preview_")
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = 24
        scene.cycles.use_denoising = False
        scene.view_settings.view_transform = "Standard"
        scene.render.film_transparent = True
        scene.world = bpy.data.worlds.new("w")
        scene.world.use_nodes = True
        scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.4, 0.4, 0.42, 1)
        for o in [o for o in scene.objects if o.type in ("LIGHT", "CAMERA")]:
            bpy.data.objects.remove(o, do_unlink=True)
        self._light("key", (40, 0, -35), 4.0)
        self._light("fill", (60, 0, 150), 0.8)
        self.camera = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        scene.collection.objects.link(self.camera)
        scene.camera = self.camera
        self.camera.data.type = "ORTHO"

    def _light(self, name, rot, energy):
        light = bpy.data.lights.new(name, "SUN")
        light.energy = energy
        light.angle = math.radians(10)
        o = bpy.data.objects.new(name, light)
        o.rotation_euler = [math.radians(r) for r in rot]
        self.scene.collection.objects.link(o)

    def shoot(self, tag, yaw, pitch, scale, res, center):
        """Renders from yaw/pitch degrees, ortho_scale scale, res x res px; returns the image."""
        d = Vector((
            -math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)),
            -math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)),
            math.sin(math.radians(pitch)),
        ))
        cam = self.camera
        cam.location = center + d * 6
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = scale
        self.scene.render.resolution_x = self.scene.render.resolution_y = res
        path = os.path.join(self.tmp, tag + ".png")
        self.scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        return Image.open(path).convert("RGBA")


def pixelize(big, res):
    """Shrinks a render to res px, hardens its alpha and adds the dark outline."""
    a = np.array(big.resize((res, res), Image.BOX))
    m = a[..., 3] > 90
    a[..., 3] = np.where(m, 255, 0)
    ring = np.zeros_like(m)
    ring[1:] |= m[:-1]
    ring[:-1] |= m[1:]
    ring[:, 1:] |= m[:, :-1]
    ring[:, :-1] |= m[:, 1:]
    ring &= ~m
    a[ring] = OUTLINE
    return Image.fromarray(a)


def save_sheet(rows, tile, zoom, path, background=BACKGROUND):
    """Lays rows of tile x tile images on a sheet and saves it zoomed (nearest)."""
    width = max(len(row) for row in rows)
    sheet = Image.new("RGBA", (tile * width, tile * len(rows)), background)
    for r, row in enumerate(rows):
        for c, image in enumerate(row):
            sheet.alpha_composite(image, (tile * c, tile * r))
    sheet.resize((sheet.width * zoom, sheet.height * zoom), Image.NEAREST).convert("RGB").save(path)


def save_side_by_side(images, path, background=(110, 110, 112, 255)):
    """Saves same-size images next to each other (close-ups)."""
    w, h = images[0].size
    out = Image.new("RGBA", (w * len(images), h), background)
    for i, image in enumerate(images):
        out.alpha_composite(image, (w * i, 0))
    out.convert("RGB").save(path)
