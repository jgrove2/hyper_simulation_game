"""Build the void creature's body shapes ("hair" and "beards").

Voids have no hair: they shape their own body into what they feel their hair
or beard should be. Each shape is a chunky, low-poly blob in the void skin
material that sits on (and partly inside) the head, so it reads as the head
itself grown into a crest or a beard. Godot recolours it with the skin.

blender -b -P tools/blender/build_void_body_shapes.py -- <void_creature.glb> <out_dir> [preview.png]
(or python with `pip install bpy==4.2.0`)

Writes <out_dir>/<name>.glb per shape, in the void model's own space (rest
pose, metres, feet at the origin), so Godot can hang it on the Head bone
with the bone's rest transform. Optional preview: every shape on the head,
front and three-quarter views, rendered flat at about game size.

Head of the 1.5 m void (Blender axes, front = -Y): centre (0, 0, 1.405),
half extents x 0.062, y 0.078, z 0.095; eyes at z 1.40, y -0.067; chin at
z 1.30. At 128 px the head is about 7 pixels wide, so shapes are bold:
anything thinner than ~3 cm disappears. Parts may sink into the head: the
seam is hidden (same material, outline only on the silhouette).

Add a shape: write a function that returns a list of parts and add it to
SHAPES. A part is ("ball", centre, radii) or ("cone", base, tip, radius).
"""
import bpy, bmesh, sys, os, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args  # noqa: E402

argv = script_args()
SRC, OUT = argv[0], argv[1]
PREVIEW = argv[2] if len(argv) > 2 else None
os.makedirs(OUT, exist_ok=True)

HEAD_C = Vector((0.0, 0.0, 1.405))
HEAD_R = Vector((0.062, 0.078, 0.095))
VOXEL = 0.007          # remesh size: smooth gel blob, like the body
TARGET_TRIS = 260      # low poly after decimation


def on_head(theta_deg, phi_deg, out=0.0):
    """Point on the head ellipsoid. theta: 0 = top, 90 = level with the
    centre; phi: 0 = front (-Y), 90 = the void's left (+X), 180 = back."""
    t, p = math.radians(theta_deg), math.radians(phi_deg)
    n = Vector((math.sin(t) * math.sin(p), -math.sin(t) * math.cos(p), math.cos(t)))
    pt = Vector((n.x * HEAD_R.x, n.y * HEAD_R.y, n.z * HEAD_R.z)) + HEAD_C
    return pt + n.normalized() * out


def arc(theta0, theta1, phi, count, out, r0, r1, rx_scale=1.0):
    """Balls along the head from theta0 to theta1 at longitude phi."""
    parts = []
    for i in range(count):
        f = i / max(count - 1, 1)
        r = r0 + (r1 - r0) * f
        c = on_head(theta0 + (theta1 - theta0) * f, phi, out)
        parts.append(("ball", c, (r * rx_scale, r, r)))
    return parts


# --- Top of the head -----------------------------------------------------

def crest():
    """Mohawk ridge from the forehead over the crown to the nape."""
    return arc(45, -135, 0, 12, 0.03, 0.026, 0.022, rx_scale=0.55) \
        + arc(50, -150, 0, 8, 0.005, 0.03, 0.026, rx_scale=0.7)


def swept_back():
    """Slab that starts at the brow and sweeps back past the skull."""
    parts = []
    for i in range(7):
        f = i / 6
        c = on_head(40 - 175 * f, 0, 0.012 + 0.03 * f)
        parts.append(("ball", c, (0.055 - 0.01 * f, 0.035, 0.026 - 0.006 * f)))
    parts.append(("cone", on_head(-130, 0, 0.03), on_head(-150, 0, 0.11), 0.03))
    return parts


def topknot():
    """A knot on the crown with a short stalk."""
    return [("ball", on_head(-20, 0, 0.0), (0.045, 0.05, 0.03)),
            ("ball", on_head(-25, 0, 0.035), (0.022, 0.022, 0.03)),
            ("ball", on_head(-25, 0, 0.065), (0.038, 0.038, 0.034))]


def twin_knots():
    """Two knots on the upper sides of the head."""
    parts = []
    for phi in (90, -90):
        parts.append(("ball", on_head(32, phi, 0.0), (0.03, 0.04, 0.035)))
        parts.append(("ball", on_head(28, phi, 0.035), (0.034, 0.034, 0.034)))
    return parts


def spiked_crown():
    """Five blunt spikes fanning out from the top of the head."""
    parts = [("ball", on_head(0, 0, -0.01), (0.06, 0.07, 0.035))]
    for theta, phi in ((-15, 0), (40, 70), (40, -70), (45, 160), (45, -160)):
        base = on_head(theta, phi, -0.005)
        tip = on_head(theta * 1.15, phi, 0.07)
        parts.append(("cone", base, tip, 0.026))
    return parts


def side_swept():
    """A thick slab combed over to one side, overhanging the left ear."""
    parts = []
    for i in range(6):
        f = i / 5
        c = on_head(-25 + 100 * f, 90, 0.015 + 0.012 * f)
        parts.append(("ball", c, (0.03, 0.075 - 0.015 * f, 0.03)))
    parts.append(("ball", on_head(35, 30, 0.012), (0.045, 0.03, 0.025)))
    parts.append(("ball", on_head(15, 50, 0.018), (0.045, 0.04, 0.028)))
    return parts


# --- Face -------------------------------------------------------------------

def full_beard():
    """A heavy block from cheek to cheek that juts forward and hangs well
    below the chin, wider than the neck, so it breaks the silhouette."""
    parts = []
    for phi in (-95, -60, -30, 0, 30, 60, 95):
        c = on_head(140, phi, 0.012)
        parts.append(("ball", c, (0.032, 0.032, 0.04)))
    parts.append(("ball", HEAD_C + Vector((0.0, -0.075, -0.12)), (0.07, 0.045, 0.05)))
    parts.append(("ball", HEAD_C + Vector((0.0, -0.09, -0.17)), (0.055, 0.04, 0.045)))
    parts.append(("cone", HEAD_C + Vector((0.0, -0.09, -0.18)), HEAD_C + Vector((0.0, -0.11, -0.245)), 0.04))
    return parts


def chin_spike():
    """A goatee: one long spike jutting down and forward from the chin."""
    base = HEAD_C + Vector((0.0, -0.055, -0.09))
    tip = HEAD_C + Vector((0.0, -0.15, -0.21))
    return [("ball", base, (0.035, 0.035, 0.03)), ("cone", base, tip, 0.034)]


def mutton_chops():
    """Thick ridges down both cheeks that flare out past the jaw."""
    parts = []
    for phi in (95, -95):
        parts += arc(100, 150, phi, 4, 0.012, 0.026, 0.036)
        side = 1 if phi > 0 else -1
        parts.append(("ball", HEAD_C + Vector((side * 0.07, -0.03, -0.085)), (0.03, 0.035, 0.035)))
    return parts


def brow_ridge():
    """A heavy ridge over the eyes that juts forward and out past the
    temples like small horns (kept above the eyes so they still show)."""
    parts = []
    for x in (-0.05, -0.025, 0.0, 0.025, 0.05):
        c = Vector((x, -0.072 + abs(x) * 0.3, 1.438))
        parts.append(("ball", c, (0.022, 0.02, 0.016)))
    for side in (1, -1):
        base = Vector((side * 0.055, -0.05, 1.44))
        tip = Vector((side * 0.11, -0.04, 1.47))
        parts.append(("cone", base, tip, 0.02))
    return parts


SHAPES = {
    "crest": crest, "swept_back": swept_back, "topknot": topknot,
    "twin_knots": twin_knots, "spiked_crown": spiked_crown, "side_swept": side_swept,
    "full_beard": full_beard, "chin_spike": chin_spike, "mutton_chops": mutton_chops,
    "brow_ridge": brow_ridge,
}


# --- Build ----------------------------------------------------------------

def add_part(bm, part):
    if part[0] == "ball":
        _, c, r = part
        geom = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
        for v in geom["verts"]:
            v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + c
    else:
        _, base, tip, radius = part
        geom = bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=radius,
                                     radius2=radius * 0.15, depth=1.0)
        axis = tip - base
        rot = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix()
        for v in geom["verts"]:
            local = Vector((v.co.x, v.co.y, (v.co.z + 0.5) * axis.length))
            v.co = rot @ local + base


def skin_material():
    mat = bpy.data.materials.get("void_skin")
    if mat is None:
        mat = bpy.data.materials.new("void_skin")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.0356, 0.0030, 0.1022, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.35
    mat.diffuse_color = (0.75, 0.55, 1.0, 1.0)  # preview only (workbench)
    return mat


def build(name, parts, mat):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    for p in parts:
        add_part(bm, p)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    remesh = obj.modifiers.new("remesh", "REMESH")
    remesh.mode, remesh.voxel_size = "VOXEL", VOXEL
    bpy.ops.object.modifier_apply(modifier="remesh")
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    dec = obj.modifiers.new("decimate", "DECIMATE")
    dec.ratio = min(1.0, TARGET_TRIS / max(tris, 1))
    bpy.ops.object.modifier_apply(modifier="decimate")
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(mat)
    obj.select_set(False)
    return obj


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False)
    obj.select_set(False)


bpy.ops.wm.read_factory_settings(use_empty=True)
mat = skin_material()
built = {}
for name, fn in SHAPES.items():
    obj = build(name, fn(), mat)
    export(obj, os.path.join(OUT, name + ".glb"))
    built[name] = obj
    print(f"{name}: {len(obj.data.polygons)} faces")

if PREVIEW:
    # One head per shape in a row (front view, then a three-quarter view
    # from the game's high camera), flat colours, about 4x game size.
    bpy.ops.import_scene.gltf(filepath=SRC)
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Body"))
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o not in built.values() and o != body:
            bpy.data.objects.remove(o)
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.hide_render = True
    spacing = 0.3
    names = list(built)
    heads = []
    for i, name in enumerate(names):
        offset = Vector(((i - (len(names) - 1) / 2) * spacing, 0, 0))
        b = body.copy(); b.data = body.data; b.parent = None
        b.matrix_world = body.matrix_world.copy(); b.location += offset
        bpy.context.scene.collection.objects.link(b)
        s = built[name]; s.location += offset
        heads.append(b)
    bpy.data.objects.remove(body)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = False
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("w")
    scene.display.shading.background_type = "VIEWPORT"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 380
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"; cam.data.ortho_scale = spacing * len(names) + 0.05
    scene.collection.objects.link(cam); scene.camera = cam
    base = os.path.splitext(PREVIEW)[0]
    for label, pitch, yaw in (("front", 90, 0), ("game", 55, 30)):
        p, y = math.radians(pitch), math.radians(yaw)
        cam.rotation_euler = (p, 0, y)
        direction = Vector((0, 0, -1)); direction.rotate(cam.rotation_euler)
        cam.location = Vector((0, 0, 1.4)) - direction * 3
        scene.render.filepath = f"{base}_{label}.png"
        bpy.ops.render.render(write_still=True)
