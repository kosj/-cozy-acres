extends Node
## 채집: 계절마다 두 가지 채집물(산나물·열매·버섯 등)이 아침마다 농장·마을 풀밭 몇 곳에 새로 놓인다. 가까이 가서 "줍기".
## 자리는 tests/forage_spots.gd 가 장소마다 걸을 수 있는 빈 풀밭에서 서로 멀리 떨어지게 뽑은 것이다.
## 같은 날에는 같은 자리·같은 물건(날짜로 난수 씨앗을 정한다). 주운 것은 그날 다시 나오지 않는다.
## 저장 대상: 오늘 남은 것, 지금까지 주운 종류(농장 일지 채집 도감).

signal changed

const ITEMS := {
	GameClock.Season.SPRING: [&"wild_chive", &"dandelion"],
	GameClock.Season.SUMMER: [&"wild_raspberry", &"mulberry"],
	GameClock.Season.FALL: [&"chestnut", &"shiitake"],
	GameClock.Season.WINTER: [&"winter_berry", &"pinecone"],
}
const SPOTS := {
	&"farm": [Vector2(2.8, -12.2), Vector2(21.8, 23.8), Vector2(-15.2, 20.8), Vector2(21.8, 0.8), Vector2(-15.2, -1.2),
		Vector2(3.8, 17.8), Vector2(-1.2, 3.8), Vector2(15.8, -11.2), Vector2(14.8, 13.8), Vector2(-11.2, 9.8),
		Vector2(9.8, -1.2), Vector2(-12.2, -12.2), Vector2(-5.2, 23.8), Vector2(11.8, 22.8)],
	&"town": [Vector2(-4.2, -13.2), Vector2(19.8, 9.8), Vector2(-19.2, 11.8), Vector2(19.8, -19.2), Vector2(1.8, 11.8),
		Vector2(-19.2, -20.2), Vector2(-17.2, -4.2), Vector2(9.8, -1.2), Vector2(6.8, -20.2), Vector2(-9.2, 4.8),
		Vector2(19.8, -7.2), Vector2(-9.2, -22.2), Vector2(12.8, -13.2), Vector2(10.8, 11.8)],
}
## 하루에 놓이는 개수
const PER_DAY := {&"farm": 3, &"town": 4}

var save_key := "forage"
## 장소 → {자리 번호(문자열): 물건 id}
var today: Dictionary = {}
## 물건 id → 지금까지 주운 개수
var found: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: on_new_day())


func reset() -> void:
	today.clear()
	found.clear()
	changed.emit()


## 모든 계절의 채집물(일지 도감 순서).
static func all_items() -> Array[StringName]:
	var out: Array[StringName] = []
	for s in 4:
		for id: StringName in ITEMS[s]:
			out.append(id)
	return out


## 새 아침: 어제 남은 것은 치우고 오늘 것을 놓는다.
func on_new_day() -> void:
	today.clear()
	_rng.seed = hash("forage:%d" % GameClock.total_days())
	var pool: Array = ITEMS.get(GameClock.season, [])
	for loc: StringName in SPOTS:
		var spots: Array = SPOTS[loc]
		var order := range(spots.size())
		# 섞기(직접: 같은 씨앗이면 늘 같은 순서)
		for i in range(order.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var t: int = order[i]
			order[i] = order[j]
			order[j] = t
		var placed := {}
		# 하늘과 10하트(숲 지도)면 장소마다 둘씩 더
		var count := int(PER_DAY.get(loc, 3)) + (2 if Relationships.has_perk(&"forage_plus") else 0)
		for k in mini(count, order.size()):
			placed[str(order[k])] = pool[_rng.randi() % pool.size()]
		today[loc] = placed
	changed.emit()


## 이 장소에 지금 놓인 것: {자리 번호(int): 물건 id}
## 그 계절 채집물 id 목록(강아지가 물어 오는 것 등)
func items_of(season: int) -> Array:
	return (ITEMS.get(season, []) as Array).duplicate()


func items_at(loc: StringName) -> Dictionary:
	var out := {}
	var placed: Dictionary = today.get(loc, {})
	for k: String in placed:
		out[int(k)] = placed[k]
	return out


func spot_position(loc: StringName, index: int) -> Vector3:
	var p: Vector2 = SPOTS[loc][index]
	return Vector3(p.x, 0.0, p.y)


## 줍기: 가방에 넣고 자리에서 뺀다. 넣었으면 물건 id, 못 넣었으면 &"".
func pick(loc: StringName, index: int) -> StringName:
	var placed: Dictionary = today.get(loc, {})
	var key := str(index)
	if not placed.has(key):
		return &""
	var id: StringName = placed[key]
	if Inventory.add_item(id, 1) > 0:
		EventBus.toast.emit(tr("가방이 가득 찼어요"))
		return &""
	placed.erase(key)
	found[id] = int(found.get(id, 0)) + 1
	EventBus.toast.emit(tr("%s을(를) 주웠어요") % tr(ItemDB.item(id).display_name))
	AudioDirector.play_sfx("sfx_item_pickup")
	changed.emit()
	Journal.check()
	return id


func to_dict() -> Dictionary:
	var f := {}
	for id: StringName in found:
		f[String(id)] = found[id]
	var t := {}
	for loc: StringName in today:
		var placed: Dictionary = today[loc]
		var p := {}
		for k: String in placed:
			p[k] = String(placed[k])
		t[String(loc)] = p
	return {"today": t, "found": f}


func from_dict(d: Dictionary) -> void:
	reset()
	var f: Dictionary = d.get("found", {})
	for id: String in f:
		found[StringName(id)] = int(f[id])
	var t: Dictionary = d.get("today", {})
	for loc: String in t:
		var p := {}
		var src: Dictionary = t[loc]
		for k: String in src:
			p[k] = StringName(src[k])
		today[StringName(loc)] = p
	changed.emit()
