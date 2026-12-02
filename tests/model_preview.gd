extends Node3D
## 모델 검수표: glb 하나를 여러 방향에서 찍어 한 장으로 붙인다(Blender보다 빠르다).
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 800x800 res://tests/model_preview.tscn -- \
##       --model=res://assets/models/props/prop_signpost.glb --out=/tmp/p.png [--views=q,f,b,t] [--size=400]
##       [--zoom=1] [--focus=x,y,z] [--anim=walk --t=0.3]
## 방향: q(3/4 앞), f(앞), l(왼옆), r(오른옆), b(뒤), t(위에서, 게임 카메라 각도 52°)
## 모델 공간: +Z 앞, +Y 위.

const DIRS := {
	"q": Vector3(0.62, 0.3, 0.78), "f": Vector3(0, 0.12, 1), "l": Vector3(1, 0.12, 0),
	"r": Vector3(-1, 0.12, 0), "b": Vector3(0, 0.12, -1), "t": Vector3(0, 0.79, 0.62),
}


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var size := int(args.get("size", "400"))
	var zoom := float(args.get("zoom", "1"))
	var views: PackedStringArray = args.get("views", "q,f,b,t").split(",")

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.8, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var model := (load(args["model"]) as PackedScene).instantiate() as Node3D
	add_child(model)
	if args.has("anim"):
		var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play(args["anim"])
		ap.seek(float(args.get("t", "0")), true)
		ap.pause()
	await get_tree().process_frame
	var aabb := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	var center := aabb.get_center()
	if args.has("focus"):
		var f: PackedStringArray = args["focus"].split(",")
		center = Vector3(float(f[0]), float(f[1]), float(f[2]))
	var radius := aabb.size.length() * 0.5 / zoom

	var cam := Camera3D.new()
	cam.fov = 36
	add_child(cam)
	cam.current = true
	var sheet := Image.create(size * views.size(), size, false, Image.FORMAT_RGB8)
	for i in views.size():
		var d: Vector3 = DIRS[views[i]].normalized()
		cam.position = center + d * radius / tan(deg_to_rad(18.0)) * 1.05
		cam.look_at(center)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var vs := img.get_size()
		var side := mini(vs.x, vs.y)
		var crop := img.get_region(Rect2i((vs.x - side) / 2, (vs.y - side) / 2, side, side))
		crop.resize(size, size, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(crop, Rect2i(0, 0, size, size), Vector2i(i * size, 0))
	sheet.save_png(args.get("out", "/tmp/model_preview.png"))
	print("preview: ", args.get("out", "/tmp/model_preview.png"))
	get_tree().quit()
