"""VARCO 하이폴리 → 게임용 로우폴리 자동 변환 (B·C등급 기본 공정, A등급의 출발점).

하는 일
  1. VARCO glb(하이폴리 원본)를 불러와 크기와 원점을 맞춘다 (1유닛 = 1m, 원점 = 바닥 중앙).
  2. 로우폴리를 만든다: --low 로 VARCO 리메시 결과를 주면 그것을 쓰고, 없으면 데시메이트한다.
  3. 정리: 중복 버텍스 병합, 떠 있는 조각 제거, 노멀 재계산, 각도 기준 스무딩.
  4. 새 UV를 펴고 하이폴리에서 로우폴리로 색(albedo)과 노멀을 베이크한다.
  5. 게임용 glb와 수작업 폴리싱용 .blend, 미리보기 PNG, 리포트 JSON을 쓴다.

사용 예
  blender -b --factory-startup --python tools/blender/varco_to_game.py -- \
      --high art_source/varco/crop_turnip_raw.glb --name crop_turnip \
      --fit height --size 0.35 --tris 1200 --tex 1024 \
      --out assets/models/crops/crop_turnip.glb --blend art_source/blend/crop_turnip.blend \
      --preview docs/previews/crop_turnip.png

A등급(플레이어·NPC·건물)은 이 결과를 출발점으로 삼아 Blender에서 직접 리토폴로지·UV·텍스처를 다듬는다.
"""

import argparse
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from budgets import BUDGETS, NAME_RE, kind_of  # noqa: E402


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--high", required=True, help="VARCO 하이폴리 glb")
    p.add_argument("--low", help="VARCO 리메시 glb (없으면 데시메이트)")
    p.add_argument("--name", required=True, help="에셋 이름, 예: crop_turnip")
    p.add_argument("--fit", choices=["height", "width", "depth", "max"], default="height")
    p.add_argument("--size", type=float, required=True, help="--fit 축의 목표 크기(m)")
    p.add_argument("--tris", type=int, default=0, help="데시메이트 목표 삼각형 수 (기본: 예산의 80%)")
    p.add_argument("--tex", type=int, default=1024, help="베이크 텍스처 한 변 px")
    p.add_argument("--no-normal", action="store_true", help="노멀맵을 굽지 않는다")
    p.add_argument("--smooth-angle", type=float, default=40.0)
    p.add_argument("--keep-uv", action="store_true",
                   help="베이크하지 않고 VARCO의 UV와 텍스처를 그대로 줄여 쓴다(얇은 잎처럼 베이크가 빗나가는 물체용)")
    p.add_argument("--out", required=True, help="게임용 glb 경로")
    p.add_argument("--blend", help="수작업 폴리싱용 .blend 저장 경로")
    p.add_argument("--preview", help="미리보기 PNG 경로")
    p.add_argument("--report", help="리포트 JSON 경로 (기본: --out 옆 .report.json)")
    return p.parse_args(argv)


# ---------------------------------------------------------------- 공통 도우미

def import_glb(path, label):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    if not meshes:
        raise SystemExit(f"{path}: 메시가 없습니다")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    # glTF 가져오기가 만든 빈 부모를 떼어 내고 변환을 적용한다.
    if obj.parent:
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
    for o in new:
        if o != obj and o.name in bpy.data.objects and o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    obj.name = label
    apply_transforms(obj)
    return obj


def apply_transforms(obj):
    select_only(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def select_only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def world_bbox(obj):
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def normalize(obj, fit, size):
    """크기를 맞추고 원점을 바닥 중앙에 둔다. Blender는 Z가 위."""
    mn, mx = world_bbox(obj)
    dims = mx - mn
    ref = {"height": dims.z, "width": dims.x, "depth": dims.y, "max": max(dims)}[fit]
    s = size / ref if ref > 1e-6 else 1.0
    obj.scale = (s, s, s)
    apply_transforms(obj)
    mn, mx = world_bbox(obj)
    obj.location = (-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z)
    apply_transforms(obj)


def match_bbox(obj, ref):
    """리메시 결과를 하이폴리와 같은 위치·크기로 맞춘다."""
    mn, mx = world_bbox(obj)
    rmn, rmx = world_bbox(ref)
    s = max(rmx - rmn) / max(mx - mn)
    obj.scale = (s, s, s)
    apply_transforms(obj)
    mn, mx = world_bbox(obj)
    obj.location = ((rmn + rmx) / 2) - ((mn + mx) / 2)
    apply_transforms(obj)


def cleanup(obj, merge_dist):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge_dist)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=merge_dist * 0.5)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # 아주 작은 떠 있는 조각(전체 면 수의 0.5% 미만)을 지운다. AI 메시에 자주 생긴다.
    bm.faces.ensure_lookup_table()
    seen, islands = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, island = [f], []
        seen.add(f)
        while stack:
            cur = stack.pop()
            island.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf not in seen:
                        seen.add(nf)
                        stack.append(nf)
        islands.append(island)
    total = len(bm.faces)
    small = [f for isl in islands if len(isl) < total * 0.005 for f in isl]
    if small and len(islands) > 1:
        bmesh.ops.delete(bm, geom=small, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(islands), len(small)


def decimate(obj, target_tris):
    cur = tri_count(obj)
    if cur <= target_tris:
        return
    select_only(obj)
    mod = obj.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = target_tris / cur
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def unwrap(obj):
    select_only(obj)
    me = obj.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006, area_weight=0.0, scale_to_bounds=True)
    bpy.ops.uv.pack_islands(margin=0.006, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def new_image(name, size, non_color=False):
    img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
    img.generated_color = (0.5, 0.5, 1.0, 1.0) if non_color else (0.5, 0.5, 0.5, 1.0)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def build_low_material(obj, name, albedo, normal):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.85
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex_a = nt.nodes.new("ShaderNodeTexImage")
    tex_a.image = albedo
    tex_a.name = "albedo"
    nt.links.new(tex_a.outputs["Color"], bsdf.inputs["Base Color"])
    tex_n = None
    if normal is not None:
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = normal
        tex_n.name = "normal"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return mat, tex_a, tex_n


def source_images(obj):
    """VARCO 재질에서 기본색·노멀 이미지를 찾는다."""
    base = normal = None
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        for link in mat.node_tree.links:
            to = link.to_node
            frm = link.from_node
            if frm.type != "TEX_IMAGE":
                continue
            if to.type == "BSDF_PRINCIPLED" and link.to_socket.name == "Base Color":
                base = frm.image
            elif to.type == "NORMAL_MAP":
                normal = frm.image
    return base, normal


def scaled_copy(img, name, size, non_color=False):
    if img is None:
        return None
    # 원본을 복사해 줄인 뒤 픽셀만 새 이미지에 옮긴다. 복사본을 바로 pack 하면 원래 크기 파일이 들어간다.
    tmp = img.copy()
    tmp.scale(size, size)
    out = bpy.data.images.new(name, size, size, alpha=False)
    if non_color:
        out.colorspace_settings.name = "Non-Color"
    buf = np.empty(size * size * 4, dtype=np.float32)
    tmp.pixels.foreach_get(buf)
    out.pixels.foreach_set(buf)
    out.pack()
    bpy.data.images.remove(tmp)
    return out


def bake(high, low, mat, node, bake_type, size_ref):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    nt = mat.node_tree
    nt.nodes.active = node
    bpy.ops.object.select_all(action="DESELECT")
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bk = scene.render.bake
    bk.use_selected_to_active = True
    bk.use_cage = False
    bk.cage_extrusion = size_ref * 0.02
    bk.max_ray_distance = size_ref * 0.1
    bk.margin = 8
    if bake_type == "DIFFUSE":
        bk.use_pass_direct = False
        bk.use_pass_indirect = False
        bk.use_pass_color = True
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    else:
        bk.normal_space = "TANGENT"
        bpy.ops.object.bake(type="NORMAL")


def render_preview(obj, path, size_ref):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("preview") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.82, 0.8, 0.76, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    mn, mx = world_bbox(obj)
    center = (mn + mx) / 2
    cam_data = bpy.data.cameras.new("preview_cam")
    cam_data.lens = 70
    cam = bpy.data.objects.new("preview_cam", cam_data)
    scene.collection.objects.link(cam)
    d = size_ref * 2.5
    cam.location = center + Vector((d * 0.62, -d * 0.78, d * 0.48))
    direction = center - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    sun_data = bpy.data.lights.new("preview_sun", "SUN")
    sun_data.energy = 3.5
    sun = bpy.data.objects.new("preview_sun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)
    scene.render.filepath = os.path.abspath(path)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    for o in (cam, sun):
        bpy.data.objects.remove(o, do_unlink=True)


# ---------------------------------------------------------------- 본 공정

def main():
    a = parse_args()
    if not NAME_RE.match(a.name):
        raise SystemExit(f"이름 규칙 위반: {a.name} (예: crop_turnip, prop_fence_wood_a)")
    kind = kind_of(a.name)
    max_tris, max_tex, _ = BUDGETS[kind]
    target = a.tris or int(max_tris * 0.8)
    if a.tex > max_tex:
        print(f"경고: 텍스처 {a.tex}px 이 {kind} 예산 {max_tex}px 보다 큽니다")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    high = import_glb(a.high, a.name + "_high")
    normalize(high, a.fit, a.size)
    mn, mx = world_bbox(high)
    size_ref = max(mx - mn)
    high_tris = tri_count(high)

    if a.low:
        low = import_glb(a.low, a.name)
        match_bbox(low, high)
        source = "varco_remesh"
    else:
        select_only(high)
        bpy.ops.object.duplicate()
        low = bpy.context.view_layer.objects.active
        low.name = a.name
        source = "decimate"
    islands, removed = cleanup(low, size_ref * 0.0005)
    decimate(low, target)
    cleanup(low, size_ref * 0.0005)
    # 줄이면서 바닥 아래로 내려간 꼭짓점이 생길 수 있어 다시 바닥에 맞춘다.
    lmn, _ = world_bbox(low)
    if abs(lmn.z) > 1e-4:
        low.location.z -= lmn.z
        apply_transforms(low)
    select_only(low)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(a.smooth_angle))

    if a.keep_uv:
        if a.low:
            raise SystemExit("--keep-uv 는 --low 없이(데시메이트로) 써야 한다")
        src_base, src_normal = source_images(high)
        albedo = scaled_copy(src_base, a.name + "_albedo", a.tex)
        normal = None if a.no_normal else scaled_copy(src_normal, a.name + "_normal", a.tex, non_color=True)
        build_low_material(low, a.name, albedo, normal)
        source += "+keep_uv"
    else:
        unwrap(low)
        albedo = new_image(a.name + "_albedo", a.tex)
        normal = None if a.no_normal else new_image(a.name + "_normal", a.tex, non_color=True)
        mat, tex_a, tex_n = build_low_material(low, a.name, albedo, normal)
        bake(high, low, mat, tex_a, "DIFFUSE", size_ref)
        if tex_n is not None:
            bake(high, low, mat, tex_n, "NORMAL", size_ref)
        for img in (albedo, normal):
            if img is not None:
                img.pack()

    # 폴리싱용 .blend: 하이폴리를 숨긴 채 함께 저장한다(재베이크용).
    if a.blend:
        os.makedirs(os.path.dirname(os.path.abspath(a.blend)), exist_ok=True)
        high.hide_render = True
        high.hide_set(True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.blend), compress=True)
        high.hide_set(False)

    if a.preview:
        high.hide_render = True
        render_preview(low, a.preview, size_ref)

    # 게임용 glb: 로우폴리만 내보낸다.
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    select_only(low)
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(a.out),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_image_format="AUTO",
        export_materials="EXPORT",
    )

    lmn, lmx = world_bbox(low)
    dims = lmx - lmn
    report = {
        "name": a.name,
        "source": source,
        "high": os.path.basename(a.high),
        "high_tris": high_tris,
        "low_tris": tri_count(low),
        "budget_tris": max_tris,
        "texture_px": a.tex,
        "normal_map": normal is not None,
        "dimensions_m": [round(dims.x, 3), round(dims.y, 3), round(dims.z, 3)],
        "islands_before_cleanup": islands,
        "faces_removed_as_debris": removed,
        "out": a.out,
    }
    rpath = a.report or os.path.splitext(a.out)[0] + ".report.json"
    os.makedirs(os.path.dirname(os.path.abspath(rpath)), exist_ok=True)
    with open(rpath, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print("REPORT " + json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
