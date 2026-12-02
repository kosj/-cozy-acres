"""숲 가장자리용 가벼운 나무(tree_oak 를 줄인 것)를 만든다.

VARCO 나무는 삼각형마다 꼭짓점이 따로라(5236개) Godot 가져오기의 LOD 생성이 줄이지 못한다.
여기서 같은 자리 꼭짓점을 합친 뒤 줄여서 OBJ(모양만, 재질 없음)로 내보낸다. 텍스처는 게임이 원래 나무 재질을 그대로 쓴다.

  blender -b -P tools/blender/make_far_tree.py -- <입력 glb> <출력 obj> [비율=0.45]
"""
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
ratio = float(argv[2]) if len(argv) > 2 else 0.45

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
before = len(obj.data.polygons)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0005)
bpy.ops.object.mode_set(mode="OBJECT")
mod = obj.modifiers.new("dec", "DECIMATE")
mod.decimate_type = "COLLAPSE"
mod.ratio = ratio
mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=mod.name)
# 원래 나무처럼 면마다 각진 음영을 남긴다(부드럽게 하면 잎 덩어리가 공처럼 보인다).
bpy.ops.object.shade_flat()
after = len(obj.data.polygons)
bpy.ops.wm.obj_export(filepath=dst, export_materials=False, export_uv=True, export_normals=True,
                      export_selected_objects=False, forward_axis="NEGATIVE_Z", up_axis="Y", apply_modifiers=True)
print(f"far tree: {before} -> {after} faces -> {dst}")
