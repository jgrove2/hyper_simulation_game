"""Copies Paragon FBX from the local pack into animations/paragon/source/
(and source/raw/) with the import settings build_paragon_clips.gd needs.

    python3 tools/paragon/stage_paragon.py name=Hero/Path/Clip.FBX [...]

Then run `godot --headless --path . --import` once. The pack and the staged
copies are Epic content (Unreal EULA) and stay out of git.
"""

import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PACK = ROOT / "assets/characters/shared/zip/paragonanimationsretargetedtomanny/ParagonAnimationsRetargetedToManny"
SRC = ROOT / "assets/characters/void_creature/animations/paragon/source"

COMMON = """animation/import=true
animation/fps=30
animation/trimming=false
fbx/importer=0
fbx/naming_version=2
"""
RETARGETED = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

{common}animation/remove_immutable_tracks=true
_subresources={{
"nodes": {{
"PATH:Skeleton3D": {{
"retarget/bone_map": Resource("res://assets/characters/shared/manny_bone_map.tres"),
"retarget/remove_tracks/unmapped_bones": true,
"retarget/rest_fixer/fix_silhouette/enable": true,
"retarget/rest_fixer/fix_silhouette/filter": [],
"retarget/rest_fixer/fix_silhouette/threshold": 15.0
}}
}}
}}
"""
RAW = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

{common}animation/remove_immutable_tracks=false
_subresources={{}}
"""


def main(args: list[str]) -> None:
    (SRC / "raw").mkdir(parents=True, exist_ok=True)
    for arg in args:
        name, rel = arg.split("=", 1)
        source = PACK / rel
        if not source.exists():
            sys.exit(f"missing {source}")
        for folder, template in ((SRC, RETARGETED), (SRC / "raw", RAW)):
            target = folder / f"{name}.fbx"
            if target.exists():
                continue
            shutil.copyfile(source, target)
            (folder / f"{name}.fbx.import").write_text(template.format(common=COMMON))
        print(f"staged {name} <- {rel}")


if __name__ == "__main__":
    main(sys.argv[1:])
