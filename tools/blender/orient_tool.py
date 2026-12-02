"""손에 쥐는 도구의 방향과 원점을 맞춘다.

VARCO 도구는 비스듬히 누운 채로 나온다. 가장 긴 축(자루)을 찾아
  - 자루가 +Y(Godot에서도 +Y, 손뼈 방향)로 가게 세우고
  - 무거운 쪽(날)이 위로 가게 하고
  - 원점을 자루 아래쪽 끝에서 grip 비율만큼 올라간 곳(손이 쥐는 곳)에 둔다.
--hang 을 주면 손잡이가 위에 오도록 원점을 물체 맨 위 가운데에 둔다(물뿌리개).

사용 예
  blender -b --factory-startup --python tools/blender/orient_tool.py -- assets/models/tools/tool_hoe.glb --grip 0.18
"""

import argparse
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :]
    p = argparse.ArgumentParser()
    p.add_argument("path")
    p.add_argument("--grip", type=float, default=0.2)
    p.add_argument("--hang", action="store_true")
    a = p.parse_args(argv)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=a.path)
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if obj.parent:
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = obj.data
    pts = np.array([v.co[:] for v in me.vertices])

    if a.hang:
        top = pts[:, 2].max()
        cx, cy = (pts[:, 0].min() + pts[:, 0].max()) / 2, (pts[:, 1].min() + pts[:, 1].max()) / 2
        me.transform(Matrix.Translation(Vector((-cx, -cy, -top))))
    else:
        center = pts.mean(axis=0)
        q = pts - center
        _, _, vt = np.linalg.svd(q, full_matrices=False)
        axis = Vector(vt[0])
        proj = q @ vt[0]
        lo, hi = proj.min(), proj.max()
        # 양 끝 15% 구간의 퍼짐을 비교해 날(퍼진 쪽)을 찾는다.
        def spread(mask):
            sub = q[mask] - np.outer(proj[mask], vt[0])
            return np.linalg.norm(sub, axis=1).mean() if mask.any() else 0.0
        span = hi - lo
        head_hi = spread(proj > hi - span * 0.15) > spread(proj < lo + span * 0.15)
        if not head_hi:
            axis = -axis
            proj = -proj
            lo, hi = -hi, -lo
        # Blender Z가 glTF/Godot의 +Y 이다. 자루를 +Z로 세운다.
        rot = axis.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4()
        grip_point = Vector(center) + axis * (lo + span * a.grip)
        me.transform(Matrix.Translation(-grip_point))
        me.transform(rot)
    me.update()
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(a.path), export_format="GLB", use_selection=True, export_yup=True)
    pts2 = np.array([v.co[:] for v in me.vertices])
    print("ORIENTED", os.path.basename(a.path), "zmin=%.3f zmax=%.3f" % (pts2[:, 2].min(), pts2[:, 2].max()))


if __name__ == "__main__":
    main()
