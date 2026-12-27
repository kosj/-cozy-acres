extends Node
## 농장 일지: 오래 두고 이룰 목표와 출하 도감. 목표를 이루면 그 자리에서 보상(돈)을 받는다.
## 출하는 출하 상자에 넣은 때를 센다(EventBus.item_shipped). 번 돈은 아침 정산 때 더한다(World).
## 저장 대상.

signal changed
signal goal_done(id: StringName)

## 목표: id → [글(한국어, 보일 때 tr), 목표 수, 보상 G]. 순서대로 보여 준다.
const GOALS := {
	&"first_ship": ["처음으로 출하하기", 1, 100],
	&"ship_5": ["작물 5가지 출하하기", 5, 300],
	&"ship_all": ["작물 12가지 모두 출하하기", 12, 2000],
	&"day_1000": ["하루에 1,000G 넘게 벌기", 1000, 300],
	&"earn_10000": ["출하로 모두 10,000G 벌기", 10000, 1000],
	&"friends_2": ["주민 여섯 명 모두와 2하트", 6, 500],
	&"friend_6": ["주민 한 명과 6하트", 6, 500],
	&"friend_10": ["주민 한 명과 10하트", 10, 1500],
	&"requests_5": ["게시판 부탁 5개 들어주기", 5, 500],
	&"upgrades_2": ["도구 두 가지 손보기", 2, 300],
	&"upgrades_all": ["도구 네 가지 모두 손보기", 4, 800],
	&"upgrades_gold": ["도구 네 가지 모두 한 번 더 손보기", 4, 2000],
	&"greenhouse": ["온실 다시 세우기", 1, 1000],
	&"winter_harvest": ["겨울에 온실에서 작물 거두기", 1, 500],
	&"snowman": ["집 앞에 눈사람 만들기", 1, 200],
	&"kimjang": ["김장 날 솔 거들기", 1, 300],
	&"dongji": ["동지에 팥죽 다섯 그릇 날라 주기", 1, 300],
	&"forage_8": ["채집물 8가지 모두 줍기", 8, 800],
	&"fish_first": ["처음으로 물고기 낚기", 1, 100],
	&"fish_5": ["물고기 5가지 낚기", 5, 500],
	&"fish_all": ["물고기 10가지 모두 낚기", 10, 2000],
	&"cook_first": ["가마솥에서 처음으로 요리하기", 1, 100],
	&"cook_5": ["요리 다섯 가지 만들어 보기", 5, 800],
	&"cook_all": ["요리 열 가지 모두 만들어 보기", 10, 2000],
	&"decor_5": ["마당에 꾸미기 물건 다섯 개 놓기", 5, 500],
	&"pet_5": ["강아지와 정 듬뿍 들기(하트 다섯)", 5, 500],
	&"project_1": ["솔과 마을 가꾸기 하나 마치기", 1, 500],
	&"project_all": ["마을 가꾸기 세 가지 모두 마치기", 3, 3000],
	&"dating": ["마음에 둔 사람에게 꽃다발 건네기", 1, 300],
	&"married": ["마을 광장에서 혼례 올리기", 1, 2000],
	&"year_2": ["한 해를 다 보내고 두 번째 봄 맞기", 1, 1000],
	&"big_1": ["두 번째 해, 계절의 큰 주문 하나 채우기", 1, 1000],
	&"big_4": ["네 계절의 큰 주문 모두 채우기", 4, 4000],
	&"year_3": ["세 번째 봄 맞기", 1, 2000],
}

var save_key := "journal"
## 밸런스 검사(tests/balance/fidelity_test)처럼 보상 없이 돌려야 할 때 끈다.
var rewards_enabled := true
## 작물(수확물) id → 출하한 개수
var shipped: Dictionary = {}
var total_earned := 0
var best_day := 0
## 겨울에 거둔 작물 수(온실)
var winter_harvests := 0
var done: Dictionary = {}


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.item_shipped.connect(_on_shipped)
	EventBus.day_started.connect(func(_d: int) -> void: check())
	Requests.changed.connect(check)
	PlayerState.tools_changed.connect(check)
	Relationships.changed.connect(func(_id: StringName, _p: int) -> void: check())
	Buildings.changed.connect(check)
	WinterDays.changed.connect(check)
	Fishing.changed.connect(check)
	Cooking.changed.connect(check)
	Decorations.changed.connect(check)
	Pet.changed.connect(check)
	TownProjects.changed.connect(check)
	Romance.changed.connect(check)
	EventBus.crop_harvested.connect(func(_crop: StringName, _cell: Vector2i) -> void:
		if GameClock.season == GameClock.Season.WINTER:
			winter_harvests += 1
			check())


func reset() -> void:
	shipped.clear()
	total_earned = 0
	best_day = 0
	winter_harvests = 0
	done.clear()
	changed.emit()


## 일지에 오르는 작물 수확물(씨앗을 파는 작물마다 하나), 계절 순.
static func crop_items() -> Array[ItemData]:
	var list: Array = ItemDB.crops.values()
	list.sort_custom(func(a: CropData, b: CropData) -> bool:
		var sa := a.seasons[0] if not a.seasons.is_empty() else 0
		var sb := b.seasons[0] if not b.seasons.is_empty() else 0
		if sa != sb:
			return sa < sb
		var ia := ItemDB.item(a.product_id)
		var ib := ItemDB.item(b.product_id)
		return (ia.sell_price if ia else 0) < (ib.sell_price if ib else 0))
	var out: Array[ItemData] = []
	for crop: CropData in list:
		var it := ItemDB.item(crop.product_id)
		if it and not out.has(it):
			out.append(it)
	return out


## 이번 계절에 남은 일정 [[날, 글], …] (오늘 포함, 날짜 순, 많아야 n개).
func upcoming(n: int = 5) -> Array:
	var out: Array = []
	var today := GameClock.day
	var season := GameClock.season
	var fest := Festivals.of_season()
	if not fest.is_empty() and int(fest["day"]) >= today:
		out.append([int(fest["day"]), tr("%s (%s)") % [Festivals.name_of(fest), Festivals.hours_of(fest)]])
	for d: int in Requests.POST_DAYS:
		if d >= today and not (GameClock.year == 1 and season == 0 and d == 1):
			out.append([d, tr("게시판에 새 부탁")])
	if GameClock.year >= Requests.BIG_YEAR and Requests.BIG_DAY >= today:
		out.append([Requests.BIG_DAY, tr("게시판에 큰 주문")])
	if not Requests.big.is_empty():
		out.append([GameClock.DAYS_PER_SEASON, tr("큰 주문 마지막 날")])
	for it: ItemData in ItemDB.items.values():
		if it.kind != ItemData.Kind.SEED or it.shop_from_day <= 1 or it.shop_from_day < today:
			continue
		var c := ItemDB.crop(it.crop_id)
		if c and c.seasons.has(season):
			var one_day := it.shop_until_day == it.shop_from_day
			out.append([it.shop_from_day, (tr("잡화점에 %s 하루만") if one_day else tr("잡화점에 %s 들어옴")) % tr(it.display_name)])
	if int(season) == Fishing.CONTEST_SEASON and Fishing.CONTEST_DAY >= today and Fishing.rod_given:
		out.append([Fishing.CONTEST_DAY, tr("윤슬네 낚시 대회(가장 큰 물고기)")])
	if season == GameClock.Season.WINTER:
		if WinterDays.KIMJANG_DAY >= today:
			out.append([WinterDays.KIMJANG_DAY, tr("마을 김장 날(솔)")])
		if WinterDays.DONGJI_DAY >= today:
			out.append([WinterDays.DONGJI_DAY, tr("동지 팥죽(솔)")])
		if WinterDays.SNOW_FROM_DAY >= today:
			out.append([WinterDays.SNOW_FROM_DAY, tr("집 앞에 눈이 쌓여요(눈사람)")])
	if today <= GameClock.DAYS_PER_SEASON:
		out.append([GameClock.DAYS_PER_SEASON, tr("계절 마지막 날(다음 날 이 계절 작물이 시들어요)")])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.slice(0, n)


func _on_shipped(id: StringName, count: int) -> void:
	# 작물 수확물만 센다(채집물·재료는 출하 도감에 없다).
	var it := ItemDB.item(id)
	if it == null or not crop_items().has(it):
		return
	shipped[id] = int(shipped.get(id, 0)) + count
	changed.emit()
	check()


## 아침 정산에서 그날 번 돈을 더한다.
func add_sales(total: int) -> void:
	if total <= 0:
		return
	total_earned += total
	best_day = maxi(best_day, total)
	changed.emit()
	check()


## 목표 하나의 지금 값.
func progress(id: StringName) -> int:
	match id:
		&"first_ship", &"ship_5", &"ship_all":
			return shipped.size()
		&"day_1000":
			return best_day
		&"earn_10000":
			return total_earned
		&"friends_2":
			var n := 0
			for npc: StringName in Relationships.EVENTS:
				if Relationships.hearts(npc) >= 2:
					n += 1
			return n
		&"friend_6", &"friend_10":
			var best := 0
			for npc: StringName in Relationships.EVENTS:
				best = maxi(best, Relationships.hearts(npc))
			return best
		&"requests_5":
			return Requests.done_count
		&"upgrades_2", &"upgrades_all":
			var n := 0
			for tool_id: StringName in PlayerState.UPGRADES:
				if PlayerState.tool_level(tool_id) >= 2:
					n += 1
			return n
		&"upgrades_gold":
			var n := 0
			for tool_id: StringName in PlayerState.UPGRADES:
				if PlayerState.tool_level(tool_id) >= 3:
					n += 1
			return n
		&"greenhouse":
			return 1 if Buildings.is_built(Buildings.GREENHOUSE) else 0
		&"winter_harvest":
			return winter_harvests
		&"snowman":
			return WinterDays.snowmen_built
		&"kimjang":
			return WinterDays.kimjang_count
		&"dongji":
			return WinterDays.dongji_count
		&"forage_8":
			return Forage.found.size()
		&"fish_first", &"fish_5", &"fish_all":
			return Fishing.kinds()
		&"cook_first", &"cook_5", &"cook_all":
			return Cooking.kinds_cooked()
		&"decor_5":
			return Decorations.count()
		&"pet_5":
			return Pet.hearts()
		&"project_1", &"project_all":
			return TownProjects.finished.size()
		&"dating":
			return 1 if Romance.partner != &"" or Romance.is_married() else 0
		&"married":
			return 1 if Romance.is_married() else 0
		&"year_2":
			return 1 if GameClock.year >= 2 else 0
		&"big_1":
			return Requests.big_count()
		&"big_4":
			return Requests.big_done.size()
		&"year_3":
			return 1 if GameClock.year >= 3 else 0
	return 0


func target(id: StringName) -> int:
	return int(GOALS[id][1])


func reward(id: StringName) -> int:
	return int(GOALS[id][2])


## 새로 이룬 목표가 있으면 보상을 주고 알린다.
func check() -> void:
	# 불러오는 도중(다른 저장 값이 아직 안 들어옴)이나 첫 화면에서는 따지지 않는다.
	if not GameClock.running or not rewards_enabled:
		return
	for id: StringName in GOALS:
		if done.has(id) or progress(id) < target(id):
			continue
		done[id] = true
		PlayerState.add_money(reward(id))
		EventBus.toast.emit(tr("농장 일지: %s! +%sG") % [tr(GOALS[id][0]), Look.number(reward(id))])
		AudioDirector.play_ui("ui_quest_done")
		goal_done.emit(id)
	changed.emit()


func to_dict() -> Dictionary:
	var s := {}
	for id: StringName in shipped:
		s[String(id)] = shipped[id]
	var d := []
	for id: StringName in done:
		d.append(String(id))
	return {"shipped": s, "total_earned": total_earned, "best_day": best_day, "done": d, "winter_harvests": winter_harvests}


func from_dict(data: Dictionary) -> void:
	reset()
	var s: Dictionary = data.get("shipped", {})
	for id: String in s:
		shipped[StringName(id)] = int(s[id])
	total_earned = int(data.get("total_earned", 0))
	best_day = int(data.get("best_day", 0))
	winter_harvests = int(data.get("winter_harvests", 0))
	for id: String in data.get("done", []):
		done[StringName(id)] = true
	changed.emit()
