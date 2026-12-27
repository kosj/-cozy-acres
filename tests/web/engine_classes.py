#!/usr/bin/env python3
"""줄인 웹 엔진(build.sh)에 없는 클래스를 게임이 쓰는지 찾는다.

    python3 tests/web/engine_classes.py [--godot godot]

에디터·Windows·공식 웹 템플릿에는 모든 모듈이 들어 있어, 뺀 모듈의 클래스를 써도 다른 검사는 다 통과하고
배포용 웹에서만 스크립트가 깨진다(FastNoiseLite 를 쓴 풀밭 때문에 농장이 열리지 않은 적이 있다).
모듈마다 어떤 클래스가 있는지는 엔진에서 뽑고(--doctool), 어떤 모듈을 켰는지는 build.sh 에서 읽는다.
"""
from __future__ import annotations

import argparse
import pathlib
import re
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
BUILD = ROOT / "tools/web_engine/build.sh"
# 빌드에 들어가는 폴더만 본다(tests, tools 는 웹에 없다)
FOLDERS = ("src", "scenes", "data", "assets")

# 모듈이 아니라 build.sh 의 disable_* 로 끄는 클래스. 고도 4.7 scene/register_scene_types.cpp 의 #ifndef 묶음에서 옮겼다.
DISABLED = {
    "disable_advanced_gui": """AcceptDialog ConfirmationDialog FileDialog PopupMenu Tree TreeItem TextEdit CodeEdit
        SyntaxHighlighter CodeHighlighter MenuBar MenuButton OptionButton SpinBox ColorPicker ColorPickerButton
        RichTextLabel RichTextEffect CharFXTransform SubViewportContainer SplitContainer HSplitContainer VSplitContainer
        GraphElement GraphNode GraphFrame GraphEdit FoldableGroup FoldableContainer VirtualJoystick""",
    "disable_physics_2d": """PhysicsServer2D CollisionObject2D PhysicsBody2D StaticBody2D AnimatableBody2D RigidBody2D
        CharacterBody2D KinematicCollision2D Area2D CollisionShape2D CollisionPolygon2D RayCast2D ShapeCast2D Joint2D
        PinJoint2D GrooveJoint2D DampedSpringJoint2D TouchScreenButton PhysicalBone2D Shape2D WorldBoundaryShape2D
        SegmentShape2D SeparationRayShape2D CircleShape2D RectangleShape2D CapsuleShape2D ConvexPolygonShape2D
        ConcavePolygonShape2D SkeletonModification2DJiggle SkeletonModification2DPhysicalBones""",
    "disable_navigation_2d": """NavigationServer2D NavigationMeshSourceGeometryData2D NavigationPolygon NavigationRegion2D
        NavigationAgent2D NavigationObstacle2D NavigationLink2D PolygonPathFinder""",
    "disable_navigation_3d": """NavigationServer3D NavigationMeshSourceGeometryData3D NavigationRegion3D NavigationAgent3D
        NavigationObstacle3D NavigationLink3D""",
    "disable_xr": """XRServer XRCamera3D XRNode3D XRController3D XRAnchor3D XROrigin3D XRBodyModifier3D XRHandModifier3D
        XRFaceModifier3D""",
}


def missing_classes(godot: str) -> dict[str, str]:
    """줄인 엔진에 없는 클래스 -> 까닭"""
    flags = dict(re.findall(r"\b(module_\w+_enabled|modules_enabled_by_default|disable_\w+)=(yes|no)\b", BUILD.read_text()))
    if flags.get("modules_enabled_by_default") != "no":
        sys.exit("build.sh 에서 modules_enabled_by_default=no 를 찾지 못함. 이 검사를 새 설정에 맞춰야 한다.")
    out: dict[str, str] = {}
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([godot, "--headless", "--doctool", tmp], cwd=tmp, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        docs = list(pathlib.Path(tmp).glob("modules/*/doc_classes/*.xml"))
        if not any(d.stem == "FastNoiseLite" for d in docs):
            sys.exit("엔진에서 모듈별 클래스 목록을 뽑지 못함")
        for d in docs:
            module = d.parent.parent.name
            if flags.get(f"module_{module}_enabled") != "yes":
                out[d.stem] = f"{module} 모듈을 뺐다"
    for flag, names in DISABLED.items():
        if flags.get(flag) == "yes":
            for n in names.split():
                out[n] = f"{flag}=yes"
    return out


def names_in(path: pathlib.Path) -> list[tuple[int, str]]:
    """파일에 나오는 (줄, 이름). 스크립트는 문자열과 주석을 빼고, 씬·리소스는 type="…" 만 본다."""
    out = []
    script = path.suffix == ".gd"
    for i, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if script:
            line = re.sub(r"\"(?:[^\"\\]|\\.)*\"|'(?:[^'\\]|\\.)*'", "", line).split("#")[0]
            out += [(i, w) for w in re.findall(r"\b[A-Z]\w+", line)]
        else:
            out += [(i, w) for w in re.findall(r'\btype="(\w+)"', line)]
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", default="godot")
    gone = missing_classes(ap.parse_args().godot)
    files = [p for f in FOLDERS for p in sorted((ROOT / f).rglob("*")) if p.suffix in (".gd", ".tscn", ".tres")]
    bad = 0
    for p in files:
        for line, name in names_in(p):
            if name in gone:
                bad += 1
                print(f"  FAIL  {p.relative_to(ROOT)}:{line} {name}: 줄인 웹 엔진에 없다({gone[name]})")
    print(f"웹 엔진 클래스 검사: 파일 {len(files)}개, 없는 클래스 {len(gone)}개와 대조, 실패 {bad}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
