extends Node3D
## 동작 검수표: 플레이어 동작을 프레임마다 멈춰 옆모습·게임 카메라 두 방향으로 찍어 한 장으로 붙인다.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/anim_sheet.tscn -- \
##       --out=/tmp/anim [--only=swing_pickaxe] [--frames=8] [--times=0.26,0.4,0.47] [--cell=260] [--zoom=1.0]
## 결과: <out>/<동작>_<도구>.png (위 줄 옆모습, 아래 줄 게임 카메라), <out>/index.txt
## 동작을 고친 뒤 눈으로 비교하는 데 쓴다. 숫자 검사는 tests/anim_test.gd.

var CELL := 260
var _zoom := 1.0
const CASES := [
	["idle", -1], ["walk", -1], ["run", -1],
	# 도구를 들고 다니는 모습(손에 세워 든 괭이·도끼, 옆에 든 물뿌리개)
	["idle", ItemData.Tool.HOE], ["walk", ItemData.Tool.HOE], ["run", ItemData.Tool.HOE],
	["idle", ItemData.Tool.AXE], ["run", ItemData.Tool.AXE], ["idle", ItemData.Tool.WATERING_CAN], ["run", ItemData.Tool.WATERING_CAN],
	["swing", ItemData.Tool.HOE], ["swing", ItemData.Tool.AXE], ["swing", ItemData.Tool.PICKAXE],
	["water", ItemData.Tool.WATERING_CAN], ["pull", -1], ["sow", -1],
	# 낚싯대: 들고 다니기, 던지기
	["idle", ItemData.Tool.ROD], ["walk", ItemData.Tool.ROD], ["cast", ItemData.Tool.ROD],
]

var _player: Player
var _cam: Camera3D


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = args.get("out", "/tmp/anim")
	var frames := int(args.get("frames", "8"))
	CELL = int(args.get("cell", "260"))
	_zoom = float(args.get("zoom", "1.0"))
	var times := PackedFloat32Array()
	if args.has("times"):
		for v in args["times"].split(","):
			times.append(float(v))
		frames = times.size()
	DirAccess.make_dir_recursive_absolute(out)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.84, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.45, 0.32)
	ground.material_override = gm
	add_child(ground)
	# 땅에 한 칸(1m) 눈금: 내려치는 자리가 앞 칸 가운데(0, 0, 0.85)인지 본다.
	var mark := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.01, 0.9)
	mark.mesh = box
	mark.position = Vector3(0, 0.005, 1.0)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.4, 0.3, 0.2)
	mark.material_override = mm
	add_child(mark)

	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	await get_tree().process_frame
	_player.set_process(false)
	_player.set_physics_process(false)
	_player.face_direction(Vector3.BACK)  # 앞(+Z)을 본다
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true

	var anim: AnimationPlayer = _player.find_child("AnimationPlayer", true, false)
	var index := PackedStringArray()
	for c in CASES:
		var name: String = c[0]
		var tool: int = c[1]
		var key := name if tool < 0 else "%s_%s" % [name, ItemData.Tool.keys()[tool].to_lower()]
		if args.has("only") and not key.contains(args["only"]):
			continue
		var length := _player.debug_action_length(name, tool) if name not in ["idle", "walk", "run"] else anim.get_animation(name).length
		if length <= 0.0:
			index.append("%s: 동작 없음" % key)
			continue
		var sheet := Image.create(CELL * frames, CELL * 2, false, Image.FORMAT_RGB8)
		for row in 2:
			_set_camera(row)
			for i in frames:
				var t := times[i] if not times.is_empty() else length * i / float(maxi(frames - 1, 1))
				_pose(anim, name, tool, t)
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				var vs := img.get_size()
				var side := mini(vs.x, vs.y)
				var crop := img.get_region(Rect2i((vs.x - side) / 2, (vs.y - side) / 2, side, side))
				crop.resize(CELL, CELL, Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(crop, Rect2i(0, 0, CELL, CELL), Vector2i(i * CELL, row * CELL))
		sheet.save_png("%s/%s.png" % [out, key])
		index.append("%s: 길이 %.2f초, %d프레임" % [key, length, frames])
	var f := FileAccess.open(out + "/index.txt", FileAccess.WRITE)
	f.store_string("\n".join(index))
	print("\n".join(index))
	get_tree().quit()


## 0: 옆모습(오른쪽에서), 1: 게임 카메라(남쪽 위 52°)
func _set_camera(view: int) -> void:
	if view == 0:
		_cam.fov = 40 / _zoom
		_cam.position = Vector3(4.2, 1.1, 0.4)
		_cam.look_at(Vector3(0, 0.9, 0.4))
	else:
		_cam.fov = 32 / _zoom
		var pitch := deg_to_rad(52.0)
		_cam.position = Vector3(0, sin(pitch) * 7.0, cos(pitch) * 7.0)
		_cam.look_at(Vector3(0, 0.7, 0.2))


func _pose(anim: AnimationPlayer, name: String, tool: int, t: float) -> void:
	if name in ["idle", "walk", "run"]:
		_player.debug_carry(tool)
		anim.play(name)
		anim.seek(t, true)
		anim.pause()
		return
	# 도구 동작은 ToolRig(도구 길 + IK), 줍기는 모델 동작
	_player.debug_action(StringName(name), tool, t)
