"""게임용 glb로 아이템 아이콘(투명 배경 PNG)을 찍는다.

사용 예
  blender -b --factory-startup --python tools/blender/render_icons.py -- \
      --size 128 --out assets/ui/icons hoe=assets/models/tools/tool_hoe.glb turnip=assets/models/crops/crop_turnip.glb

직교 카메라로 3/4 위에서 물체 전체가 들어오게 찍는다. 조명은 게임과 비슷하게 따뜻한 해 + 차가운 보조광.
"""

import argparse
import math
import os
import sys

import bpy
from mathutils import Vector


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :]
    p = argparse.ArgumentParser()
    p.add_argument("--size", type=int, default=128)
    p.add_argument("--out", required=True)
    p.add_argument("items", nargs="+", help="아이템id=glb경로")
    a = p.parse_args(argv)
    os.makedirs(a.out, exist_ok=True)

    for spec in a.items:
        item_id, path = spec.split("=", 1)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = 24
        scene.render.film_transparent = True
        scene.render.resolution_x = scene.render.resolution_y = a.size
        scene.view_settings.view_transform = "Standard"
        world = bpy.data.worlds.new("w")
        scene.world = world
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.78, 0.85, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 0.8

        bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
        meshes = [o for o in scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
        pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
        mn = Vector((min(q.x for q in pts), min(q.y for q in pts), min(q.z for q in pts)))
        mx = Vector((max(q.x for q in pts), max(q.y for q in pts), max(q.z for q in pts)))
        center = (mn + mx) / 2
        size = max(mx - mn)

        cam_data = bpy.data.cameras.new("cam")
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = size * 1.18
        cam = bpy.data.objects.new("cam", cam_data)
        scene.collection.objects.link(cam)
        d = Vector((0.75, -1.0, 0.85)).normalized() * size * 3
        cam.location = center + d
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam

        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.2
        sun.data.color = (1.0, 0.95, 0.86)
        sun.rotation_euler = (math.radians(45), math.radians(15), math.radians(30))
        scene.collection.objects.link(sun)

        scene.render.filepath = os.path.abspath(os.path.join(a.out, item_id + ".png"))
        bpy.ops.render.render(write_still=True)
        print("ICON", item_id)


if __name__ == "__main__":
    main()
