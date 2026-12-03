"""Low-poly one-handed sword + scabbard for the void creatures (scripted, headless Blender).

Sword: origin at the middle of the grip, blade along +Z (glTF/Godot +Y), flat of the blade facing
+-Y (Godot +-Z), edges along +-X. Scabbard: origin at its mouth, body running down -Z.
Sheathed, the sword sits in the scabbard rotated 180 deg about Y with its origin at scabbard z=+GUARD_BOTTOM*SCALE.
All sizes below are before SCALE (0.81), which fits the 1.5 m in-game void creature.
Flat-shaded, one material per colour (PixelModel's toon shader keeps albedo; roughness < 0.4 = glossy).

blender -b -P tools/blender/build_sword.py -- <out_dir>  ->  sword.glb, sword_sheath.glb, sword.blend
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args, mat, new_obj, loft, ngon, diamond, box, blade_section, tube, torus, export  # noqa: E402

argv = script_args()
OUT = argv[0]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

GRIP_HALF = 0.09           # grip from -0.085 to +0.085
GUARD_BOTTOM = 0.09        # guard spans 0.09 .. 0.125
GUARD_TOP = 0.125
BLADE_HALF_W = 0.032       # a touch wider than real so the blade reads at ~53 px/m
BLADE_HALF_T = 0.008
TIP_Z = 0.80


STEEL = mat("steel", (0.50, 0.53, 0.58), 0.3)
IRON = mat("dark_iron", (0.13, 0.12, 0.15), 0.55)
GRIP = mat("grip_leather", (0.46, 0.14, 0.025), 0.75)      # warm orange-brown wrap
WRAP = mat("grip_wrap", (0.1, 0.04, 0.008), 0.8)
FULLER = mat("steel_fuller", (0.2, 0.21, 0.24), 0.35)
SHEATH = mat("sheath_leather", (0.055, 0.03, 0.012), 0.8)


# ---------------------------------------------------------------- sword
bm = bmesh.new()
# blade (steel 0, fuller 3): long lens with a groove down ~75% of it, tapering to a point
loft(bm, [
    (GUARD_TOP - 0.005, blade_section(BLADE_HALF_W, BLADE_HALF_T, 1.0)),
    (0.50, blade_section(BLADE_HALF_W * 0.88, BLADE_HALF_T, 1.0)),
    (TIP_Z - 0.16, blade_section(BLADE_HALF_W * 0.74, BLADE_HALF_T * 0.95, 0.0)),
    (TIP_Z - 0.06, blade_section(BLADE_HALF_W * 0.38, BLADE_HALF_T * 0.8, 0.0)),
], 0, tip=(0, 0, TIP_Z))
for f in bm.faces:
    if all(abs(v.co.x) <= BLADE_HALF_W * 0.23 for v in f.verts) and f.calc_center_median().z < 0.6 \
            and all(abs(v.co.y) < BLADE_HALF_T * 0.999 for v in f.verts if abs(v.co.x) < BLADE_HALF_W * 0.15):
        f.material_index = 3
# guard (iron 1): thin bar, quillons sweeping toward the blade, small block in the middle
gz = (GUARD_BOTTOM + GUARD_TOP) / 2
tube(bm, [(-0.105, 0, gz + 0.04), (-0.095, 0, gz + 0.012), (-0.07, 0, gz), (0.07, 0, gz),
          (0.095, 0, gz + 0.012), (0.105, 0, gz + 0.04)], 0.009, 1)
box(bm, (-0.022, -0.013, GUARD_BOTTOM - 0.004), (0.022, 0.013, GUARD_TOP + 0.006), 1)
# grip (orange leather 2) with dark wrap rings (4)
loft(bm, [
    (-GRIP_HALF, ngon(0.016, 0.014, 6)),
    (0.0, ngon(0.018, 0.016, 6)),
    (GUARD_BOTTOM - 0.004, ngon(0.016, 0.014, 6)),
], 2)
for zc in (-0.05, 0.05):
    loft(bm, [(zc - 0.007, ngon(0.0195, 0.0175, 6)), (zc + 0.007, ngon(0.0195, 0.0175, 6))], 4)
loft(bm, [(-GRIP_HALF - 0.012, ngon(0.012, 0.012, 6)), (-GRIP_HALF + 0.004, ngon(0.017, 0.015, 6))], 1)
# ring pommel (iron 1)
torus(bm, (0, 0, -GRIP_HALF - 0.04), 0.024, 0.008, 1)
bm.normal_update()
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
sword = new_obj("Sword", bm, [STEEL, IRON, GRIP, FULLER, WRAP])

# ---------------------------------------------------------------- scabbard (origin at the mouth)
SHEATH_LEN = 0.74
bm = bmesh.new()
sec = lambda hw, ht: ngon(hw, ht, 6, math.pi / 6)
# throat band (iron, 1)
loft(bm, [(-0.05, sec(0.046, 0.019)), (0.0, sec(0.048, 0.02))], 1)
# body (leather, 0)
loft(bm, [(-SHEATH_LEN + 0.08, sec(0.034, 0.016)), (-0.05, sec(0.044, 0.018))], 0)
# chape (iron, 1): metal cap closing in to a blunt point
loft(bm, [(-SHEATH_LEN + 0.08, sec(0.037, 0.018))], 1, cap_bottom=False, tip=(0, 0, -SHEATH_LEN))
bm.normal_update()
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
sheath = new_obj("SwordSheath", bm, [SHEATH, IRON])

for o in (sword, sheath):
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))


# The void creature in game is 1.5 m tall (this was laid out against a 1.85 m mock-up), so the
# whole build is scaled to keep the same proportions on the body.
SCALE = 0.81
for o in (sword, sheath):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "scaled dims:", tuple(round(v, 3) for v in o.dimensions))


export(sword, os.path.join(OUT, "sword.glb"))
export(sheath, os.path.join(OUT, "sword_sheath.glb"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "sword.blend"))
print("done")
