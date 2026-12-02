extends Node3D
## 농장 씬 (M1 그레이박스).
## 땅 갈기 → 심기 → 물 주기 → 잠자기 → 수확 → 출하의 하루 흐름을 묶는다.
## 하루가 끝나는 순서를 여기서 한곳에 정해 둔다: 출하 정산 → 작물 성장 → 기력 회복 → 정산 화면 → 저장 → 아침.

## 시간대별 조명 키: [하루 진행도, 해 색, 해 세기, 환경광 색, 환경광 세기, 하늘 위 색, 하늘 지평선 색]
## 진행도 0.0 = 06:00, 0.3 = 12:00, 0.6 = 18:00, 0.75 = 21:00, 1.0 = 02:00
## 환경광을 해보다 차갑게 두어 그림자 쪽이 푸르게 떨어지도록 한다(따뜻한 빛 + 시원한 그림자).
## Compatibility 렌더러에서는 환경광이 눈으로 보기에 훨씬 세게 들어가서 세기를 0.08~0.10으로 낮게 둔다(화면 캡처로 맞춘 값).
const LIGHT_KEYS := [
	[0.000, Color(1.00, 0.74, 0.54), 0.75, Color(0.66, 0.62, 0.70), 0.10, Color(0.52, 0.62, 0.82), Color(0.98, 0.80, 0.64)],
	[0.120, Color(1.00, 0.93, 0.82), 1.05, Color(0.62, 0.70, 0.86), 0.08, Color(0.36, 0.60, 0.90), Color(0.80, 0.86, 0.90)],
	[0.450, Color(1.00, 0.94, 0.84), 1.05, Color(0.64, 0.70, 0.84), 0.08, Color(0.36, 0.60, 0.90), Color(0.82, 0.86, 0.88)],
	[0.570, Color(1.00, 0.74, 0.50), 0.85, Color(0.66, 0.58, 0.66), 0.10, Color(0.42, 0.48, 0.74), Color(1.00, 0.72, 0.52)],
	[0.615, Color(1.00, 0.58, 0.42), 0.04, Color(0.46, 0.44, 0.62), 0.10, Color(0.22, 0.24, 0.46), Color(0.70, 0.48, 0.46)],
	[0.640, Color(0.60, 0.68, 1.00), 0.22, Color(0.32, 0.38, 0.62), 0.10, Color(0.10, 0.13, 0.28), Color(0.28, 0.30, 0.48)],
	[1.000, Color(0.56, 0.64, 0.98), 0.18, Color(0.26, 0.31, 0.54), 0.09, Color(0.06, 0.08, 0.18), Color(0.20, 0.22, 0.36)],
]
const SUN_AZIMUTH := -35.0
## 연못 중심과 반지름(m). 이 안의 칸은 물을 뜰 수 있다.
const POND_CENTER := Vector3(-6.0, 0.0, 7.0)
const POND_RADIUS := 2.4

## 테스트용: 하루 정산 화면을 기다리지 않고 바로 다음 날로 넘어간다.
@export var auto_continue := false

@onready var _player: Player = $Player
@onready var _grid: FarmGrid = $FarmGrid
@onready var _bin: Node = $Props/ShippingBin
@onready var _wake_point: Marker3D = $WakePoint
@onready var _sun: DirectionalLight3D = $Sun
@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _cursor: MeshInstance3D = $TileCursor

var _sky_mat: ProceduralSkyMaterial


func _ready() -> void:
	_sky_mat = _world_env.environment.sky.sky_material as ProceduralSkyMaterial
	_player.grid = _grid
	_register_pond()
	_place_fences()

	if SaveGame.has_save():
		SaveGame.load_slot()
	_player.global_position = _wake_point.global_position
	GameClock.start_day()

	_player.target_changed.connect(_on_target_changed)
	_on_target_changed(_player.target_cell)
	EventBus.day_ended.connect(_on_day_ended)
	EventBus.request_sleep.connect(_on_request_sleep)
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply_quality())
	_apply_quality()
	Quality.benchmark()

	AudioDirector.play_music("mus_spring_day_a")
	AudioDirector.play_ambience("amb_farm_day")
	_spawn_greybox_trees()


func _process(_delta: float) -> void:
	_update_lighting(GameClock.get_day_fraction())


func _on_target_changed(cell: Vector2i) -> void:
	_cursor.position = Player.cell_center(cell) + Vector3(0.0, 0.06, 0.0)


# ---------------------------------------------------------------- 하루 흐름

## 집 문에서 "잠자기"를 확인하면 HUD가 이 시그널을 보낸다.
func _on_request_sleep() -> void:
	if auto_continue:
		GameClock.end_day(false)
		return
	EventBus.toast.emit("")  # 남은 알림 지우기
	var dialog := get_tree().get_first_node_in_group(&"dialogs")
	if dialog and dialog.has_method("confirm"):
		var ok: bool = await dialog.confirm("오늘은 이만 잘까요?", "잠자기", "더 있기")
		if ok:
			GameClock.end_day(false)
	else:
		GameClock.end_day(false)


func _on_day_ended(_finished_day: int) -> void:
	var sales: Dictionary = _bin.settle()
	PlayerState.add_money(sales["total"])
	_grid.advance_day()
	PlayerState.rest(GameClock.passed_out)
	if not auto_continue:
		EventBus.show_day_summary.emit({
			"date": GameClock.format_date(),
			"lines": sales["lines"],
			"total": sales["total"],
			"passed_out": GameClock.passed_out,
			"money": PlayerState.money,
		})
		await EventBus.day_summary_closed
	_begin_day()


func _begin_day() -> void:
	SaveGame.save()
	_player.global_position = _wake_point.global_position
	_player.velocity = Vector3.ZERO
	GameClock.start_day()


# ---------------------------------------------------------------- 월드 만들기

func _register_pond() -> void:
	var r := ceili(POND_RADIUS)
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			var cell := Vector2i(floori(POND_CENTER.x) + x, floori(POND_CENTER.z) + z)
			if Player.cell_center(cell).distance_to(POND_CENTER) <= POND_RADIUS + 0.4:
				_grid.water_cells[cell] = true


## 밭 북쪽과 서쪽에 울타리를 치고, 집과 연못 쪽으로 드나들 틈을 남긴다.
func _place_fences() -> void:
	var fence: PackedScene = load("res://assets/models/props/prop_fence_wood_a.glb")
	var area := _grid.area
	for x in range(area.position.x, area.end.x):
		if x in [2, 3]:
			continue  # 집에서 내려오는 입구
		_spawn_fence(fence, Vector3(x + 0.5, 0.0, area.position.y - 0.1), 0.0)
	for z in range(area.position.y, area.end.y):
		if z in [6, 7]:
			continue  # 연못 쪽 입구
		_spawn_fence(fence, Vector3(area.position.x - 0.1, 0.0, z + 0.5), 90.0)


func _spawn_fence(scene: PackedScene, pos: Vector3, yaw_deg: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 0.9, 0.2)
	shape.shape = box
	shape.position.y = 0.45
	body.add_child(shape)
	body.add_child(scene.instantiate())
	$Props.add_child(body)


func _apply_quality() -> void:
	_sun.directional_shadow_max_distance = Quality.value("shadow_distance")


func _update_lighting(f: float) -> void:
	var i := 0
	while i < LIGHT_KEYS.size() - 2 and f > LIGHT_KEYS[i + 1][0]:
		i += 1
	var a: Array = LIGHT_KEYS[i]
	var b: Array = LIGHT_KEYS[i + 1]
	var t := clampf(inverse_lerp(a[0], b[0], f), 0.0, 1.0)
	_sun.light_color = (a[1] as Color).lerp(b[1], t)
	_sun.light_energy = lerpf(a[2], b[2], t)
	var env := _world_env.environment
	env.ambient_light_color = (a[3] as Color).lerp(b[3], t)
	env.ambient_light_energy = lerpf(a[4], b[4], t)
	if _sky_mat:
		_sky_mat.sky_top_color = (a[5] as Color).lerp(b[5], t)
		_sky_mat.sky_horizon_color = (a[6] as Color).lerp(b[6], t)
		_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color

	# 해가 지는 순간(진행도 0.62)은 조명 세기가 거의 0이라 방향을 바꿔도 그림자가 튀지 않는다.
	var day_t := clampf(f / 0.62, 0.0, 1.0)
	var elevation := 18.0 + sin(day_t * PI) * 42.0 if f < 0.62 else 40.0
	var azimuth := SUN_AZIMUTH + lerpf(-60.0, 60.0, day_t) if f < 0.62 else SUN_AZIMUTH + 150.0
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)


## 그레이박스용 나무. 실제 에셋이 들어오면 지운다.
func _spawn_greybox_trees() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.45, 0.32, 0.22)
	trunk_mat.roughness = 1.0
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.36, 0.58, 0.3)
	leaf_mat.roughness = 1.0
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.26
	trunk.height = 1.6
	trunk.material = trunk_mat
	var canopy := SphereMesh.new()
	canopy.radius = 1.3
	canopy.height = 2.2
	canopy.material = leaf_mat
	for p: Vector3 in [Vector3(-12, 0, 2), Vector3(-13, 0, -6), Vector3(19, 0, -3), Vector3(18, 0, 14), Vector3(4, 0, 16), Vector3(-10, 0, 14)]:
		var body := StaticBody3D.new()
		body.position = p
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3
		cyl.height = 2.0
		shape.shape = cyl
		shape.position.y = 1.0
		body.add_child(shape)
		var t := MeshInstance3D.new()
		t.mesh = trunk
		t.position.y = 0.8
		body.add_child(t)
		var c := MeshInstance3D.new()
		c.mesh = canopy
		c.position.y = 2.5
		body.add_child(c)
		$Props.add_child(body)
