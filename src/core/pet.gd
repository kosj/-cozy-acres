extends Node
## 반려동물: 하얀 진돗개 강아지. 첫해 봄 8일 아침, 우체부 도담이 길 잃은 강아지를 농장에 데려다 놓는다
## (전날 편지로 알린다). 처음 쓰다듬을 때 이름을 고른다.
##   - 하루 한 번 쓰다듬으면 정이 든다(affection). 못 해도 벌은 없다.
##   - 정이 들면 가끔 아침에 채집물을 물어 온다(FIND_*). 밥은 개집 밥그릇에 저절로 채워진다(배우자가 챙기기도).
##   - 농장에서는 낮에 플레이어를 졸졸 따라다니고, 비 오는 날과 밤에는 개집에 들어가 있다(world/pet_dog.gd).
## 저장 대상.

signal changed

const ARRIVE_DAY := 7  # 총 날짜(0부터) → 봄 8일
const PET_POINTS := 40
const MAX_AFFECTION := 1000
## 정이 이만큼 들면 아침에 물어 오는 확률
const FIND_FROM := 300
const FIND_CHANCE := 0.25
const NAMES := ["백구", "콩이", "별이", "누렁이"]

var save_key := "pet"
var adopted := false
var name_index := -1
var affection := 0
var petted_today := false
var fed_today := false
## 오늘 아침 물어 온 것(없으면 &"")
var found_today: StringName = &""


func _ready() -> void:
	add_to_group(&"saveable")
	EventBus.day_started.connect(func(_d: int) -> void: _morning())


func pet_name() -> String:
	return tr(NAMES[name_index]) if name_index >= 0 else tr("강아지")


func named() -> bool:
	return name_index >= 0


func set_name_index(i: int) -> void:
	name_index = clampi(i, 0, NAMES.size() - 1)
	changed.emit()


## 쓰다듬는다. 오늘 처음이면 정이 들고 true.
func pet() -> bool:
	if not adopted or petted_today:
		return false
	petted_today = true
	affection = mini(MAX_AFFECTION, affection + PET_POINTS)
	changed.emit()
	return true


func hearts() -> int:
	return affection * 5 / MAX_AFFECTION


func feed_by_spouse() -> void:
	fed_today = true
	affection = mini(MAX_AFFECTION, affection + 10)


func _morning() -> void:
	petted_today = false
	fed_today = false
	found_today = &""
	var today := GameClock.total_days()
	if not adopted and today == ARRIVE_DAY - 1:
		Mail.send(&"pet_coming", 0)
	if not adopted and today >= ARRIVE_DAY:
		adopted = true
		EventBus.toast.emit(tr("집 앞에 하얀 강아지가 와 있어요! 가서 쓰다듬어 주세요"))
	elif adopted and affection >= FIND_FROM and not World.is_raining():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("pet%d" % today)
		if rng.randf() < FIND_CHANCE:
			var pool := Forage.items_of(int(GameClock.season))
			if not pool.is_empty():
				found_today = pool[rng.randi() % pool.size()]
	changed.emit()


## 물어 온 것을 받는다(강아지를 처음 쓰다듬을 때). 알림 글.
func take_found() -> String:
	if found_today == &"":
		return ""
	var id := found_today
	found_today = &""
	if Inventory.add_item(id, 1) > 0:
		return ""
	var it := ItemDB.item(id)
	return tr("%s이(가) %s을(를) 물어 왔어요!") % [pet_name(), tr(it.display_name) if it else String(id)]


func reset() -> void:
	adopted = false
	name_index = -1
	affection = 0
	petted_today = false
	fed_today = false
	found_today = &""
	changed.emit()


func to_dict() -> Dictionary:
	return {"adopted": adopted, "name": name_index, "affection": affection, "petted": petted_today,
		"fed": fed_today, "found": String(found_today)}


func from_dict(d: Dictionary) -> void:
	reset()
	adopted = bool(d.get("adopted", false))
	name_index = int(d.get("name", -1))
	affection = int(d.get("affection", 0))
	petted_today = bool(d.get("petted", false))
	fed_today = bool(d.get("fed", false))
	found_today = StringName(d.get("found", ""))
	changed.emit()
