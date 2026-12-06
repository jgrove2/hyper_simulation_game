"""Turns CMU mocap BVH files (the cgspeed conversion) into one .glb of clips
that Godot imports and retargets onto the humanoid profile like any other
animation pack (see assets/characters/void_creature/animations/cmu/).

    python3 tools/mocap/bvh_to_glb.py <out.glb> <name>=<file.bvh>[@<from>-<to>] ...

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
## cgspeed units to metres (their release notes: 1 unit = 1/0.45 inches).
SCALE = 0.0254 / 0.45
## Joints folded into their children.
FOLD = {"LHipJoint", "RHipJoint", "Neck1"}
## Joints dropped with everything under them.
DROP = {"LeftFingerBase", "LThumb", "RightFingerBase", "RThumb"}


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
                translation[:, "XYZ".index(channel[0])] += values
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
        if joint.name in DROP or joint.parent in dropped:
            dropped.add(j)
    local = local.copy()
    keep: list[int] = []
    parent_of = [joint.parent for joint in joints]
    for j, joint in enumerate(joints):
        if j in dropped or joint.name in FOLD:
            continue
        p = parent_of[j]
        while p >= 0 and joints[p].name in FOLD:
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
                translation = writer.accessor(local[:, 0, :3, 3] * SCALE, "VEC3")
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
        node = {"name": joint.name, "translation": (joint.offset * SCALE).tolist()}
        nodes.append(node)
        if joint.parent < 0:
            nodes[0]["children"].append(1 + j)
            rest_global.append(joint.offset * SCALE)
        else:
            nodes[1 + joint.parent].setdefault("children", []).append(1 + j)
            rest_global.append(rest_global[joint.parent] + joint.offset * SCALE)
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
    for end in ("LeftHand", "RightHand", "LeftFoot", "RightFoot"):
        p = world[:, names.index(end), :3, 3] - hips
        speed = np.linalg.norm(np.diff(p, axis=0), axis=1) / frame_time * SCALE
        smooth = np.convolve(speed, np.ones(9) / 9, mode="same")
        peaks = [
            i
            for i in range(1, len(smooth) - 1)
            if smooth[i] > 3.0 and smooth[i] == smooth[max(0, i - 30) : i + 30].max()
        ]
        line = ", ".join(f"{i * frame_time:.2f}s ({smooth[i]:.1f} m/s)" for i in peaks)
        print(f"  {end:9s} {line or '-'}")


def main(argv: list[str]) -> None:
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
