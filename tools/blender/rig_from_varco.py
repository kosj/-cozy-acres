"""VARCO 자동 리깅·애니메이션 결과를 게임용 로우폴리에 옮겨 붙인다 (인간형 캐릭터용).

VARCO Rig/Animate 노드는 VARCO 리메시 메시에 뼈대와 동작을 붙여 준다.
이 스크립트는 그 뼈대와 동작만 가져오고, 메시는 우리가 베이크한 로우폴리(varco_to_game.py 결과)를 쓴다.
  1. 첫 번째 동작 파일에서 뼈대와 스킨 메시를 불러온다.
  2. 나머지 동작 파일에서 동작(Action)만 가져온다.
  3. 기본 자세(T포즈)에서 우리 로우폴리를 VARCO 메시 위치·크기에 맞추고 스킨 가중치를 옮긴다.
  4. 전체를 목표 키로 키우고(위치 키프레임도 같은 배율로), 동작마다 NLA 트랙을 만들어 glb로 내보낸다.

사용 예
  blender -b --factory-startup --python tools/blender/rig_from_varco.py -- \
      --mesh art_source/varco/char_player_low.glb \
      --anim walk_loop=art_source/varco/char_player_rig_walk.glb \
      --anim idle_loop=art_source/varco/char_player_rig_idle.glb \
      --height 1.65 --out assets/models/characters/char_player.glb

동작 이름 끝의 _loop 는 Godot이 가져올 때 반복 재생으로 설정하는 표시다(Godot은 _loop 를 떼고 idle, walk 로 등록한다).
가중치는 자동 전이라 팔꿈치·앞치마 등은 Blender에서 Weight Paint로 손봐야 한다(A등급 폴리싱 항목).
"""

import argparse
import json
import os
import sys

import bpy
from mathutils import Vector


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--mesh", required=True, help="베이크된 로우폴리 glb (T포즈)")
    p.add_argument("--anim", action="append", required=True, help="이름=VARCO 애니메이션 glb, 여러 번")
    p.add_argument("--height", type=float, required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report")
    p.add_argument("--preview", help="걷기 중간 프레임 미리보기 PNG")
    return p.parse_args(argv)


def imported(fn):
    before = set(bpy.data.objects)
    fn()
    return [o for o in bpy.data.objects if o not in before]


def bbox(objs, depsgraph):
    pts = []
    for o in objs:
        ev = o.evaluated_get(depsgraph)
        me = ev.to_mesh()
        pts += [ev.matrix_world @ v.co for v in me.vertices]
        ev.to_mesh_clear()
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def select_only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def main():
    a = parse_args()
    anims = [s.split("=", 1) for s in a.anim]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0

    # 1. 뼈대 + VARCO 스킨 메시
    first_name, first_path = anims[0]
    objs = imported(lambda: bpy.ops.import_scene.gltf(filepath=first_path))
    arm = next(o for o in objs if o.type == "ARMATURE")
    skinned = max((o for o in objs if o.type == "MESH" and o.parent == arm), key=lambda o: len(o.data.vertices))
    for o in objs:
        if o not in (arm, skinned):
            bpy.data.objects.remove(o, do_unlink=True)
    actions = {}
    act = arm.animation_data.action
    act.name = first_name
    act.use_fake_user = True
    actions[first_name] = act

    # 2. 나머지 동작
    for name, path in anims[1:]:
        objs2 = imported(lambda p=path: bpy.ops.import_scene.gltf(filepath=p))
        arm2 = next(o for o in objs2 if o.type == "ARMATURE")
        act2 = arm2.animation_data.action
        act2.name = name
        act2.use_fake_user = True
        actions[name] = act2
        for o in objs2:
            bpy.data.objects.remove(o, do_unlink=True)

    # 3. 기본 자세에서 로우폴리 정렬 + 가중치 전이
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    rmn, rmx = bbox([skinned], dg)

    low_objs = imported(lambda: bpy.ops.import_scene.gltf(filepath=a.mesh))
    low = next(o for o in low_objs if o.type == "MESH")
    for o in low_objs:
        if o != low:
            bpy.data.objects.remove(o, do_unlink=True)
    low.parent = None
    select_only(low)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    lmn, lmx = bbox([low], dg)
    s = (rmx.z - rmn.z) / (lmx.z - lmn.z)
    low.scale = (s, s, s)
    bpy.ops.object.transform_apply(scale=True)
    lmn, lmx = bbox([low], bpy.context.evaluated_depsgraph_get())
    low.location = Vector(((rmn.x + rmx.x) / 2, (rmn.y + rmx.y) / 2, rmn.z)) - Vector(((lmn.x + lmx.x) / 2, (lmn.y + lmx.y) / 2, lmn.z))
    bpy.ops.object.transform_apply(location=True)

    for vg in skinned.vertex_groups:
        low.vertex_groups.new(name=vg.name)
    dt = low.modifiers.new("WeightTransfer", "DATA_TRANSFER")
    dt.object = skinned
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    select_only(low)
    bpy.ops.object.modifier_apply(modifier=dt.name)
    bpy.data.objects.remove(skinned, do_unlink=True)

    low.parent = arm
    low.matrix_parent_inverse = arm.matrix_world.inverted()
    mod = low.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    low.name = os.path.splitext(os.path.basename(a.out))[0]

    # 4. 목표 키로 키우기. 뼈 위치 키프레임도 같은 배율로 키운다.
    dg = bpy.context.evaluated_depsgraph_get()
    mn, mx = bbox([low], dg)
    k = a.height / (mx.z - mn.z)
    arm.scale = (k, k, k)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for act in actions.values():
        for fc in _fcurves(act):
            if fc.data_path.endswith("location"):
                for kp in fc.keyframe_points:
                    kp.co.y *= k
                    kp.handle_left.y *= k
                    kp.handle_right.y *= k

    arm.data.pose_position = "POSE"
    arm.name = "Armature"
    ad = arm.animation_data or arm.animation_data_create()
    # glTF 가져오기가 만든 기본 트랙(Anim_0 등)을 지워야 같은 동작이 두 번 내보내지지 않는다.
    for track in list(ad.nla_tracks):
        ad.nla_tracks.remove(track)
    for name, act in actions.items():
        track = ad.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, int(act.frame_range[0]), act)
        strip.name = name
        track.mute = True
    ad.action = None

    if a.preview:
        _preview(arm, low, actions[first_name], a.preview, a.height)

    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    low.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(a.out),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_yup=True,
    )
    report = {
        "out": a.out,
        "bones": len(arm.data.bones),
        "animations": {n: [round(x, 1) for x in act.frame_range] for n, act in actions.items()},
        "tris": sum(len(p.vertices) - 2 for p in low.data.polygons),
        "height_m": a.height,
        "weights": "VARCO 자동 리깅에서 자동 전이 (손질 필요)",
    }
    if a.report:
        os.makedirs(os.path.dirname(os.path.abspath(a.report)), exist_ok=True)
        with open(a.report, "w", encoding="utf-8") as f:
            json.dump(report, f, ensure_ascii=False, indent=2)
    print("REPORT " + json.dumps(report, ensure_ascii=False))


def _fcurves(action):
    """Blender 4.4+ 의 레이어드 액션과 이전 방식 모두에서 F커브를 꺼낸다."""
    if hasattr(action, "layers") and action.layers:
        for layer in action.layers:
            for strip in layer.strips:
                for bag in getattr(strip, "channelbags", []):
                    yield from bag.fcurves
    elif hasattr(action, "fcurves"):
        yield from action.fcurves


def _preview(arm, low, action, path, height):
    import math

    scene = bpy.context.scene
    ad = arm.animation_data
    ad.action = action
    if hasattr(ad, "action_slot") and action.slots:
        ad.action_slot = action.slots[0]
    scene.frame_set(int(sum(action.frame_range) / 2))
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.resolution_x = scene.render.resolution_y = 640
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.82, 0.8, 0.76, 1.0)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 60
    scene.collection.objects.link(cam)
    target = Vector((0, 0, height * 0.5))
    cam.location = target + Vector((height * 1.6, -height * 2.2, height * 0.6))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    scene.collection.objects.link(sun)
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.objects.remove(sun, do_unlink=True)
    ad.action = None


if __name__ == "__main__":
    main()
