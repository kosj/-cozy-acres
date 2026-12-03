extends Node
## 재현 검사: 시뮬레이터(FarmSim)가 실제 게임 규칙과 같은 결과를 내는지 본다.
##   godot --headless --path . res://tests/balance/fidelity_test.tscn
## 같은 장보기 계획을 (1) 시뮬레이터와 (2) 실제 농장 씬의 플레이어 동작(괭이질·심기·물주기·수확·출하·상점 구매)으로
## 9일 동안 돌려, 날마다 아침 돈과 하루 쓴 기력이 같은지 비교한다.
## 실제 게임 쪽 규칙(기력 비용, 출하 정산, 성장)이 바뀌었는데 시뮬레이터가 그대로면 여기서 걸린다.
## 동작 애니메이션은 Engine.time_scale 로 빨리 돌린다.

const DAYS := 9
## 1일: 처음 받은 순무 씨앗 15개를 심는다. 5일: 순무를 거둬 출하하고, 가진 돈으로 순무 18개 + 마늘 3개를 산다.
const PLAN := {5: {&"turnip": 18, &"garlic": 3}}
const ROWS := [2, 4, 6]  # 심을 줄(z). 사이 줄에 서서 오른쪽 칸을 본다.

var _failures: Array[String] = []
var _farm: Node3D
var _player: Player
var _grid: FarmGrid
var _bin: Node


func _ready() -> void:
	# 원문(한국어) 글과 비교하므로 기기 언어와 상관없이 한국어로 돌린다.
	Locale.set_language("ko", false)
	_delete_save()
	Inventory.reset()
	PlayerState.reset()
	Relationships.reset()
	# 농장 일지 보상은 곡선 시뮬레이터에 없으므로 끄고 비교한다(덤으로 받는 돈).
	Journal.rewards_enabled = false
	World.auto_continue = true
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	Platform.is_touch = true
	Engine.time_scale = 8.0

	_farm = load("res://scenes/farm.tscn").instantiate()
	add_child(_farm)
	await _frames(5)
	_player = _farm.get_node("Player")
	_grid = _farm.get_node("FarmGrid")
	_bin = _farm.get_node("Props/ShippingBin")
	_grid.from_dict({"cells": {}, "debris": {}})
	_grid.weeds_per_night = 0
	PlayerState.energy = PlayerState.max_energy

	# 시뮬레이터: 같은 계획, 기력 제한 없음(계획이 기력 안에 들어오게 짰다), 늘 맑음.
	var sim := FarmSim.from_ours()
	sim.rules["fixed_weather"] = {}
	sim.rules["rain_chance"] = 0.0
	var expected := sim.run({"name": "plan", "energy_use": 1.0, "reinvest": 1.0, "policy": "best", "shop_every": 1,
		"skip_water_every": 0, "season_aware": false, "plan": PLAN})

	for day in range(1, DAYS + 1):
		var morning_money := PlayerState.money
		var e0 := PlayerState.energy
		await _harvest_all()
		_ship_all()
		_buy(PLAN.get(day, {}))
		await _plant_all()
		await _water_all()
		var used := e0 - PlayerState.energy
		var exp: Dictionary = expected[day - 1]
		var sim_morning: int = exp["money"] + exp["spent_today"]
		_expect(morning_money == sim_morning, "%d일 아침 돈 %d G (시뮬레이터 %d G)" % [day, morning_money, sim_morning])
		_expect(used == exp["energy_used"], "%d일 쓴 기력 %d (시뮬레이터 %d)" % [day, used, exp["energy_used"]])
		_expect(_planted() == exp["planted"], "%d일 밭에 있는 작물 %d칸 (시뮬레이터 %d칸)" % [day, _planted(), exp["planted"]])
		GameClock.end_day()
		await _frames(3)

	Engine.time_scale = 1.0
	_delete_save()
	if _failures.is_empty():
		print("재현 검사 통과")
	else:
		print("재현 검사 실패: %d건" % _failures.size())
	get_tree().quit(0 if _failures.is_empty() else 1)


# ---------------------------------------------------------------- 실제 동작

func _cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in ROWS:
		for x in range(2, _grid.area.end.x):
			out.append(Vector2i(x, z))
	return out


func _planted() -> int:
	var n := 0
	for c in _cells():
		if _grid.has_crop(c):
			n += 1
	return n


func _harvest_all() -> void:
	for c in _cells():
		if _grid.harvestable(c):
			_stand_left_of(c)
			_player.interact()
			await _idle()


func _ship_all() -> void:
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.kind == ItemData.Kind.PRODUCE:
			Inventory.selected = i
			_bin.interact(_player)


## 상점과 같은 길(돈 확인 → 돈 빼기 → 가방에 넣기)로 산다.
func _buy(order: Dictionary) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	for id: StringName in order:
		var item := ItemDB.item(StringName("%s_seeds" % id))
		dialogs.call("_buy", item, int(order[id]), func() -> void: pass)


func _plant_all() -> void:
	for c in _cells():
		var seed_slot := _first_seed_slot()
		if seed_slot < 0:
			return
		if _grid.has_crop(c):
			continue
		_stand_left_of(c)
		if not _grid.is_tilled(c):
			Inventory.select(0)  # 괭이
			_player.use_tool()
			await _idle()
		Inventory.selected = seed_slot
		_player.use_tool()
		await _idle()


func _water_all() -> void:
	Inventory.select(1)  # 물뿌리개
	for c in _cells():
		if not _grid.can_water(c) or not _grid.has_crop(c):
			continue
		if PlayerState.water <= 0:
			PlayerState.refill_water()  # 연못까지 걸어가는 대신(물 채우기는 기력이 들지 않는다)
		_stand_left_of(c)
		_player.use_tool()
		await _idle()


func _first_seed_slot() -> int:
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.kind == ItemData.Kind.SEED:
			return i
	return -1


func _stand_left_of(cell: Vector2i) -> void:
	_player.global_position = Player.cell_center(cell - Vector2i(1, 0))
	_player.velocity = Vector3.ZERO
	_player.facing = Vector3.RIGHT
	_player._update_facing_cell(true)
	_player._update_target()


# ---------------------------------------------------------------- 도우미

func _idle() -> void:
	await _frames(2)
	while _player.is_busy():
		await get_tree().process_frame
	await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _delete_save() -> void:
	var path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
