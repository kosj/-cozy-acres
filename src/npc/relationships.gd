extends Node
## 마을 사람과의 호감도. 수치는 Balance.data (하트 1칸 250점, 대화 +20, 선물 하루 1번·주 2번 등).
##   - 하루 첫 대화에 점수가 오른다.
##   - 선물은 하루 1번, 한 주(7일)에 2번까지. 반응(아주 좋아함/좋아함/보통/싫어함)에 따라 점수가 다르다.
##   - 한 주에 선물을 꽉 채우면 다음 주 첫날 조금 더 오른다.
##   - 만난 사람과 하루 동안 말을 안 하면 조금씩 준다(10하트가 되면 더는 줄지 않는다).
## 저장 대상.

signal changed(npc_id: StringName, points: int)

var save_key := "relationships"
var points: Dictionary = {}  # StringName -> int
var met: Dictionary = {}  # StringName -> true
var talked_today: Dictionary = {}
var gifted_today: Dictionary = {}
var _week_gifts: Dictionary = {}  # StringName -> 이번 주에 준 선물 수
var _week := -1

## data/npcs 의 NpcData, id 순.
var npcs: Dictionary = {}


func _ready() -> void:
	add_to_group(&"saveable")
	for f in ResourceLoader.list_directory("res://data/npcs"):
		var file_name := f.trim_suffix(".remap")
		if file_name.ends_with(".tres"):
			var data := load("res://data/npcs".path_join(file_name)) as NpcData
			if data:
				npcs[data.id] = data
	EventBus.day_ended.connect(func(_d: int) -> void: _end_of_day())
	EventBus.day_started.connect(func(_d: int) -> void: _start_of_day())


func npc(id: StringName) -> NpcData:
	return npcs.get(id)


func points_of(id: StringName) -> int:
	return points.get(id, 0)


func hearts(id: StringName) -> int:
	return mini(points_of(id) / Balance.data.points_per_heart, Balance.data.max_hearts)


## 하트 칸 단위 실수 값(칸 일부 채움 표시용).
func hearts_f(id: StringName) -> float:
	return minf(float(points_of(id)) / Balance.data.points_per_heart, Balance.data.max_hearts)


func has_met(id: StringName) -> bool:
	return met.has(id)


func gifts_this_week(id: StringName) -> int:
	return _week_gifts.get(id, 0)


func can_gift(id: StringName) -> bool:
	return not gifted_today.has(id) and gifts_this_week(id) < Balance.data.gifts_per_week


## 오늘 처음 말을 걸면 호감도가 오른다. 오른 점수를 돌려준다.
func talk(id: StringName) -> int:
	met[id] = true
	if talked_today.has(id):
		return 0
	talked_today[id] = true
	_add(id, Balance.data.talk_points)
	return Balance.data.talk_points


## 선물을 준다. 반응(&"loved" 등)을 돌려준다. 오늘·이번 주에 더 줄 수 없으면 &"" 를 돌려주고 아무 일도 없다.
func gift(id: StringName, item_id: StringName) -> StringName:
	var data := npc(id)
	if data == null or not can_gift(id):
		return &""
	met[id] = true
	gifted_today[id] = true
	_week_gifts[id] = gifts_this_week(id) + 1
	var reaction := data.taste(item_id)
	_add(id, int(Balance.data.gift_points.get(reaction, 0)))
	return reaction


## 부탁을 들어주는 등 다른 일로 호감도를 올린다. 만난 것으로 친다.
func add_points(id: StringName, amount: int) -> void:
	met[id] = true
	_add(id, amount)


## 하루가 끝날 때: 오늘 말을 안 건 사람은 호감도가 조금 준다.
func _end_of_day() -> void:
	var b := Balance.data
	for id: StringName in met:
		if not talked_today.has(id) and hearts(id) < b.decay_stop_hearts:
			_add(id, -b.decay_per_day)


## 하루가 시작될 때: 오늘 기록을 비우고, 주가 바뀌었으면 지난주 선물 보너스를 주고 선물 수를 비운다.
func _start_of_day() -> void:
	talked_today.clear()
	gifted_today.clear()
	var week := GameClock.total_days() / 7
	if week != _week:
		if _week >= 0:
			for id: StringName in _week_gifts:
				if _week_gifts[id] >= Balance.data.gifts_per_week:
					_add(id, Balance.data.full_week_gift_bonus)
		_week_gifts.clear()
		_week = week


func _add(id: StringName, amount: int) -> void:
	var cap := Balance.data.points_per_heart * Balance.data.max_hearts
	points[id] = clampi(points_of(id) + amount, 0, cap)
	changed.emit(id, points[id])


func reset() -> void:
	points.clear()
	met.clear()
	talked_today.clear()
	gifted_today.clear()
	_week_gifts.clear()
	_week = -1


func to_dict() -> Dictionary:
	var out := {}
	for id: StringName in npcs:
		if points.has(id) or met.has(id):
			out[String(id)] = {
				"points": points_of(id), "met": met.has(id),
				"talked": talked_today.has(id), "gifted": gifted_today.has(id),
				"week_gifts": gifts_this_week(id),
			}
	return {"npcs": out, "week": _week}


func from_dict(d: Dictionary) -> void:
	reset()
	_week = int(d.get("week", -1))
	var src: Dictionary = d.get("npcs", {})
	for key: String in src:
		var id := StringName(key)
		var e: Dictionary = src[key]
		points[id] = int(e.get("points", 0))
		if e.get("met", false):
			met[id] = true
		# 저장은 아침에만 하지만, 같은 날 다시 불러와도 두 번 오르지 않게 남겨 둔다.
		if e.get("talked", false):
			talked_today[id] = true
		if e.get("gifted", false):
			gifted_today[id] = true
		if int(e.get("week_gifts", 0)) > 0:
			_week_gifts[id] = int(e["week_gifts"])
