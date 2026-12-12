extends Node
## 마을 사람과의 호감도. 수치는 Balance.data (하트 1칸 250점, 대화 +20, 선물 하루 1번·주 2번 등).
##   - 하루 첫 대화에 점수가 오른다.
##   - 선물은 하루 1번, 한 주(7일)에 2번까지. 반응(아주 좋아함/좋아함/보통/싫어함)에 따라 점수가 다르다.
##   - 한 주에 선물을 꽉 채우면 다음 주 첫날 조금 더 오른다.
##   - 만난 사람과 하루 동안 말을 안 하면 조금씩 준다(10하트가 되면 더는 줄지 않는다).
##   - 3·6·8·10하트가 되고 처음 말을 걸면 그 사람 이야기(dialogue.csv 의 ev_h3·ev_h6·ev_h8·ev_h10)와 선물이 있다(EVENTS).
## 저장 대상.

signal changed(npc_id: StringName, points: int)

## 하트 이벤트 선물. money: 돈, items: {아이템: 개수}, perk: 계속 남는 혜택(PERK_TEXT).
const EVENTS := {
	&"mira": {3: {"perk": &"shop_discount"}, 6: {"money": 500}, 8: {"items": {&"strawberry_seeds": 10}}, 10: {"perk": &"shop_discount_plus"}},
	&"bau": {3: {"items": {&"wood": 15, &"stone": 15}}, 6: {"perk": &"free_materials"}, 8: {"items": {&"wood": 30, &"stone": 30}}, 10: {"perk": &"tool_half_price"}},
	&"hanul": {3: {"money": 300}, 6: {"money": 500}, 8: {"money": 600}, 10: {"perk": &"forage_plus"}},
	&"sol": {3: {"money": 300}, 6: {"perk": &"board_bonus"}, 8: {"items": {&"sprinkler": 2}}, 10: {"money": 1500}},
	&"yunseul": {3: {"items": {&"potato_pancake": 2}}, 6: {"perk": &"noodle_half"}, 8: {"items": {&"garlic_seeds": 10}}, 10: {"perk": &"cook_extra"}},
	&"dodam": {3: {"money": 400}, 6: {"money": 600}, 8: {"items": {&"pumpkin_seeds": 5, &"sweet_potato_seeds": 5}}, 10: {"perk": &"mail_gift"}},
}
## 이야기가 있는 하트(작은 것부터)
const EVENT_HEARTS: Array[int] = [3, 6, 8, 10]
const PERK_TEXT := {
	&"shop_discount": "단골이 됐어요! 이제 미라의 가게 씨앗이 10% 싸요",
	&"free_materials": "이제 도구 손볼 재료는 바우가 대 줘요",
	&"board_bonus": "이제 게시판 부탁 보상이 25% 늘어요",
	&"shop_discount_plus": "가게의 동업자가 됐어요! 이제 미라의 가게 씨앗이 20% 싸요",
	&"tool_half_price": "바우의 공구함을 물려받았어요. 이제 도구 손보기 값이 절반이에요",
	&"forage_plus": "하늘의 숲 지도를 받았어요. 이제 날마다 채집물을 더 찾아요",
	&"noodle_half": "윤슬네 단골이 됐어요! 이제 국수가 반값이에요",
	&"cook_extra": "윤슬의 비법을 배웠어요. 이제 요리하면 가끔 하나 더 만들어져요",
	&"mail_gift": "도담이 가끔 길에서 찾은 선물을 우체통에 넣어 줘요",
}
## 생일 선물 배수
const BIRTHDAY_MULT := 3
## 혜택 크기
const SHOP_DISCOUNT := 0.1
const SHOP_DISCOUNT_PLUS := 0.2
const BOARD_BONUS := 1.25

var save_key := "relationships"
var points: Dictionary = {}  # StringName -> int
var met: Dictionary = {}  # StringName -> true
var talked_today: Dictionary = {}
var gifted_today: Dictionary = {}
var _week_gifts: Dictionary = {}  # StringName -> 이번 주에 준 선물 수
var _week := -1
## 본 하트 이벤트 "npc:하트" -> true, 받은 혜택 perk -> true
var events_seen: Dictionary = {}
var perks: Dictionary = {}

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
	# 음식 선물: 좋아한다고 적지 않았어도 정성이 들어 "좋아함" 정도로 받는다
	var it := ItemDB.item(item_id)
	if reaction == &"neutral" and it and it.kind == ItemData.Kind.FOOD:
		reaction = &"liked"
	var pts := int(Balance.data.gift_points.get(reaction, 0))
	# 생일 선물은 세 배(싫어하는 것은 그대로)
	if pts > 0 and data.birthday_season == int(GameClock.season) and data.birthday_day == GameClock.day:
		pts *= BIRTHDAY_MULT
	_add(id, pts)
	return reaction


## 부탁을 들어주는 등 다른 일로 호감도를 올린다. 만난 것으로 친다.
func add_points(id: StringName, amount: int) -> void:
	met[id] = true
	_add(id, amount)


# ---------------------------------------------------------------- 하트 이벤트

## 아직 안 본 하트 이벤트 중 지금 하트로 볼 수 있는 가장 낮은 것. 없으면 0.
func pending_event(id: StringName) -> int:
	var evs: Dictionary = EVENTS.get(id, {})
	for h: int in EVENT_HEARTS:
		if evs.has(h) and hearts(id) >= h and not events_seen.has("%s:%d" % [id, h]):
			return h
	return 0


## 이벤트를 본 것으로 하고 선물을 준다. 알림 문구를 돌려준다.
func finish_event(id: StringName, h: int) -> String:
	events_seen["%s:%d" % [id, h]] = true
	var ev: Dictionary = EVENTS.get(id, {}).get(h, {})
	var who := tr(npc(id).display_name) if npc(id) else String(id)
	var got := PackedStringArray()
	if ev.has("money"):
		PlayerState.add_money(int(ev["money"]))
		got.append("%sG" % Look.number(int(ev["money"])))
	var items: Dictionary = ev.get("items", {})
	for item_id: StringName in items:
		Inventory.add_item(item_id, int(items[item_id]))
		var it := ItemDB.item(item_id)
		got.append(tr("%s %d개") % [tr(it.display_name) if it else String(item_id), int(items[item_id])])
	if ev.has("perk"):
		perks[ev["perk"]] = true
		return tr(PERK_TEXT.get(ev["perk"], ""))
	return tr("%s에게 받은 선물: %s") % [who, ", ".join(got)]


func has_perk(perk: StringName) -> bool:
	return perks.has(perk)


## 잡화점 씨앗 할인(0~1)
func seed_discount() -> float:
	if has_perk(&"shop_discount_plus"):
		return SHOP_DISCOUNT_PLUS
	if has_perk(&"shop_discount"):
		return SHOP_DISCOUNT
	return 0.0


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
	events_seen.clear()
	perks.clear()


func to_dict() -> Dictionary:
	var out := {}
	for id: StringName in npcs:
		if points.has(id) or met.has(id):
			out[String(id)] = {
				"points": points_of(id), "met": met.has(id),
				"talked": talked_today.has(id), "gifted": gifted_today.has(id),
				"week_gifts": gifts_this_week(id),
			}
	var perk_list := []
	for p: StringName in perks:
		perk_list.append(String(p))
	return {"npcs": out, "week": _week, "events": events_seen.keys(), "perks": perk_list}


func from_dict(d: Dictionary) -> void:
	reset()
	_week = int(d.get("week", -1))
	for e: String in d.get("events", []):
		events_seen[e] = true
	for p: String in d.get("perks", []):
		perks[StringName(p)] = true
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
