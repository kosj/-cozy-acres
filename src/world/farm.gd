extends Location
## 농장. 밭, 집(잠자기), 출하 상자, 연못이 있고 남쪽 길로 마을에 간다.
## 하루가 끝날 때 World 가 settle_shipping() 과 advance_night() 를 부른다.

## 연못 중심과 반지름(m). 이 안의 칸은 물을 뜰 수 있다.
const POND_CENTER := Vector3(-6.0, 0.0, 7.0)
const POND_RADIUS := 2.4
## 농장 둘레 나무. 위치마다 크기와 방향을 조금씩 달리하고 바람에 흔들리게 한다.
const TREE := preload("res://assets/models/trees/tree_oak.glb")
const SIGNPOST := preload("res://assets/models/props/prop_signpost.glb")
## 표지판 글씨: 손으로 쓴 간판 느낌(UI 손글씨와 같은 글꼴).
const FONT := preload("res://assets/fonts/Gaegu-Bold.ttf")
const TREE_SPOTS := [
	Vector3(-12, 0, 2), Vector3(-13, 0, -6), Vector3(19, 0, -3), Vector3(18, 0, 14),
	Vector3(4, 0, 16), Vector3(-10, 0, 14), Vector3(21, 0, 6), Vector3(-15, 0, 9),
	Vector3(12, 0, 20), Vector3(15, 0, 23), Vector3(4, 0, 23), Vector3(-4, 0, 19),
]

@onready var _player: Player = $Player
@onready var _grid: FarmGrid = $FarmGrid
@onready var _bin: Node = $Props/ShippingBin
@onready var _cursor: MeshInstance3D = $TileCursor


func _build() -> void:
	_player.grid = _grid
	_register_pond()
	_place_fences()
	_spawn_trees()
	_place_town_sign()
	_player.target_changed.connect(_on_target_changed)
	_on_target_changed(_player.target_cell)
	EventBus.request_sleep.connect(_on_request_sleep)
	Quality.benchmark()


func _on_target_changed(cell: Vector2i) -> void:
	_cursor.position = Player.cell_center(cell) + Vector3(0.0, 0.06, 0.0)


# ---------------------------------------------------------------- 하루 흐름

## 집 문에서 "잠자기"를 고르면 이 시그널이 온다.
func _on_request_sleep() -> void:
	if World.auto_continue:
		GameClock.end_day(false)
		return
	EventBus.toast.emit("")  # 남은 알림 지우기
	var dialog := get_tree().get_first_node_in_group(&"dialogs")
	if dialog and dialog.has_method("confirm"):
		var ok: bool = await dialog.confirm(tr("오늘은 이만 잘까요?"), tr("잠자기"), tr("더 있기"))
		if ok:
			GameClock.end_day(false)
	else:
		GameClock.end_day(false)


## 출하 상자를 비우고 판매 내역을 돌려준다. 돈은 World 가 더한다.
func settle_shipping() -> Dictionary:
	return _bin.settle()


## 밤사이: 작물이 자라고(계절이 바뀌었으면 시들고), 비 오는 아침이면 밭이 다 젖는다.
func advance_night(raining: bool) -> void:
	_grid.advance_day()
	if raining:
		_grid.water_all()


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
	spawn_prop($Props, scene, pos, yaw_deg, Vector3(1.0, 0.9, 0.2))


## 남쪽 길가 표지판: 마을로 가는 길임을 알린다.
func _place_town_sign() -> void:
	spawn_prop($Props, SIGNPOST, Vector3(7.0, 0.0, 19.0), 0.0, Vector3(0.4, 1.8, 0.4))
	var label := Label3D.new()
	label.text = tr("마을 가는 길")
	label.font = FONT
	label.font_size = 64
	label.pixel_size = 0.4 / 64.0
	label.position = Vector3(7.0, 2.05, 19.25)
	label.modulate = Color(0.98, 0.94, 0.84)
	label.outline_modulate = Color(0.28, 0.18, 0.12)
	label.outline_size = 14
	label.shaded = true
	label.rotation_degrees.x = -35.0
	$Props.add_child(label)


func _spawn_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for p: Vector3 in TREE_SPOTS:
		spawn_tree($Props, TREE, p, rng)
