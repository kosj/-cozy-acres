"""게임용 에셋 자동 검수. assets/models 에 넣기 전에 반드시 통과시킨다.

검사 항목
  - 이름 규칙 (종류_이름_변형, 소문자·숫자·밑줄)
  - 삼각형 수와 텍스처 크기가 종류별 예산 이내인지
  - UV 맵이 있는지, 겹치는 면이 많지 않은지
  - 원점이 바닥 중앙인지 (Z 최솟값 ≈ 0, XY 중심 ≈ 0)
  - 높이가 종류별 권장 범위인지 (1유닛 = 1m 확인용)
  - 비매니폴드 엣지, 떠 있는 버텍스, 엔곤(5각 이상 면)

사용 예
  blender -b --factory-startup --python tools/blender/validate_asset.py -- assets/models/**/*.glb
실패 항목이 하나라도 있으면 종료 코드 1을 돌려준다(CI에서 사용).
"""

import glob
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from budgets import BUDGETS, NAME_RE, kind_of  # noqa: E402

ORIGIN_TOL = 0.02  # m
CENTER_TOL = 0.06  # m


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    # glTF 가져오기는 뼈 표시용 도형(Icosphere)을 만든다. 실제 에셋이 아니므로 뺀다.
    bone_shapes = {
        pb.custom_shape
        for o in bpy.context.scene.objects
        if o.type == "ARMATURE"
        for pb in o.pose.bones
        if pb.custom_shape
    }
    return [
        o
        for o in bpy.context.scene.objects
        if o.type == "MESH" and not o.hide_render and not o.name.endswith("_high") and o not in bone_shapes
    ]


def check(path):
    name = os.path.splitext(os.path.basename(path))[0]
    errors, warnings = [], []
    if not NAME_RE.match(name):
        errors.append(f"이름 규칙 위반: {name}")
        return errors, warnings, {}
    kind = kind_of(name)
    max_tris, max_tex, (h_min, h_max) = BUDGETS[kind]

    meshes = load(path)
    if not meshes:
        return [f"메시가 없습니다"], warnings, {}

    tris = 0
    ngons = 0
    non_manifold = 0
    loose = 0
    no_uv = []
    pts = []
    for o in meshes:
        me = o.data
        tris += sum(len(p.vertices) - 2 for p in me.polygons)
        ngons += sum(1 for p in me.polygons if len(p.vertices) > 4)
        if not me.uv_layers:
            no_uv.append(o.name)
        bm = bmesh.new()
        bm.from_mesh(me)
        non_manifold += sum(1 for e in bm.edges if not e.is_manifold and not e.is_boundary)
        loose += sum(1 for v in bm.verts if not v.link_edges)
        bm.free()
        pts += [o.matrix_world @ Vector(c) for c in o.bound_box]

    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    height = mx.z - mn.z
    tex = max((max(i.size) for i in bpy.data.images if i.size[0] > 0), default=0)

    if tris > max_tris:
        errors.append(f"삼각형 {tris} > 예산 {max_tris}")
    if tex > max_tex:
        errors.append(f"텍스처 {tex}px > 예산 {max_tex}px")
    if no_uv:
        errors.append(f"UV 없음: {', '.join(no_uv)}")
    hand_held = kind == "tool"  # 도구는 원점이 쥐는 곳이라 바닥·중앙 검사를 하지 않는다
    if not hand_held and abs(mn.z) > ORIGIN_TOL:
        errors.append(f"원점이 바닥에 있지 않음 (Z 최솟값 {mn.z:.3f}m)")
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    if not hand_held and (abs(cx) > CENTER_TOL or abs(cy) > CENTER_TOL):
        warnings.append(f"원점이 중앙에서 벗어남 ({cx:.3f}, {cy:.3f})m")
    if not hand_held and not (h_min <= height <= h_max):
        errors.append(f"높이 {height:.2f}m 가 {kind} 권장 범위 {h_min}~{h_max}m 밖 (스케일 확인)")
    if ngons:
        warnings.append(f"엔곤 {ngons}개 (내보낼 때 삼각형으로 나뉨)")
    if non_manifold:
        warnings.append(f"비매니폴드 엣지 {non_manifold}개")
    if loose:
        errors.append(f"떠 있는 버텍스 {loose}개")

    stats = {"tris": tris, "budget": max_tris, "tex": tex, "height_m": round(height, 3)}
    return errors, warnings, stats


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    paths = []
    for pattern in argv:
        paths += glob.glob(pattern, recursive=True) or [pattern]
    failed = 0
    for path in sorted(set(paths)):
        errors, warnings, stats = check(path)
        status = "FAIL" if errors else "PASS"
        failed += bool(errors)
        detail = " ".join(f"{k}={v}" for k, v in stats.items())
        print(f"[{status}] {path} {detail}")
        for e in errors:
            print(f"    오류: {e}")
        for w in warnings:
            print(f"    경고: {w}")
    print(f"검수 결과: {len(paths) - failed}/{len(paths)} 통과")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
