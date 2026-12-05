extends Node
## 하루 길이 점검: 보통 플레이어가 하루에 하는 일(밭일 + 채집 + 마을 다녀오기: 게시판·장보기·주민 넷과 이야기·채집)에
## 실제 지도에서 걷는 시간(길 안내와 같은 길찾기, 걷는 빠르기 3.2m/s)을 더해 현실 몇 초인지 재고, 하루 길이와 견준다.
##   godot --headless --path . res://tests/balance/day_budget.tscn
## 밭일 시간은 FarmSim 보통 봇의 계절 평균(장보기 덧붙임 시간은 빼고 여기서 따로 센다).
## 창(대화·가게·게시판)이 열려 있으면 시계가 멈추므로 그 시간은 하루에서 빠지지 않는다.
## 하루 길이 설정(GameClock.DAY_LENGTHS)마다 하루의 몇 %를 쓰는지 보여 준다.
## 마지막 줄: DAY_BUDGET farm_s=… town_s=… long=… normal=… short=… (마을까지 다녀오는 날, 사람 빠르기로 하루의 몫)

## 하는 일마다 서서 쓰는 시간(초): 대화 한 번(세 줄쯤), 장보기, 게시판 읽기, 채집 줍기, 출하 상자, 장소 이동(어두워졌다 밝아짐)
const TALK := 14.0
const SHOP := 30.0
const BOARD := 8.0
const PICK := 2.0
const SHIP := 6.0
const TRAVEL := 1.5
const SPEED := 3.2
## 사람은 봇보다 느리다(둘러보기, 망설임, 잘못 간 길). 대략 1.5배로 본다.
const HUMAN := 1.5
## 주민이 낮에 주로 있는 자리(마을 Markers)
const NPC_SPOTS := [&"StoreCounter", &"Woodpile", &"PaintSpot", &"FountainSouth"]

var _guide: PathGuide


func _ready() -> void:
	Locale.set_language("ko", false)
	World.auto_continue = true
	var farm_walk := await _farm_walk()
	var town_walk := await _town_walk()
	var chores := _chores()
	var farm_day: float = chores + farm_walk["forage"] + SHIP
	var town_walk_s: float = town_walk["total"] - town_walk["standing"]
	var town_day: float = farm_day + farm_walk["to_exit"] + farm_walk["back_home"] + town_walk_s + TRAVEL * 2.0
	print("밭일(보통 봇, 농사 계절 평균) %.0f초, 농장 채집 3곳 %.0f초" % [chores, farm_walk["forage"]])
	print("밭 → 마을 길목 %.0f초, 마을 → 집 문 %.0f초" % [farm_walk["to_exit"], farm_walk["back_home"]])
	print("마을: 게시판·가게·주민 넷·채집 넷 돌기 %.0f초(그중 창이 열려 시간이 멈추는 대화·장보기 %.0f초는 하루에서 빠지지 않음)" % [town_walk["total"], town_walk["standing"]])
	print("하루에서 쓰는 시간: 농장만 %.0f초, 마을까지 %.0f초 (사람은 봇보다 1.5배쯤 느리다고 보면 %.0f초·%.0f초)" % [farm_day, town_day, farm_day * HUMAN, town_day * HUMAN])
	var line := "DAY_BUDGET farm_s=%.0f town_s=%.0f" % [farm_day, town_day]
	for key: String in GameClock.DAY_LENGTHS:
		var day_s := GameClock.day_minutes(key) * 60.0
		print("  하루 %s(%.0f분): 농장만 %d%%, 마을까지 %d%% (사람 %d%%·%d%%)" % [key, day_s / 60.0, roundi(farm_day / day_s * 100.0), roundi(town_day / day_s * 100.0),
			roundi(farm_day * HUMAN / day_s * 100.0), roundi(town_day * HUMAN / day_s * 100.0)])
		line += " %s=%.2f" % [key, town_day * HUMAN / day_s]
	print(line)
	get_tree().quit(0)


## 밭일: FarmSim 보통 봇의 봄·여름·가을 하루 평균(장보는 날 덧붙임은 뺀다)
func _chores() -> float:
	var total := 0.0
	var n := 0
	var money: int = Balance.data.start_money
	var normal: Dictionary = FarmSim.strategies()[1]
	for s in [GameClock.Season.SPRING, GameClock.Season.SUMMER, GameClock.Season.FALL]:
		var sim := FarmSim.from_ours_season(s, money, s == GameClock.Season.SPRING)
		var log := sim.run(normal, 7 + s)
		for r: Dictionary in log:
			total += float(r["seconds_used"]) - (sim.overhead_seconds["shop"] if int(r["choices"]) >= 0 else 0.0)
			n += 1
		money = log[-1]["money_end"]
	return total / maxf(n, 1.0)


func _farm_walk() -> Dictionary:
	var farm := await _load(&"farm")
	var field := Vector3(8.0, 0.0, 6.0)
	var exit := (farm.get_node("ToTown") as Node3D).global_position
	var home := (farm.get_node("Spawns/wake") as Node3D).global_position
	var from_town := (farm.get_node("Spawns/from_town") as Node3D).global_position
	var forage := _tour_avg(field, Forage.SPOTS[&"farm"], Forage.PER_DAY[&"farm"]) + PICK * Forage.PER_DAY[&"farm"]
	var out := {"forage": forage, "to_exit": _walk(field, exit), "back_home": _walk(from_town, home)}
	farm.queue_free()
	await get_tree().process_frame
	return out


func _town_walk() -> Dictionary:
	var town := await _load(&"town")
	var markers := town.get_node("Markers")
	var at := (town.get_node("Spawns/from_farm") as Node3D).global_position
	var walk := 0.0
	var stops: Array[Vector3] = [(markers.get_node("NoticeBoard") as Node3D).global_position]
	for id in NPC_SPOTS:
		stops.append((markers.get_node(String(id)) as Node3D).global_position)
	for p in stops:
		walk += _walk(at, p)
		at = p
	var forage := _tour_avg(at, Forage.SPOTS[&"town"], Forage.PER_DAY[&"town"])
	walk += forage
	var gate := (markers.get_node("TownGate") as Node3D).global_position
	walk += _walk(at, gate) * 0.5 + 6.0  # 채집 마지막 자리에서 길목까지(대략 반쯤 걸음)
	var standing := BOARD + SHOP + TALK * NPC_SPOTS.size() + PICK * Forage.PER_DAY[&"town"]
	town.queue_free()
	await get_tree().process_frame
	return {"walk": walk, "total": walk + standing, "standing": BOARD + SHOP + TALK * NPC_SPOTS.size()}


func _load(id: StringName) -> Node3D:
	var scene := load(World.LOCATIONS[id]) as PackedScene
	var loc := scene.instantiate() as Node3D
	add_child(loc)
	_guide = loc.get_node("PathGuide") as PathGuide
	while not _guide.get("_ready_grid"):
		await get_tree().physics_frame
	return loc


## 실제 길로 걸어서 걸리는 초
func _walk(a: Vector3, b: Vector3) -> float:
	var pts := _guide._find_path(a, b)
	var d := 0.0
	for i in range(1, pts.size()):
		d += pts[i - 1].distance_to(pts[i])
	if pts.size() < 2:
		d = a.distance_to(b) * 1.3
	return d / SPEED


## 채집 자리 n곳을 가까운 순으로 돌고 처음 자리로 돌아오는 시간, 여러 날 평균
func _tour_avg(start: Vector3, spots: Array, n: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var total := 0.0
	for day in 12:
		var pick: Array[Vector3] = []
		var order := range(spots.size())
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = order[i]
			order[i] = order[j]
			order[j] = t
		for k in n:
			var v: Vector2 = spots[order[k]]
			pick.append(Vector3(v.x, 0.0, v.y))
		var at := start
		while not pick.is_empty():
			pick.sort_custom(func(a: Vector3, b: Vector3) -> bool: return at.distance_to(a) < at.distance_to(b))
			var next: Vector3 = pick.pop_front()
			total += _walk(at, next)
			at = next
		total += _walk(at, start)
	return total / 12.0
