extends Node
## 한 해 돌아보기: 봄 1일 아침에 지난해에 한 일을 한 장으로 보여 준다(Dialogs.show_year_review).
## 일지(Journal)·낚시·요리 같은 기록은 처음부터 쌓이기만 하므로, 해가 바뀔 때의 값(base)을 적어 두고 그 차이를 센다.
## 저장 대상.

signal changed

## 가장 두드러진 일로 붙는 별명: [글, 무엇의 몇 개를 1로 치는지]. 가장 큰 것이 그해의 이름이 된다.
const TITLES := {
	&"crops": ["흙을 사랑한 농부", 700.0],
	&"fish": ["물가의 낚시꾼", 90.0],
	&"forage": ["숲을 아는 채집가", 60.0],
	&"dishes": ["손맛 좋은 요리사", 25.0],
	&"requests": ["마을의 해결사", 22.0],
}

var save_key := "year_book"
## 이번 해가 시작할 때의 기록(첫해는 비어 있어 모두 0으로 친다)
var base: Dictionary = {}


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)


func reset() -> void:
	base = {}
	changed.emit()


## 지금까지 쌓인 기록
func totals() -> Dictionary:
	var fish := 0
	for id: Variant in Fishing.records:
		fish += Fishing.count_of(StringName(id))
	return {
		"earned": Journal.total_earned, "shipped": Journal.shipped.duplicate(), "fish": fish,
		"forage": _sum(Forage.found), "dishes": _sum(Cooking.cooked), "requests": Requests.done_count,
		"goals": Journal.done.size(),
	}


static func _sum(d: Dictionary) -> int:
	var n := 0
	for v: Variant in d.values():
		n += int(v)
	return n


## 해가 바뀐 아침인지(봄 1일, 2년차부터)
func is_new_year() -> bool:
	return GameClock.season == GameClock.Season.SPRING and GameClock.day == 1 and GameClock.year >= 2


## 지난해 한 장. {"year", "earned", "crops", "top_crop", "top_count", "fish", "big_fish", "big_cm", "forage", "dishes", "requests", "goals",
## "friend", "hearts", "festivals": [계절마다 점수·true·null], "title"}
func review() -> Dictionary:
	var now := totals()
	var out := {"year": GameClock.year - 1}
	for k: String in ["earned", "fish", "forage", "dishes", "requests", "goals"]:
		out[k] = maxi(int(now[k]) - int(base.get(k, 0)), 0)
	var before: Dictionary = base.get("shipped", {})
	var crops := 0
	var top := &""
	var top_n := 0
	for id: Variant in now["shipped"]:
		var n := int(now["shipped"][id]) - int(before.get(String(id), 0))
		crops += maxi(n, 0)
		if n > top_n:
			top_n = n
			top = StringName(id)
	out["crops"] = crops
	out["top_crop"] = top
	out["top_count"] = top_n
	var big := &""
	for id: Variant in Fishing.records:
		if big == &"" or Fishing.best_of(StringName(id)) > Fishing.best_of(big):
			big = StringName(id)
	out["big_fish"] = big
	out["big_cm"] = Fishing.best_of(big)
	# 가장 가까운 이웃(결혼했으면 그 사람)
	var friend := Romance.spouse
	if friend == &"":
		for id: StringName in Relationships.npcs:
			if Relationships.has_met(id) and Relationships.points_of(id) > (Relationships.points_of(friend) if friend != &"" else 0):
				friend = id
	out["friend"] = friend
	out["hearts"] = Relationships.hearts_f(friend) if friend != &"" else 0.0
	var fests: Array = []
	for season in 4:
		fests.append(Festivals.played.get("%d:%d" % [GameClock.year - 1, season]))
	out["festivals"] = fests
	out["title"] = title_of(out)
	return out


static func title_of(r: Dictionary) -> String:
	var best := "들꽃 마을의 새 이웃"
	var top := 0.34  # 이만큼도 하지 않았으면 새 이웃
	for k: StringName in TITLES:
		var v := float(r.get(String(k), 0)) / float(TITLES[k][1])
		if v > top:
			top = v
			best = TITLES[k][0]
	return best


## 새해의 시작점을 적는다(돌아보기를 보여 준 다음).
func begin_year() -> void:
	var now := totals()
	var shipped := {}
	for id: Variant in now["shipped"]:
		shipped[String(id)] = int(now["shipped"][id])
	now["shipped"] = shipped
	base = now
	changed.emit()


func to_dict() -> Dictionary:
	return {"base": base}


func from_dict(d: Dictionary) -> void:
	base = d.get("base", {})
	changed.emit()
