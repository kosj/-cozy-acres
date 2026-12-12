extends Node
## 계절 축제: 계절마다 하루, 마을 광장에서(봄·여름·가을 10~17시, 겨울 별빛 축제 19~24시). 그날은
##   - 광장에 깃발 줄과 계절 장식이 걸리고(Town), 비는 오지 않는다(World),
##   - 주민이 모두 광장에 모여 있고(npc_steps), 미라는 가게 대신 차양 아래 노점을 연다,
##   - 처음 말을 걸면 축제 인사(dialogue.csv fest_<id>)와 호감도 +30,
##   - 솔(진행)에게 축제마다 다른 놀거리를 할 수 있다(play_host).
## 저장 대상: 올해 한 놀거리, 겨울 축제 선물을 받은 주민.

signal changed

const FESTIVALS := {
	GameClock.Season.SPRING: {"id": &"flower", "day": 24, "name": "꽃 축제", "host": "다 함께 춤추기", "start": 10 * 60, "end": 17 * 60},
	GameClock.Season.SUMMER: {"id": &"melon", "day": 20, "name": "수박 잔치", "host": "잔치에 작물 보태기", "start": 10 * 60, "end": 17 * 60},
	GameClock.Season.FALL: {"id": &"harvest", "day": 22, "name": "수확 품평회", "host": "품평회에 작물 내기", "start": 10 * 60, "end": 17 * 60},
	# 별빛 축제는 해가 진 뒤에 열린다.
	GameClock.Season.WINTER: {"id": &"stars", "day": 25, "name": "별빛 축제", "host": "소원 등 띄우기", "start": 19 * 60, "end": 24 * 60},
}
const HOST := &"sol"
## 축제 날 주민이 서 있는 곳(Town 표식)
const SPOTS := {&"mira": &"StoreAwning", &"bau": &"BenchWest", &"hanul": &"FountainNorth", &"sol": &"FountainSouth",
	&"yunseul": &"SquareWest", &"dodam": &"SquareEast"}
## 축제 날 처음 말을 걸 때 더 붙는 호감도
const TALK_BONUS := 30
## 놀거리로 모두와 가까워지는 정도
const ALL_BONUS := 40
## 별빛 축제 날 주민이 주는 선물
const STAR_GIFTS := {
	&"mira": {"items": {&"strawberry_seeds": 5}},
	&"bau": {"items": {&"wood": 20}},
	&"hanul": {"money": 300},
	&"sol": {"items": {&"garlic_seeds": 10}},
	&"yunseul": {"items": {&"potato_pancake": 2}},
	&"dodam": {"money": 300},
}
## 수확 품평회 상: [판매가 이상, 등수 글, 상금]
const PRIZES := [[250, "1등", 1500], [120, "2등", 700], [0, "3등", 300]]

var save_key := "festivals"
## "해:계절" → 그해 그 계절 놀거리를 했음
var played: Dictionary = {}
## "해:주민" → 별빛 축제 선물을 받음
var star_gifts: Dictionary = {}


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: _announce())


func reset() -> void:
	played.clear()
	star_gifts.clear()
	changed.emit()


## 이번 계절 축제(날짜와 상관없이).
func of_season(season: int = -1) -> Dictionary:
	return FESTIVALS.get(GameClock.season if season < 0 else season, {})


## 오늘이 축제 날이면 그 축제, 아니면 빈 사전.
func today() -> Dictionary:
	var f := of_season()
	return f if not f.is_empty() and GameClock.day == int(f["day"]) else {}


func is_today() -> bool:
	return not today().is_empty()


## 지금 축제가 열려 있는지.
func is_on() -> bool:
	var f := today()
	return not f.is_empty() and GameClock.minutes >= int(f["start"]) and GameClock.minutes < int(f["end"])


## "10시~17시" 같은 시간 글.
func hours_of(f: Dictionary) -> String:
	return tr("%d시~%d시") % [int(f["start"]) / 60, int(f["end"]) / 60]


func is_day(season: int, day: int) -> bool:
	var f := of_season(season)
	return not f.is_empty() and int(f["day"]) == day


func name_of(f: Dictionary) -> String:
	return tr(f.get("name", ""))


func has_played() -> bool:
	return played.has("%d:%d" % [GameClock.year, GameClock.season])


## 축제 날 일과: 축제 30분 전에 광장으로 나와 끝나고 30분 뒤 집에 들어간다(그 전에는 평소 일과).
func npc_steps(npc: NpcData) -> Array[Dictionary]:
	var f := today()
	var spot: StringName = SPOTS.get(npc.id, &"FountainSouth")
	var out: Array[Dictionary] = []
	for s in npc.steps(false):
		if s["t"] < int(f["start"]) - 30:
			out.append(s)
	out.append({"t": int(f["start"]) - 30, "to": spot, "inside": false})
	out.append({"t": int(f["end"]) + 30, "to": npc.home, "inside": true})
	return out


func _announce() -> void:
	var f := today()
	if not f.is_empty():
		EventBus.toast.emit(tr("오늘은 마을 광장에서 %s 날이에요 (%s)") % [name_of(f), hours_of(f)])
		return
	var tomorrow := of_season()
	if not tomorrow.is_empty() and GameClock.day + 1 == int(tomorrow["day"]):
		EventBus.toast.emit(tr("내일은 마을 %s 날이에요") % name_of(tomorrow))


## 축제 날 처음 말을 걸 때: 호감도를 더하고, 별빛 축제면 그 사람이 주는 선물을 받는다. 알림 글(없으면 "").
func on_first_talk(npc_id: StringName) -> String:
	if not is_on():
		return ""
	Relationships.add_points(npc_id, TALK_BONUS)
	if today()["id"] != &"stars":
		return ""
	var key := "%d:%s" % [GameClock.year, npc_id]
	if star_gifts.has(key) or not STAR_GIFTS.has(npc_id):
		return ""
	star_gifts[key] = true
	var g: Dictionary = STAR_GIFTS[npc_id]
	var got := PackedStringArray()
	if g.has("money"):
		PlayerState.add_money(int(g["money"]))
		got.append("%sG" % Look.number(int(g["money"])))
	for id: StringName in g.get("items", {}):
		var n := int(g["items"][id])
		Inventory.add_item(id, n)
		got.append(tr("%s %d개") % [tr(ItemDB.item(id).display_name), n])
	changed.emit()
	var who := tr(Relationships.npc(npc_id).display_name)
	return tr("%s에게 받은 선물: %s") % [who, ", ".join(got)]


## 솔에게 하는 놀거리. 결과 {"lines": [대사…], "toast": 알림}. 할 수 없으면 lines 에 까닭 한 줄.
func play_host(item_index: int) -> Dictionary:
	var f := today()
	if f.is_empty() or not is_on():
		return {"lines": [tr("축제는 %s에 열려요.") % hours_of(of_season())], "toast": ""}
	if has_played():
		return {"lines": [tr("올해 놀거리는 벌써 했어요. 남은 축제도 즐기세요!")], "toast": ""}
	var id: StringName = f["id"]
	var item := Inventory.item_at(item_index)
	match id:
		&"flower", &"stars":
			_all_closer()
			_mark_played()
			if id == &"flower":
				return {"lines": [tr("자, 손을 잡고 분수 둘레를 돌아요! 하나, 둘, 셋!"), tr("올봄도 모두 건강하게 지내길 바라요.")],
					"toast": tr("모두와 춤을 췄어요! 주민 모두와 조금 더 가까워졌어요")}
			return {"lines": [tr("등에 소원을 적어 하늘로 띄워요. 무슨 소원을 빌었나요?"), tr("올해 소원도, 내년 소원도 꼭 이루어지길.")],
				"toast": tr("소원 등을 띄웠어요! 주민 모두와 조금 더 가까워졌어요")}
		&"melon":
			if item == null or item.kind != ItemData.Kind.PRODUCE:
				return {"lines": [tr("잔치에 보탤 작물을 손에 들고 와 주세요.")], "toast": ""}
			Inventory.remove_at(item_index, 1)
			var big := item.id == &"watermelon"
			var money := 500 if big else 200
			PlayerState.add_money(money)
			_all_closer(1.0 if big else 0.5)
			_mark_played()
			return {"lines": [tr("와, 수박이네요! 오늘 잔치의 주인공이에요.") if big else tr("고마워요! 잔칫상이 더 풍성해졌어요.")],
				"toast": tr("잔치에 %s을(를) 보탰어요! +%sG") % [tr(item.display_name), Look.number(money)]}
		&"harvest":
			if item == null or item.kind != ItemData.Kind.PRODUCE:
				return {"lines": [tr("품평회에 낼 작물을 손에 들고 와 주세요.")], "toast": ""}
			Inventory.remove_at(item_index, 1)
			var prize: Array = PRIZES[PRIZES.size() - 1]
			for p: Array in PRIZES:
				if item.sell_price >= int(p[0]):
					prize = p
					break
			PlayerState.add_money(int(prize[2]))
			_mark_played()
			return {"lines": [tr("음, 빛깔도 좋고 알도 굵네요…"), tr("%s은(는) %s! 축하해요!") % [tr(item.display_name), tr(prize[1])]],
				"toast": tr("수확 품평회 %s! +%sG") % [tr(prize[1]), Look.number(int(prize[2]))]}
	return {"lines": [], "toast": ""}


func _all_closer(scale: float = 1.0) -> void:
	for npc: StringName in SPOTS:
		Relationships.add_points(npc, roundi(ALL_BONUS * scale))


func _mark_played() -> void:
	played["%d:%d" % [GameClock.year, GameClock.season]] = true
	changed.emit()


func to_dict() -> Dictionary:
	return {"played": played.keys(), "star_gifts": star_gifts.keys()}


func from_dict(d: Dictionary) -> void:
	reset()
	for k: String in d.get("played", []):
		played[k] = true
	for k: String in d.get("star_gifts", []):
		star_gifts[k] = true
	changed.emit()
