class_name Location
extends Node3D
## 야외 장소(농장·마을)의 공통 부분.
##   - 땅 셰이더에 흙길·돌 포장 광장 모양을 넘긴다.
##   - 둘레에 보이지 않는 벽을 세워 맵 밖으로 나가지 못하게 한다.
##   - 장소에 맞는 음악과 날씨에 맞는 배경 소리를 튼다.
##   - 마지막에 World.enter() 로 들어왔다고 알린다(출발점에 서기, 새 하루 시작).
## 이어받는 씬은 _build() 를 채운다.

@export var location_id: StringName = &"farm"
## 낮 배경음 id. "season" 이면 계절 곡(mus_spring·summer·fall·winter). 저녁(17시~)·밤(20시~)은 어디서나 저녁·밤 곡.
@export var music := "season"
const SEASON_MUSIC := ["mus_spring", "mus_summer", "mus_fall", "mus_winter"]
@export var ambience := "amb_farm_day"
## 아침(5~9시)·저녁(17~20시)·밤(20시~) 환경음. 비면 낮 환경음을 그대로 쓴다.
@export var ambience_morning := ""
@export var ambience_evening := "amb_farm_evening"
@export var ambience_night := "amb_farm_night"
## 걸어 다닐 수 있는 범위 (x, z, 너비, 깊이).
@export var bounds := Rect2(-20, -15, 46, 42)
## 흙길 선분 (ax, az, bx, bz). 최대 12개.
@export var paths: Array[Vector4] = []
## 돌 포장 원 (x, z, 반지름, 0). 최대 4개.
@export var plazas: Array[Vector4] = []


func _ready() -> void:
	_build()
	BuildingLook.apply_all(self)
	_spawn_forage()
	Forage.changed.connect(_spawn_forage)
	_apply_ground()
	_make_bounds()
	# 지금 할 일이 있는 곳까지 땅 위 화살표로 길을 보여 준다.
	add_child(PathGuide.new())
	# 처음 보일 그림의 셰이더를 화면이 밝아지는 동안 미리 그려 둔다(웹·휴대폰에서 "처음"마다 멈추지 않게).
	add_child(Warmup.new())
	World.weather_changed.connect(func(_w: StringName) -> void: _play_audio())
	EventBus.time_changed.connect(func(_m: int) -> void: _play_audio())
	_play_audio()
	World.enter(self, location_id)


## 오늘 이 장소에 놓인 채집물(Forage)을 세운다. 날이 바뀌거나 주우면 다시 맞춘다.
func _spawn_forage() -> void:
	var holder := get_node_or_null("Forage")
	if holder == null:
		holder = Node3D.new()
		holder.name = "Forage"
		add_child(holder)
	var want: Dictionary = Forage.items_at(location_id)
	for c in holder.get_children():
		var spot := c as ForageSpot
		if spot == null or spot.is_queued_for_deletion():
			continue
		if want.get(spot.index, &"") != spot.item_id:
			spot.queue_free()
		else:
			want.erase(spot.index)
	for i: int in want:
		holder.add_child(ForageSpot.new().setup(location_id, i, want[i]))


## 이어받는 씬이 월드를 만든다.
func _build() -> void:
	pass


func _apply_ground() -> void:
	var mesh := get_node_or_null("Ground/Mesh") as MeshInstance3D
	if mesh:
		# 주인공 초롱 빛은 땅을 비추지 않는다(대신 빛 웅덩이 그림, PlayerLantern).
		mesh.layers = PlayerLantern.GROUND_LAYER
	if mesh == null:
		return
	var mat := mesh.mesh.surface_get_material(0) as ShaderMaterial
	if mat == null:
		return
	var segs := PackedVector4Array()
	segs.resize(12)
	for i in mini(paths.size(), 12):
		segs[i] = paths[i]
	var circles := PackedVector4Array()
	circles.resize(4)
	for i in mini(plazas.size(), 4):
		circles[i] = plazas[i]
	mat.set_shader_parameter("detail", 1.0 if Quality.value("ground_detail") else 0.0)
	if not EventBus.quality_changed.is_connected(_on_quality):
		EventBus.quality_changed.connect(_on_quality)
	mat.set_shader_parameter("path_segs", segs)
	mat.set_shader_parameter("path_count", mini(paths.size(), 12))
	mat.set_shader_parameter("plazas", circles)
	mat.set_shader_parameter("plaza_count", mini(plazas.size(), 4))
	mat.set_shader_parameter("walk_rect", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))


func _on_quality(_preset: int) -> void:
	_apply_ground()


func _make_bounds() -> void:
	var r := bounds
	var walls := [
		[Vector3(r.get_center().x, 1.0, r.position.y), Vector3(r.size.x + 2.0, 2.0, 1.0)],
		[Vector3(r.get_center().x, 1.0, r.end.y), Vector3(r.size.x + 2.0, 2.0, 1.0)],
		[Vector3(r.position.x, 1.0, r.get_center().y), Vector3(1.0, 2.0, r.size.y + 2.0)],
		[Vector3(r.end.x, 1.0, r.get_center().y), Vector3(1.0, 2.0, r.size.y + 2.0)],
	]
	for w: Array in walls:
		var body := StaticBody3D.new()
		body.name = "Bound"
		body.position = w[0]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		shape.shape = box
		body.add_child(shape)
		add_child(body)


func _play_audio() -> void:
	AudioDirector.play_music(music_at(GameClock.minutes))
	AudioDirector.play_ambience("amb_rain" if World.is_raining() else ambience_at(GameClock.minutes))


## 그 시각의 배경음 id. 같은 id 면 AudioDirector 가 다시 틀지 않는다.
func music_at(minutes: int) -> String:
	var h := (minutes / 60) % 24
	if h >= 20 or h < 5:
		return "mus_night"
	if h >= 17:
		return "mus_evening"
	if music == "season":
		return SEASON_MUSIC[int(GameClock.season)]
	return music


## 그 시각의 환경음 id. 같은 id 면 AudioDirector 가 다시 틀지 않으므로 10분마다 불러도 된다.
func ambience_at(minutes: int) -> String:
	var h := (minutes / 60) % 24
	if h >= 20 or h < 5:
		return ambience_night if not ambience_night.is_empty() else ambience
	if h >= 17:
		return ambience_evening if not ambience_evening.is_empty() else ambience
	if h < 9 and not ambience_morning.is_empty():
		return ambience_morning
	return ambience


## 바람에 흔들리는 나무 한 그루(충돌 기둥 포함)를 parent 아래 세운다.
func spawn_tree(parent: Node, scene: PackedScene, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.45
	cyl.height = 2.0
	shape.shape = cyl
	shape.position.y = 1.0
	body.add_child(shape)
	var tree := scene.instantiate() as Node3D
	tree.rotation.y = rng.randf() * TAU
	tree.scale = Vector3.ONE * rng.randf_range(0.85, 1.15)
	WindMaterial.apply(tree, 0.08, 4.2, 0.9, true)
	body.add_child(tree)
	parent.add_child(body)


## 모델 하나를 상자 충돌과 함께 세운다. yaw 는 도(degree).
func spawn_prop(parent: Node, scene: PackedScene, pos: Vector3, yaw: float, box: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = yaw
	if box != Vector3.ZERO:
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = box
		shape.shape = b
		shape.position.y = box.y * 0.5
		body.add_child(shape)
	if scene:
		body.add_child(scene.instantiate())
	parent.add_child(body)
	return body
