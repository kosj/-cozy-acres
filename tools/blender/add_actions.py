"""리깅된 캐릭터 glb에 동작을 더한다.

1) VARCO Animate 결과에서 동작을 가져와 원하는 구간만 잘라 붙인다(같은 VARCO Rig 뼈대여야 한다).
2) 손으로 짠 키프레임 동작을 스크립트로 만든다: 도구 휘두르기(swing), 물 주기(water).
   뼈 방향을 "어느 쪽을 가리켜라"로 정하면 회전값을 계산해 키를 넣는다. 캐릭터는 -Y(앞)를 본다.

사용 예
  blender -b --factory-startup --python tools/blender/add_actions.py -- \
      --model assets/models/characters/char_player.glb \
      --varco pickup=art_source/varco/char_player_rig_pickup.glb:34:134 \
      --procedural swing water \
      --out assets/models/characters/char_player.glb

Godot은 이름이 _loop 로 끝나지 않는 동작을 한 번만 재생한다(swing, water, pickup).
"""

import argparse
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--model", required=True)
    p.add_argument("--varco", action="append", default=[], help="이름=glb[:시작프레임:끝프레임]")
    p.add_argument("--procedural", nargs="*", default=[])
    p.add_argument("--out", required=True)
    return p.parse_args(argv)


def fcurves_of(action):
    if hasattr(action, "layers") and action.layers:
        for layer in action.layers:
            for strip in layer.strips:
                for bag in getattr(strip, "channelbags", []):
                    yield from bag.fcurves
    elif hasattr(action, "fcurves"):
        yield from action.fcurves


def import_objects(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def bone_scale(arm):
    b = arm.data.bones
    return (b["Head"].head_local - b["Hips"].head_local).length


# ---------------------------------------------------------------- VARCO 동작 가져오기

def take_varco_action(name, spec, arm):
    parts = spec.split(":")
    path = parts[0]
    start = float(parts[1]) if len(parts) > 1 else None
    end = float(parts[2]) if len(parts) > 2 else None
    objs = import_objects(path)
    src_arm = next(o for o in objs if o.type == "ARMATURE")
    act = src_arm.animation_data.action
    act.name = name
    act.use_fake_user = True
    k = bone_scale(arm) / bone_scale(src_arm)
    lo = start if start is not None else act.frame_range[0]
    for fc in fcurves_of(act):
        keep = [(kp.co.x, kp.co.y) for kp in fc.keyframe_points if (start is None or kp.co.x >= start) and (end is None or kp.co.x <= end)]
        scale = k if fc.data_path.endswith("location") else 1.0
        while fc.keyframe_points:
            fc.keyframe_points.remove(fc.keyframe_points[0])
        for x, y in keep:
            kp = fc.keyframe_points.insert(x - lo + 1, y * scale)
            kp.interpolation = "LINEAR"
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    straighten_heading(act, arm)
    return act


def straighten_heading(act, arm, root="Hips"):
    """VARCO 동작 가운데 몸 전체가 옆(90도)을 보고 뛰는 것이 있다(run, jog_looping).
    엉덩이 뼈가 바라보는 방향의 평균을 재서, 캐릭터 앞(-Y)에서 90도 단위로 벗어나 있으면
    엉덩이 회전·위치 키를 그만큼 되돌린다. 걷기처럼 이미 앞을 보는 동작은 그대로 둔다."""
    bone = arm.data.bones.get(root)
    if bone is None:
        return
    rest = bone.matrix_local.to_3x3()
    rest_q = rest.to_quaternion()
    path_q = f'pose.bones["{root}"].rotation_quaternion'
    path_l = f'pose.bones["{root}"].location'
    curves = {(fc.data_path, fc.array_index): fc for fc in fcurves_of(act)}
    qc = [curves.get((path_q, i)) for i in range(4)]
    if any(c is None for c in qc):
        return
    frames = sorted({kp.co.x for kp in qc[0].keyframe_points})
    fwd_local = rest.inverted() @ Vector((0, -1, 0))
    sx = sy = 0.0
    for f in frames:
        q = Quaternion([c.evaluate(f) for c in qc])
        v = rest @ (q @ fwd_local)
        ang = math.atan2(v.x, -v.y)
        sx += math.cos(ang)
        sy += math.sin(ang)
    mean = math.degrees(math.atan2(sy, sx))
    snap = round(mean / 90.0) * 90.0
    if abs(snap) < 1.0 or abs(mean - snap) > 25.0:
        print(f"HEADING {act.name}: 평균 {mean:.1f}도, 그대로 둔다")
        return
    yaw = Quaternion(Vector((0, 0, 1)), math.radians(-snap))
    fix = rest_q.inverted() @ yaw @ rest_q
    for f_idx in range(len(qc[0].keyframe_points)):
        kps = [c.keyframe_points[f_idx] for c in qc]
        q = fix @ Quaternion([kp.co.y for kp in kps])
        for i, kp in enumerate(kps):
            kp.co.y = q[i]
            kp.handle_left.y = q[i]
            kp.handle_right.y = q[i]
    lc = [curves.get((path_l, i)) for i in range(3)]
    if all(c is not None for c in lc) and len({len(c.keyframe_points) for c in lc}) == 1:
        for f_idx in range(len(lc[0].keyframe_points)):
            kps = [c.keyframe_points[f_idx] for c in lc]
            v = fix @ Vector([kp.co.y for kp in kps])
            for i, kp in enumerate(kps):
                kp.co.y = v[i]
                kp.handle_left.y = v[i]
                kp.handle_right.y = v[i]
    print(f"HEADING {act.name}: 평균 {mean:.1f}도 → {snap:.0f}도 되돌림")


# ---------------------------------------------------------------- 손으로 짠 동작

class Poser:
    """대기 자세에서 출발해 뼈 방향을 바꾸고, 그 회전값을 프레임별로 모은다."""

    def __init__(self, arm, idle_action):
        self.arm = arm
        self.idle = {}
        self.idle_loc = {}
        ad = arm.animation_data
        ad.action = idle_action
        if hasattr(ad, "action_slot") and idle_action.slots:
            ad.action_slot = idle_action.slots[0]
        bpy.context.scene.frame_set(int(idle_action.frame_range[0]))
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            self.idle[pb.name] = pb.rotation_quaternion.copy()
            self.idle_loc[pb.name] = pb.location.copy()
        ad.action = None
        self.keys = []  # (frame, {bone: quat}, {bone: loc})

    def reset(self):
        for pb in self.arm.pose.bones:
            pb.rotation_quaternion = self.idle[pb.name]
            pb.location = self.idle_loc[pb.name]
        bpy.context.view_layer.update()

    def aim(self, bone, direction, blend=1.0):
        """뼈가 direction(아마추어 공간)을 가리키도록 돌린다. blend 로 대기 자세와 섞는다."""
        pb = self.arm.pose.bones[bone]
        m = pb.matrix.copy()
        cur = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
        q = cur.rotation_difference(Vector(direction).normalized())
        q = Quaternion().slerp(q, blend)
        new = q.to_matrix().to_4x4() @ m.to_3x3().to_4x4()
        new.translation = m.translation
        pb.matrix = new
        bpy.context.view_layer.update()

    def bend(self, bone, axis, degrees):
        """뼈를 아마추어 공간의 축 기준으로 굽힌다(척추 숙이기 등)."""
        pb = self.arm.pose.bones[bone]
        m = pb.matrix.copy()
        r = Matrix.Rotation(math.radians(degrees), 4, axis)
        new = r @ m.to_3x3().to_4x4()
        new.translation = m.translation
        pb.matrix = new
        bpy.context.view_layer.update()

    def capture(self, frame):
        rots = {pb.name: pb.rotation_quaternion.copy() for pb in self.arm.pose.bones}
        locs = {pb.name: pb.location.copy() for pb in self.arm.pose.bones}
        self.keys.append((frame, rots, locs))

    def build(self, name):
        ad = self.arm.animation_data
        ad.action = None
        for frame, rots, locs in self.keys:
            for pb in self.arm.pose.bones:
                pb.rotation_quaternion = rots[pb.name]
                pb.keyframe_insert("rotation_quaternion", frame=frame)
                if pb.name == "Hips":
                    pb.location = locs[pb.name]
                    pb.keyframe_insert("location", frame=frame)
        act = ad.action
        act.name = name
        act.use_fake_user = True
        ad.action = None
        self.keys = []
        return act


def side_x(arm, bone):
    return 1.0 if arm.data.bones[bone].head_local.x > 0 else -1.0


def make_swing(poser):
    """두 손으로 괭이·도끼·곡괭이를 머리 위로 들었다가 앞 땅으로 내려친다. 24프레임(30fps, 0.8초)."""
    arm = poser.arm
    rx = side_x(arm, "RightArm")
    lx = side_x(arm, "LeftArm")
    forward = Vector((0, -1, 0))

    poser.reset()
    poser.capture(1)

    # 들어 올리기: 위팔은 앞위, 아래팔은 머리 뒤로. 등을 살짝 젖힌다.
    poser.reset()
    poser.bend("Spine1", "X", -8)
    poser.aim("RightArm", (-rx * 0.25, -0.35, 1.0))
    poser.aim("LeftArm", (-lx * 0.25, -0.35, 1.0))
    poser.aim("RightForeArm", (-rx * 0.15, 0.35, 1.0))
    poser.aim("LeftForeArm", (-lx * 0.15, 0.35, 1.0))
    poser.capture(9)

    # 내려치기: 팔을 앞아래로 쭉 뻗고 허리를 숙인다.
    poser.reset()
    poser.bend("Spine", "X", 12)
    poser.bend("Spine1", "X", 10)
    poser.aim("RightArm", (-rx * 0.3, -1.0, -0.45))
    poser.aim("LeftArm", (-lx * 0.3, -1.0, -0.45))
    poser.aim("RightForeArm", (-rx * 0.1, -1.0, -0.7))
    poser.aim("LeftForeArm", (-lx * 0.1, -1.0, -0.7))
    poser.capture(14)
    poser.capture(17)

    poser.reset()
    poser.capture(27)
    return poser.build("swing")


def make_water(poser):
    """오른손에 든 물뿌리개를 앞으로 내밀어 기울였다가 돌아온다. 30프레임(1초)."""
    arm = poser.arm
    rx = side_x(arm, "RightArm")
    poser.reset()
    poser.capture(1)
    for frame, tilt in [(8, 0.0), (14, 1.0), (22, 1.0)]:
        poser.reset()
        poser.bend("Spine1", "X", 6)
        poser.aim("RightArm", (rx * 0.15, -1.0, -0.55))
        poser.aim("RightForeArm", (rx * 0.05, -1.0, -0.25 - 0.25 * tilt))
        poser.capture(frame)
    poser.reset()
    poser.capture(30)
    return poser.build("water")


# ---------------------------------------------------------------- 본 공정

def main():
    a = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    objs = import_objects(a.model)
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and o.parent == arm]
    for o in objs:
        if o.type == "MESH" and o not in meshes:
            bpy.data.objects.remove(o, do_unlink=True)

    # glb 안의 기존 동작(idle_loop, walk_loop 등)
    actions = {}
    for act in bpy.data.actions:
        act.use_fake_user = True
        actions[act.name] = act
    ad = arm.animation_data or arm.animation_data_create()
    for t in list(ad.nla_tracks):
        ad.nla_tracks.remove(t)
    idle = next((v for k, v in actions.items() if k.startswith("idle")), None)

    for spec in a.varco:
        name, path = spec.split("=", 1)
        actions[name] = take_varco_action(name, path, arm)

    if a.procedural:
        poser = Poser(arm, idle)
        if "swing" in a.procedural:
            actions["swing"] = make_swing(poser)
        if "water" in a.procedural:
            actions["water"] = make_water(poser)
        poser.reset()

    for name, act in actions.items():
        track = ad.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, int(act.frame_range[0]), act)
        strip.name = name
        track.mute = True
    ad.action = None

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(a.out),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_yup=True,
    )
    print("ACTIONS", {n: [round(x, 1) for x in act.frame_range] for n, act in actions.items()})


if __name__ == "__main__":
    main()
