"""표지판의 접힌 왼쪽 화살표를 고친다.

VARCO 생성 단계에서 위쪽(왼쪽을 가리키는) 화살표가 기둥 옆으로 접혀 나왔다. 그 면들을 지우고,
멀쩡한 아래 화살표를 기둥 가운데를 축으로 좌우로 뒤집어 위로 올려 붙인다(텍스처·UV는 그대로 쓴다).
조금 비뚜름하게 달아서 손으로 만든 표지판처럼 보이게 한다.

  blender -b -P tools/blender/fix_signpost.py -- assets/models/props/prop_signpost.glb <출력.glb>
"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
bm = bmesh.new()
bm.from_mesh(obj.data)
bm.faces.ensure_lookup_table()

# Blender 공간(Z 위, -Y 앞). 기둥: x -0.165~0.08, y -0.135~0.105.
POST_X = (-0.165 + 0.08) * 0.5


def center(f):
    return f.calc_center_median()


def in_box(c, lo, hi):
    return all(lo[i] <= c[i] <= hi[i] for i in range(3))


# 1) 접힌 화살표: 기둥 왼쪽 바깥, 높이 1.3m 위
folded = [f for f in bm.faces if center(f).x < -0.168 and center(f).z > 1.3]
# 기둥에 붙은 못·받침 중 접힌 판에 딸린 것(기둥 앞 왼쪽 위)도 같이 지운다
folded += [f for f in bm.faces if f not in folded and in_box(center(f), (-0.21, -0.26, 1.44), (-0.08, -0.12, 1.72))]
bmesh.ops.delete(bm, geom=list(set(folded)), context="FACES")
print(f"접힌 화살표 면 {len(set(folded))}개 지움")

# 2) 아래 화살표(기둥 앞, 오른쪽을 가리킴)
bm.faces.ensure_lookup_table()
# 꼭짓점이 모두 상자 안인 면만(VARCO 메시에는 기둥까지 길게 이어진 가는 삼각형이 섞여 있어서,
# 가운데만 보고 고르면 그 삼각형이 따라 올라가 기둥 위로 가시처럼 삐져나온다)
good = [f for f in bm.faces if all(in_box(v.co, (-0.27, -0.37, 0.84), (0.66, -0.118, 1.35)) for v in f.verts)]
print(f"아래 화살표 면 {len(good)}개 복사")
dup = bmesh.ops.duplicate(bm, geom=good)
new_verts = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMVert)]
new_faces = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMFace)]

# 좌우 뒤집기(기둥 가운데 축) → 위로 0.47m, 앞으로 살짝, 4도 기울이기
mirror = Matrix.Translation((POST_X, 0, 0)) @ Matrix.Scale(-1, 4, (1, 0, 0)) @ Matrix.Translation((-POST_X, 0, 0))
tilt_center = Vector((POST_X, -0.2, 1.56))
tilt = Matrix.Translation(tilt_center) @ Matrix.Rotation(math.radians(-4.0), 4, "Y") @ Matrix.Translation(-tilt_center)
lift = Matrix.Translation((0.0, -0.012, 0.47))
bmesh.ops.transform(bm, matrix=tilt @ lift @ mirror, verts=new_verts)
# 뒤집으면 면 방향이 바뀌므로 노멀을 되돌린다
bmesh.ops.reverse_faces(bm, faces=new_faces)

bm.normal_update()
bm.to_mesh(obj.data)
bm.free()
obj.data.update()

bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True)
bpy.context.view_layer.objects.active = obj
bpy.ops.export_scene.gltf(
    filepath=dst, export_format="GLB", use_selection=True, export_apply=True,
    export_yup=True, export_image_format="AUTO", export_materials="EXPORT",
)
print("저장:", dst)
