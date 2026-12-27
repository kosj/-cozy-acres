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
	GameClock.Season.SUMMER: {"id": &"melon", "day": 20, "name": "수박 잔치", "host": "수박씨 멀리 뱉기", "start": 10 * 60, "end": 17 * 60},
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
## 품평회에서 이 점수 이상으로 작물을 잘 선보이면 한 등 올라간다.
const SHOW_BONUS := 0.85
## 놀이를 이만큼 잘하면 축제 상품을 받는다: 축제 → 물건
const GREAT := 0.85
const GREAT_ITEMS := {&"flower": &"deco_lantern", &"melon": &"deco_pyeongsang"}
## 놀이를 시작하기 전에 솔이 하는 설명
const RULES := {
	&"flower": "분수를 둘러싸고 다 같이 돌아요. 북소리에 맞춰 발을 구르면 돼요!",
	&"melon": "수박은 한 통 받았으니, 이제 씨를 뱉어 볼까요? 숨을 가득 모았다가 뱉으면 멀리 가요. 세 번 중 가장 먼 걸로 쳐요!",
	&"harvest": "심사위원은 셋이에요. 한 사람씩, 가장 좋아 보이는 순간에 작물을 번쩍 들어 보이세요!",
}
## 두 번째 해부터 덧붙이는 말: 올해는 무엇이 달라졌는지
const LATER := {
	&"flower": "올해는 장단이 새로 바뀌었어요. 작년보다 조금 빠르니 북소리를 잘 들어 보세요!",
	&"melon": "참, 다들 한 해 동안 몰래 연습했대요. 작년 기록으로는 어림없을걸요?",
	&"harvest": "올해는 심사위원이 바뀌었어요. 눈이 더 높아졌다던데요?",
	&"stars": "작년에 띄운 소원은 이루어졌나요? 올해도 하늘이 맑아서 다행이에요.",
}
## 가방에서 작물을 하나 골라 내는 축제(수박 잔치는 없어도 놀 수 있고, 품평회는 있어야 한다)
const WITH_CROP := [&"melon", &"harvest"]
## 별빛 축제 소원: [글, 이루어지는 것]
const WISHES := [
	["내년 농사도 풍년이게 해 주세요", {"items": {&"strawberry_seeds": 5, &"turnip_seeds": 10}}],
	["모두와 오래오래 함께하고 싶어요", {"closer": 0.75}],
	["살림이 넉넉해지면 좋겠어요", {"money": 500}],
]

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
		# 작물이 쓰이는 축제는 저녁에 다 출하해 버리기 전에 알려 준다
		var note := tr("내일은 마을 %s 날이에요. 작물을 하나 챙겨 두세요") if tomorrow["id"] in WITH_CROP else tr("내일은 마을 %s 날이에요")
		EventBus.toast.emit(note % name_of(tomorrow))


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


## 지금 놀거리를 할 수 없는 까닭(할 수 있으면 "").
func why_not() -> String:
	var f := today()
	if f.is_empty() or not is_on():
		return tr("축제는 %s에 열려요.") % hours_of(of_season())
	if has_played():
		return tr("올해 놀거리는 벌써 했어요. 남은 축제도 즐기세요!")
	if f["id"] == &"harvest" and entries().is_empty():
		return tr("품평회에 낼 작물이 없네요. 하나 거둬서 %d시 전에 다시 와 주세요!") % (int(f["end"]) / 60)
	return ""


## 밭에서 거두는 작물인지(물고기·채집물도 종류는 PRODUCE 라서 작물 표에서 찾는다).
func is_crop(item: ItemData) -> bool:
	return item != null and ItemDB.crops.values().any(func(c: CropData) -> bool: return c.product_id == item.id)


## 낼 만한 작물이 든 가방 칸들: 종류마다 하나, 비싼 것부터(수박 잔치에서는 수박이 맨 앞).
func entries(limit: int = 3) -> PackedInt32Array:
	var seen := {}
	var out: Array[int] = []
	for i in Inventory.SIZE:
		var item := Inventory.item_at(i)
		if is_crop(item) and not seen.has(item.id):
			seen[item.id] = true
			out.append(i)
	var melon_first: bool = today().get("id", &"") == &"melon"
	var worth := func(i: int) -> int:
		var item := Inventory.item_at(i)
		return 1000000 if melon_first and item.id == &"watermelon" else item.sell_price
	out.sort_custom(func(a: int, b: int) -> bool: return worth.call(a) > worth.call(b))
	return PackedInt32Array(out.slice(0, limit))


## 솔에게 하는 놀거리의 보상. 결과 {"lines": [대사…], "toast": 알림}. 할 수 없으면 lines 에 까닭 한 줄.
## score: 놀이(FestivalGame) 점수 0~1. 놀이를 하고 왔으면 그사이 끝날 시간이 지났어도 준다. -1 이면 놀이 없이 기본 보상만.
## wish: 별빛 축제에서 고른 소원(WISHES 번호, -1 이면 없음).
func play_host(item_index: int, score: float = -1.0, wish: int = -1) -> Dictionary:
	var f := today()
	var why := why_not()
	if why != "" and not (score >= 0.0 and not f.is_empty() and not has_played()):
		return {"lines": [why], "toast": ""}
	var id: StringName = f["id"]
	var item := Inventory.item_at(item_index)
	if not is_crop(item):
		item = null
	match id:
		&"flower":
			# 못 춰도 함께 춘 것만으로 가까워지고, 잘 추면 조금 더
			_all_closer(1.0 + 0.5 * maxf(score, 0.0))
			_mark_played(score)
			var lines := PackedStringArray()
			if score < 0.0:
				lines.append(tr("자, 손을 잡고 분수 둘레를 돌아요! 하나, 둘, 셋!"))
			elif score >= GREAT:
				lines.append(tr("발이 북소리에 딱딱 맞았어요! 올해 춤꾼은 농부님이에요. 이 등, 가져가서 걸어 두세요."))
			elif score >= 0.5:
				lines.append(tr("신나게 돌았네요! 다들 얼굴이 발그레해졌어요."))
			else:
				lines.append(tr("발은 좀 꼬였지만, 웃느라 배가 다 아파요!"))
			lines.append(tr("올봄도 모두 건강하게 지내길 바라요."))
			return {"lines": lines, "toast": _with_prize(tr("모두와 춤을 췄어요! 주민 모두와 조금 더 가까워졌어요"), id, score)}
		&"stars":
			_all_closer()
			_mark_played(score)
			var toast := tr("소원 등을 띄웠어요! 주민 모두와 조금 더 가까워졌어요")
			if wish >= 0:
				toast = _grant_wish(WISHES[wish][1], toast)
			return {"lines": [tr("등이 별처럼 작아졌네요."), tr("올해 소원도, 내년 소원도 꼭 이루어지길.")] if wish >= 0 else
				[tr("등에 소원을 적어 하늘로 띄워요. 무슨 소원을 빌었나요?"), tr("올해 소원도, 내년 소원도 꼭 이루어지길.")], "toast": toast}
		&"melon":
			if item == null and score < 0.0:
				return {"lines": [], "toast": ""}
			var big := item != null and item.id == &"watermelon"
			var money := 500 if big else 200
			var thanks := tr("와, 수박이네요! 오늘 잔치의 주인공이에요.") if big else tr("고마워요! 잔칫상이 더 풍성해졌어요.")
			if item:
				Inventory.remove_at(item_index, 1)
			else:
				# 빈손으로 놀러만 와도 된다. 보탠 몫만 없다.
				money = 0
				thanks = tr("수박은 넉넉해요. 시원하게 한 쪽 들고 가세요!")
			var lines := PackedStringArray([thanks])
			if score >= 0.0:
				# 이웃 셋의 기록 가운데 몇을 이겼는지로 상금이 붙는다
				money += roundi(score * 300.0 / 50.0) * 50
				if score >= 1.0:
					lines = PackedStringArray([tr("세상에, 바우 어르신 기록을 넘었어요! 올해 수박씨 장사는 농부님이에요. 상으로 평상을 드릴게요.")])
				elif score >= 0.6:
					lines = PackedStringArray([tr("아깝다! 바우 어르신만 넘으면 장사였는데요. 정말 잘 뱉었어요.")])
				elif score >= 0.3:
					lines = PackedStringArray([tr("제법 멀리 갔네요! 하늘이는 이겼어요.")])
				else:
					lines = PackedStringArray([tr("하하, 씨가 발등에 떨어졌네요. 그래도 수박은 맛있죠?")])
				lines.append(thanks)
			PlayerState.add_money(money)
			_all_closer(1.0 if big else (0.5 if item else 0.25))
			_mark_played(score)
			var toast := tr("수박 잔치에서 신나게 놀았어요!")
			if item:
				toast = tr("잔치에 %s을(를) 보탰어요! +%sG") % [tr(item.display_name), Look.number(money)]
			elif money > 0:
				toast += " +%sG" % Look.number(money)
			return {"lines": lines, "toast": _with_prize(toast, id, score)}
		&"harvest":
			if item == null:
				return {"lines": [], "toast": ""}
			Inventory.remove_at(item_index, 1)
			var rank := PRIZES.size() - 1
			for k in PRIZES.size():
				if item.sell_price >= int(PRIZES[k][0]):
					rank = k
					break
			var lines := PackedStringArray([tr("음, 빛깔도 좋고 알도 굵네요…")])
			if score >= SHOW_BONUS:
				if rank > 0:
					rank -= 1
					lines.append(tr("선보이는 솜씨에 심사위원들이 반했어요. 한 등 올려 드리죠!"))
				else:
					lines.append(tr("선보이는 솜씨까지 흠잡을 데가 없네요!"))
			var prize: Array = PRIZES[rank]
			PlayerState.add_money(int(prize[2]))
			_mark_played(score)
			lines.append(tr("%s은(는) %s! 축하해요!") % [tr(item.display_name), tr(prize[1])])
			return {"lines": lines, "toast": tr("수확 품평회 %s! +%sG") % [tr(prize[1]), Look.number(int(prize[2]))]}
	return {"lines": [], "toast": ""}


## 놀이를 아주 잘했으면 축제 상품을 주고 알림에 덧붙인다.
func _with_prize(toast: String, id: StringName, score: float) -> String:
	if score < GREAT or not GREAT_ITEMS.has(id):
		return toast
	var prize: StringName = GREAT_ITEMS[id]
	Inventory.add_item(prize, 1)
	return toast + "\n" + tr("상품: %s") % tr(ItemDB.item(prize).display_name)


func _grant_wish(gift: Dictionary, toast: String) -> String:
	if gift.has("closer"):
		_all_closer(float(gift["closer"]))
		return tr("소원 등을 띄웠어요! 주민 모두와 훨씬 가까워졌어요")
	var got := PackedStringArray()
	if gift.has("money"):
		PlayerState.add_money(int(gift["money"]))
		got.append("%sG" % Look.number(int(gift["money"])))
	for item_id: StringName in gift.get("items", {}):
		var n := int(gift["items"][item_id])
		Inventory.add_item(item_id, n)
		got.append(tr("%s %d개") % [tr(ItemDB.item(item_id).display_name), n])
	return toast + "\n" + tr("등 밑에 놓여 있던 것: %s") % ", ".join(got)


func _all_closer(scale: float = 1.0) -> void:
	for npc: StringName in SPOTS:
		Relationships.add_points(npc, roundi(ALL_BONUS * scale))


## 값은 놀이 점수(놀이 없이 했거나 예전 저장이면 true). 한 해 돌아보기에 쓴다.
func _mark_played(score: float = -1.0) -> void:
	played["%d:%d" % [GameClock.year, GameClock.season]] = snappedf(score, 0.01) if score >= 0.0 else true
	changed.emit()


func to_dict() -> Dictionary:
	return {"played": played.keys(), "star_gifts": star_gifts.keys(), "scores": played.duplicate()}


func from_dict(d: Dictionary) -> void:
	reset()
	for k: String in d.get("played", []):
		played[k] = d.get("scores", {}).get(k, true)
	for k: String in d.get("star_gifts", []):
		star_gifts[k] = true
	changed.emit()
