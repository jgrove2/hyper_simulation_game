"""Turns CMU mocap BVH files (the cgspeed conversion) into one .glb of clips
that Godot imports and retargets onto the humanoid profile like any other
animation pack (see assets/characters/void_creature/animations/cmu/).

    python3 tools/mocap/bvh_to_glb.py [--source=cmu|bandai] <out.glb> <name>=<file.bvh>[@<from>-<to>] ...

<from>-<to> cuts the clip to that span, in seconds of the source take.
Each clip is resampled to 30 fps.

The cgspeed skeleton has a few joints the humanoid profile has no bone for:
LHipJoint and RHipJoint (zero-length links between the hips and the legs), Neck1,
and the fingers. The script folds the first two into their children, so no
rotation is lost when Godot drops the tracks of unmapped bones, and it drops
the fingers. The result is one skin with a single stand-in triangle.

Run it with --report <file.bvh> to print the moments when the hands and feet
move fastest, which helps find where to cut a take.
"""

from __future__ import annotations

import json
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

FPS = 30.0


@dataclass
class Source:
    ## File units to metres.
    scale: float
    ## Joints folded into their children.
    fold: set[str]
    ## Joints dropped with everything under them.
    drop: set[str]
    ## Hands then feet, for --report.
    ends: tuple[str, str, str, str]
    ## None: the file's rest pose is already a T-pose. Otherwise joint ->
    ## [child its bone points at, that bone's T-pose direction, and for joints
    ## with several children a second child and the direction from the first
    ## to it]. Joints left out (forearms, shins, hands, the head) keep their
    ## parent's axes, so the twist between them comes through untouched. The
    ## rest is rebuilt as that T-pose (see to_tpose).
    tpose: dict | None = None


UP, DOWN, LEFT, RIGHT, FORWARD = (0, 1, 0), (0, -1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1)
SOURCES = {
    # cgspeed's CMU conversion: 1 unit = 1/0.45 inches; the rest is a T-pose.
    "cmu": Source(
        scale=0.0254 / 0.45,
        fold={"LHipJoint", "RHipJoint", "Neck1"},
        drop={"LeftFingerBase", "LThumb", "RightFingerBase", "RThumb"},
        ends=("LeftHand", "RightHand", "LeftFoot", "RightFoot"),
    ),
    # Bandai Namco Research Motiondataset: centimetres, and a rest pose whose
    # bones lie along their own X axes (the T-pose is only in the motion).
    "bandai": Source(
        scale=0.01,
        fold={"joint_Root"},
        drop=set(),
        ends=("Hand_L", "Hand_R", "Foot_L", "Foot_R"),
        tpose={
            "Hips": ["Spine", UP, "UpperLeg_R", "UpperLeg_L", LEFT],
            "Spine": ["Chest", UP],
            "Chest": ["Neck", UP, "Shoulder_R", "Shoulder_L", LEFT],
            "Neck": ["Head", UP],
            "Shoulder_L": ["UpperArm_L", LEFT],
            "UpperArm_L": ["LowerArm_L", LEFT],
            "Shoulder_R": ["UpperArm_R", RIGHT],
            "UpperArm_R": ["LowerArm_R", RIGHT],
            "UpperLeg_L": ["LowerLeg_L", DOWN],
            "Foot_L": ["Toes_L", FORWARD],
            "UpperLeg_R": ["LowerLeg_R", DOWN],
            "Foot_R": ["Toes_R", FORWARD],
        },
    ),
}
SOURCE = SOURCES["cmu"]


@dataclass
class Joint:
    name: str
    parent: int
    offset: np.ndarray
    channels: list[str] = field(default_factory=list)
    first_channel: int = 0


def parse(path: Path) -> tuple[list[Joint], np.ndarray, float]:
    tokens = path.read_text().split()
    joints: list[Joint] = []
    stack: list[int] = []
    i = 0
    channel_count = 0
    end_site = False
    while tokens[i] != "MOTION":
        token = tokens[i]
        if token in ("ROOT", "JOINT"):
            joints.append(Joint(tokens[i + 1], stack[-1] if stack else -1, np.zeros(3)))
            i += 2
        elif token == "End":
            end_site = True
            i += 2
        elif token == "{":
            stack.append(-2 if end_site else len(joints) - 1)
            i += 1
        elif token == "}":
            stack.pop()
            end_site = False
            i += 1
        elif token == "OFFSET":
            if not end_site:
                joints[-1].offset = np.array([float(t) for t in tokens[i + 1 : i + 4]])
            i += 4
        elif token == "CHANNELS":
            count = int(tokens[i + 1])
            joints[-1].channels = tokens[i + 2 : i + 2 + count]
            joints[-1].first_channel = channel_count
            channel_count += count
            i += 2 + count
        else:
            i += 1
    frames = int(tokens[i + 2])
    frame_time = float(tokens[i + 5])
    data = np.array([float(t) for t in tokens[i + 6 :]]).reshape(frames, channel_count)
    return joints, data, frame_time


def axis_matrix(axis: str, degrees: np.ndarray) -> np.ndarray:
    r = np.radians(degrees)
    c, s = np.cos(r), np.sin(r)
    m = np.zeros((len(r), 3, 3))
    if axis == "X":
        m[:, 0, 0] = 1
        m[:, 1, 1], m[:, 1, 2], m[:, 2, 1], m[:, 2, 2] = c, -s, s, c
    elif axis == "Y":
        m[:, 1, 1] = 1
        m[:, 0, 0], m[:, 0, 2], m[:, 2, 0], m[:, 2, 2] = c, s, -s, c
    else:
        m[:, 2, 2] = 1
        m[:, 0, 0], m[:, 0, 1], m[:, 1, 0], m[:, 1, 1] = c, -s, s, c
    return m


def local_transforms(joints: list[Joint], data: np.ndarray) -> np.ndarray:
    """Per frame, per joint: the 4x4 transform relative to the parent."""
    frames = len(data)
    out = np.tile(np.eye(4), (frames, len(joints), 1, 1))
    for j, joint in enumerate(joints):
        rotation = np.tile(np.eye(3), (frames, 1, 1))
        translation = np.tile(joint.offset, (frames, 1))
        for k, channel in enumerate(joint.channels):
            values = data[:, joint.first_channel + k]
            if channel.endswith("rotation"):
                rotation = rotation @ axis_matrix(channel[0], values)
            else:
                # Position channels hold the whole local offset (Bandai
                # writes them on every joint; CMU's root offset is zero).
                translation[:, "XYZ".index(channel[0])] = values
        out[:, j, :3, :3] = rotation
        out[:, j, :3, 3] = translation
    return out


def globals_of(joints: list[Joint], local: np.ndarray) -> np.ndarray:
    out = np.empty_like(local)
    for j, joint in enumerate(joints):
        out[:, j] = local[:, j] if joint.parent < 0 else out[:, joint.parent] @ local[:, j]
    return out


def simplify(joints: list[Joint], local: np.ndarray) -> tuple[list[Joint], np.ndarray]:
    """Folds FOLD joints into their children and removes DROP subtrees."""
    dropped: set[int] = set()
    for j, joint in enumerate(joints):
        if joint.name in SOURCE.drop or joint.parent in dropped:
            dropped.add(j)
    local = local.copy()
    keep: list[int] = []
    parent_of = [joint.parent for joint in joints]
    for j, joint in enumerate(joints):
        if j in dropped or joint.name in SOURCE.fold:
            continue
        p = parent_of[j]
        while p >= 0 and joints[p].name in SOURCE.fold:
            local[:, j] = local[:, p] @ local[:, j]
            p = parent_of[p]
        parent_of[j] = p
        keep.append(j)
    index = {old: new for new, old in enumerate(keep)}
    out: list[Joint] = []
    for old in keep:
        joint = joints[old]
        p = parent_of[old]
        out.append(Joint(joint.name, index[p] if p >= 0 else -1, joint.offset))
    return out, local[:, keep]


def _frame(primary: np.ndarray, secondary: np.ndarray) -> np.ndarray:
    """A rotation matrix whose Y axis is [param primary] and whose X axis is
    as close to [param secondary] as can be."""
    y = primary / np.linalg.norm(primary)
    z = np.cross(secondary, y)
    z /= np.linalg.norm(z)
    return np.column_stack([np.cross(y, z), y, z])


def _swing(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """The smallest rotation that turns direction [param a] onto [param b]."""
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    if c < -0.9999:
        axis = np.cross(a, [1, 0, 0] if abs(a[0]) < 0.9 else [0, 1, 0])
        axis /= np.linalg.norm(axis)
        return 2 * np.outer(axis, axis) - np.eye(3)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def to_tpose(joints: list[Joint], local: np.ndarray, frame: int = 0) -> tuple[list[Joint], np.ndarray]:
    """Rebuilds the rest as a T-pose facing +Z, every rest rotation zero, the
    way Godot's retargeter expects to find it. Each bone gets a fixed turn A
    that takes its T-pose direction to where it points on [param frame] (the
    smallest such turn, or for a bone with several children the one that also
    lines up the second child; bones without an entry share their parent's). The new global rotation is then
    old(t) * old(frame)^-1 * A, which puts every joint exactly where it was."""
    tpose = SOURCE.tpose
    assert tpose is not None
    world = globals_of(joints, local)
    names = [j.name for j in joints]
    at = world[frame, :, :3, 3]
    turn = [np.eye(3)] * len(joints)
    for j, joint in enumerate(joints):
        spec = tpose.get(joint.name)
        if spec is None:
            # Same old-to-new axes as the parent: A = old_j(frame) * old_p(frame)^-1 * A_p.
            p = joint.parent
            turn[j] = world[frame, j, :3, :3] @ world[frame, p, :3, :3].T @ turn[p] if p >= 0 else np.eye(3)
            continue
        actual = at[names.index(spec[0])] - at[j]
        if len(spec) == 5:
            side = at[names.index(spec[3])] - at[names.index(spec[2])]
            turn[j] = _frame(actual, side) @ _frame(np.array(spec[1], float), np.array(spec[4], float)).T
        else:
            turn[j] = _swing(np.array(spec[1], float), actual)
    rotation = np.einsum("tjab,jcb,jcd->tjad", world[:, :, :3, :3], world[frame, :, :3, :3], np.array(turn))
    out_joints = []
    new_local = np.tile(np.eye(4), (len(local), len(joints), 1, 1))
    for j, joint in enumerate(joints):
        if joint.parent < 0:
            offset = np.zeros(3)
            new_local[:, j, :3, :3] = rotation[:, j]
            new_local[:, j, :3, 3] = world[:, j, :3, 3]
        else:
            p = joint.parent
            offset = turn[p].T @ (at[j] - at[p])
            new_local[:, j, :3, :3] = np.transpose(rotation[:, p], (0, 2, 1)) @ rotation[:, j]
            new_local[:, j, :3, 3] = offset
        out_joints.append(Joint(joint.name, joint.parent, offset))
    return out_joints, new_local


def resample(local: np.ndarray, frame_time: float, start: float, end: float) -> np.ndarray:
    first = int(round(start / frame_time))
    last = min(int(round(end / frame_time)), len(local) - 1)
    step = (1.0 / FPS) / frame_time
    picks = np.round(np.arange(first, last + 1e-6, step)).astype(int)
    return local[np.clip(picks, 0, len(local) - 1)]


def quaternions(m: np.ndarray) -> np.ndarray:
    """3x3 rotation matrices -> glTF quaternions (x, y, z, w), sign-continuous."""
    q = np.empty((len(m), 4))
    for i, r in enumerate(m):
        t = np.trace(r)
        if t > 0:
            s = np.sqrt(t + 1.0) * 2
            q[i] = [(r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s, 0.25 * s]
        elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
            s = np.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2
            q[i] = [0.25 * s, (r[0, 1] + r[1, 0]) / s, (r[0, 2] + r[2, 0]) / s, (r[2, 1] - r[1, 2]) / s]
        elif r[1, 1] > r[2, 2]:
            s = np.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2
            q[i] = [(r[0, 1] + r[1, 0]) / s, 0.25 * s, (r[1, 2] + r[2, 1]) / s, (r[0, 2] - r[2, 0]) / s]
        else:
            s = np.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2
            q[i] = [(r[0, 2] + r[2, 0]) / s, (r[1, 2] + r[2, 1]) / s, 0.25 * s, (r[1, 0] - r[0, 1]) / s]
        if i > 0 and np.dot(q[i], q[i - 1]) < 0:
            q[i] = -q[i]
    return q / np.linalg.norm(q, axis=1, keepdims=True)


class Writer:
    def __init__(self) -> None:
        self.binary = bytearray()
        self.gltf: dict = {
            "asset": {"version": "2.0", "generator": "bvh_to_glb.py"},
            "buffers": [],
            "bufferViews": [],
            "accessors": [],
        }

    def accessor(self, values: np.ndarray, kind: str, component: int = 5126, **extra) -> int:
        fmt = {5126: "<f", 5123: "<H"}[component]
        while len(self.binary) % 4:
            self.binary.append(0)
        offset = len(self.binary)
        flat = values.reshape(-1)
        self.binary += b"".join(struct.pack(fmt, float(v) if component == 5126 else int(v)) for v in flat)
        self.gltf["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(self.binary) - offset})
        entry = {
            "bufferView": len(self.gltf["bufferViews"]) - 1,
            "componentType": component,
            "count": len(values),
            "type": kind,
        }
        entry.update(extra)
        self.gltf["accessors"].append(entry)
        return len(self.gltf["accessors"]) - 1

    def save(self, path: Path) -> None:
        while len(self.binary) % 4:
            self.binary.append(0)
        self.gltf["buffers"] = [{"byteLength": len(self.binary)}]
        text = json.dumps(self.gltf, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + 8 + len(self.binary))
        out += struct.pack("<II", len(text), 0x4E4F534A) + text
        out += struct.pack("<II", len(self.binary), 0x004E4942) + bytes(self.binary)
        path.write_bytes(out)


def build(out_path: Path, clips: list[tuple[str, Path, float | None, float | None]]) -> None:
    writer = Writer()
    skeleton: list[Joint] | None = None
    animations = []
    for name, path, start, end in clips:
        joints, data, frame_time = parse(path)
        local = local_transforms(joints, data)
        joints, local = simplify(joints, local)
        if SOURCE.tpose is not None:
            joints, local = to_tpose(joints, local)
        if skeleton is None:
            skeleton = joints
        elif [j.name for j in joints] != [j.name for j in skeleton]:
            raise SystemExit(f"{path}: a different skeleton from the first file")
        span_end = end if end is not None else (len(local) - 1) * frame_time
        local = resample(local, frame_time, start or 0.0, span_end)
        times = np.arange(len(local)) / FPS
        time_accessor = writer.accessor(times, "SCALAR", min=[0.0], max=[float(times[-1])])
        channels, samplers = [], []
        for j in range(len(joints)):
            node = 1 + j
            rotation = writer.accessor(quaternions(local[:, j, :3, :3]), "VEC4")
            samplers.append({"input": time_accessor, "output": rotation, "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "rotation"}})
            if j == 0:
                translation = writer.accessor(local[:, 0, :3, 3] * SOURCE.scale, "VEC3")
                samplers.append({"input": time_accessor, "output": translation, "interpolation": "LINEAR"})
                channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "translation"}})
        animations.append({"name": name, "channels": channels, "samplers": samplers})
        print(f"{name}: {path.name} {times[-1]:.2f} s, {len(local)} frames")
    assert skeleton is not None

    # Node 0 is the Armature; joints follow in file order, children after
    # parents. The rest pose is the BVH's own (every rotation zero).
    nodes = [{"name": "Armature", "children": []}]
    rest_global = []
    for j, joint in enumerate(skeleton):
        node = {"name": joint.name, "translation": (joint.offset * SOURCE.scale).tolist()}
        nodes.append(node)
        if joint.parent < 0:
            nodes[0]["children"].append(1 + j)
            rest_global.append(joint.offset * SOURCE.scale)
        else:
            nodes[1 + joint.parent].setdefault("children", []).append(1 + j)
            rest_global.append(rest_global[joint.parent] + joint.offset * SOURCE.scale)
    inverse_bind = np.tile(np.eye(4), (len(skeleton), 1, 1))
    for j, position in enumerate(rest_global):
        inverse_bind[j, :3, 3] = -position
    # glTF matrices are column-major.
    inverse_bind_accessor = writer.accessor(np.transpose(inverse_bind, (0, 2, 1)), "MAT4")

    # A stand-in triangle at the hips so the importer makes a Skeleton3D.
    hips = rest_global[0]
    triangle = np.array([hips, hips + [0.05, 0, 0], hips + [0, 0.05, 0]], dtype=float)
    position = writer.accessor(triangle, "VEC3", min=triangle.min(0).tolist(), max=triangle.max(0).tolist())
    joints_attr = writer.accessor(np.zeros((3, 4)), "VEC4", component=5123)
    weights = writer.accessor(np.tile([1.0, 0, 0, 0], (3, 1)), "VEC4")
    nodes.append({"name": "Stand-in", "mesh": 0, "skin": 0})
    nodes[0]["children"].append(len(nodes) - 1)

    writer.gltf.update(
        {
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": nodes,
            "meshes": [{"primitives": [{"attributes": {"POSITION": position, "JOINTS_0": joints_attr, "WEIGHTS_0": weights}}]}],
            "skins": [{"joints": list(range(1, 1 + len(skeleton))), "inverseBindMatrices": inverse_bind_accessor, "skeleton": 1}],
            "animations": animations,
        }
    )
    writer.save(out_path)
    print(f"wrote {out_path} ({len(writer.binary) // 1024} KiB of data)")


def report(path: Path) -> None:
    joints, data, frame_time = parse(path)
    world = globals_of(joints, local_transforms(joints, data))
    names = [j.name for j in joints]
    hips = world[:, names.index("Hips"), :3, 3]
    print(f"{path.name}: {len(data) * frame_time:.1f} s")
    for end in SOURCE.ends:
        p = world[:, names.index(end), :3, 3] - hips
        speed = np.linalg.norm(np.diff(p, axis=0), axis=1) / frame_time * SOURCE.scale
        smooth = np.convolve(speed, np.ones(9) / 9, mode="same")
        peaks = [
            i
            for i in range(1, len(smooth) - 1)
            if smooth[i] > 2.0 and smooth[i] == smooth[max(0, i - 30) : i + 30].max()
        ]
        line = ", ".join(f"{i * frame_time:.2f}s ({smooth[i]:.1f} m/s)" for i in peaks)
        print(f"  {end:9s} {line or '-'}")


def main(argv: list[str]) -> None:
    global SOURCE
    if argv and argv[0].startswith("--source="):
        SOURCE = SOURCES[argv.pop(0).split("=", 1)[1]]
    if len(argv) == 2 and argv[0] == "--report":
        report(Path(argv[1]))
        return
    if len(argv) < 2:
        raise SystemExit(__doc__)
    clips = []
    for spec in argv[1:]:
        name, rest = spec.split("=", 1)
        start = end = None
        if "@" in rest:
            rest, span = rest.split("@", 1)
            start, end = (float(v) for v in span.split("-"))
        clips.append((name, Path(rest), start, end))
    build(Path(argv[0]), clips)


if __name__ == "__main__":
    main(sys.argv[1:])
