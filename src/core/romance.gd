extends Node
## 사귀기와 결혼. 결혼할 수 있는 사람은 어른 주민(NpcData.marriageable: 미라·윤슬·도담)뿐이다.
##   1. 8하트 이상인 사람에게 꽃다발(잡화점)을 주면 사귄다. 한 번에 한 사람만.
##   2. 사귀는 사람이 10하트가 되면 나무 기러기(바우가 깎아 준다)를 건네 청혼한다.
##   3. 청혼 사흘 뒤(축제 날이면 하루 미룸) 마을 광장에서 혼례를 올린다. 그날 마을에 가면 시작된다.
##      그날 마을에 못 가면 다음 날로 미룬다.
##   4. 결혼하면 배우자가 농장 집에서 함께 산다: 아침·저녁엔 집 앞에, 낮엔 마을에서 일한다.
##      아침마다 조금씩 돕는다(밭에 물 주기, 도시락, 강아지 밥) — morning_help.
## 헤어지거나 이혼하는 일은 없다(아늑한 게임).
## 저장 대상.

signal changed

const BOUQUET := &"bouquet"
const GEESE := &"wooden_geese"
const DATE_HEARTS := 8
const PROPOSE_HEARTS := 10
const WEDDING_AFTER := 3
## 배우자가 아침에 도울 확률과 물 주는 칸 수
const HELP_CHANCE := 0.5
const HELP_WATER := 16

var save_key := "romance"
## 사귀는 사람(약혼해도 그대로). 결혼하면 spouse 로 옮긴다.
var partner: StringName = &""
var engaged := false
## 혼례 날(총 날짜). -1 이면 없음.
var wedding_day := -1
var spouse: StringName = &""
var married_on := -1
## 오늘 아침 배우자가 한 일: "", "water", "lunch", "pet"
var help_today := ""


func _ready() -> void:
	add_to_group(&"saveable")
	EventBus.day_started.connect(func(_d: int) -> void: _morning())


## 꽃다발을 가게에 들여놓을 때(결혼 후보 누군가가 7하트 이상)
func bouquet_on_sale() -> bool:
	for npc: NpcData in Relationships.npcs.values():
		if npc.marriageable and Relationships.hearts(npc.id) >= DATE_HEARTS - 1:
			return true
	return false


func is_married() -> bool:
	return spouse != &""


func is_candidate(id: StringName) -> bool:
	var npc := Relationships.npc(id)
	return npc != null and npc.marriageable


## "none", "dating", "engaged", "married"
func state_of(id: StringName) -> String:
	if spouse == id:
		return "married"
	if partner == id:
		return "engaged" if engaged else "dating"
	return "none"


## 꽃다발을 건넨다. 대사 키를 돌려준다. 받았으면 "bouquet_yes"(꽃다발은 가방에서 뺀다).
func give_bouquet(id: StringName) -> String:
	if not is_candidate(id):
		return "bouquet_no"
	if is_married() or (partner != &"" and partner != id):
		return "bouquet_taken"
	if partner == id:
		return "bouquet_again"
	if Relationships.hearts(id) < DATE_HEARTS:
		return "bouquet_early"
	partner = id
	engaged = false
	Relationships.add_points(id, 120)
	changed.emit()
	Mail.send(&"dating_letter", 1, [String(id)])
	return "bouquet_yes"


## 나무 기러기를 건넨다(청혼). 대사 키. 받으면 "propose_yes" 이고 혼례 날을 잡는다.
func give_geese(id: StringName) -> String:
	if not is_candidate(id):
		return "propose_no"
	if is_married():
		return "propose_taken"
	if partner != id:
		return "propose_not_dating"
	if engaged:
		return "propose_again"
	if Relationships.hearts(id) < PROPOSE_HEARTS:
		return "propose_early"
	engaged = true
	wedding_day = _wedding_day_from(GameClock.total_days() + WEDDING_AFTER)
	changed.emit()
	Mail.send(&"wedding_invite", 1, [String(id), wedding_day])
	return "propose_yes"


## 혼례 날짜를 정한다: 축제·김장·동지 날은 피한다.
func _wedding_day_from(total: int) -> int:
	var t := total
	for i in 7:
		var season := (t / GameClock.DAYS_PER_SEASON) % 4
		var day := t % GameClock.DAYS_PER_SEASON + 1
		var busy := Festivals.is_day(season, day) or (season == 3 and day in [WinterDays.KIMJANG_DAY, WinterDays.DONGJI_DAY])
		if not busy:
			return t
		t += 1
	return t


func wedding_today() -> bool:
	return engaged and partner != &"" and wedding_day >= 0 and GameClock.total_days() >= wedding_day


func days_to_wedding() -> int:
	return wedding_day - GameClock.total_days() if engaged else -1


## 혼례를 마친다(마을 광장 의식이 끝날 때).
func finish_wedding() -> void:
	if not wedding_today():
		return
	spouse = partner
	partner = &""
	engaged = false
	wedding_day = -1
	married_on = GameClock.total_days()
	Relationships.add_points(spouse, 250)
	changed.emit()
	Mail.send(&"wedding_thanks", 1, [String(spouse)])


## 혼례 날 마을에 안 갔으면 다음 날로 미룬다.
func _morning() -> void:
	help_today = ""
	if engaged and wedding_day >= 0 and GameClock.total_days() > wedding_day:
		wedding_day = _wedding_day_from(GameClock.total_days())
		changed.emit()
	if engaged and GameClock.total_days() == wedding_day:
		EventBus.toast.emit(tr("오늘은 혼례 날이에요! 마을 광장에서 %s이(가) 기다려요") % tr(Relationships.npc(partner).display_name))
	if is_married() and GameClock.total_days() > married_on:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("help%d" % GameClock.total_days())
		if rng.randf() < HELP_CHANCE:
			var kinds := ["lunch"]
			if not World.is_raining() and int(GameClock.season) != 3:
				kinds.append("water")
				kinds.append("water")
			if Pet.adopted:
				kinds.append("pet")
			help_today = kinds[rng.randi() % kinds.size()]
			if help_today == "lunch":
				_give_lunch(rng)
			elif help_today == "pet":
				Pet.feed_by_spouse()
				EventBus.toast.emit(tr("%s이(가) %s에게 밥을 챙겨 줬어요") % [tr(Relationships.npc(spouse).display_name), Pet.pet_name()])


## 도시락: 아는 요리 중 하나(없으면 감자전)를 가방에 넣어 준다.
func _give_lunch(rng: RandomNumberGenerator) -> void:
	var pool: Array = Cooking.known.keys()
	if pool.is_empty():
		pool = [&"potato_pancake"]
	var food: StringName = pool[rng.randi() % pool.size()]
	var left := Inventory.add_item(food, 1)
	var who := tr(Relationships.npc(spouse).display_name)
	if left == 0:
		EventBus.toast.emit(tr("%s이(가) 도시락을 싸 줬어요: %s") % [who, Cooking.name_of(food)])
	else:
		help_today = ""


## 농장에 들어왔을 때 오늘 물 주기 도움이 있으면 밭에 물을 준다(farm.gd 가 부른다). 준 칸 수.
func apply_farm_help(grid: FarmGrid) -> int:
	if help_today != "water" or not is_married():
		return 0
	help_today = "water_done"
	var n := grid.water_dry_crops(HELP_WATER)
	if n > 0:
		EventBus.toast.emit(tr("%s이(가) 밭에 물을 %d칸 줬어요") % [tr(Relationships.npc(spouse).display_name), n])
	return n


## 배우자의 농장 일과: 아침엔 집 앞, 마을 일하러 갔다가 저녁에 돌아온다.
func farm_steps(npc: NpcData, raining: bool) -> PackedStringArray:
	var town := npc.steps(raining)
	var leave := 8 * 60
	var back := 18 * 60 + 30
	if not town.is_empty():
		leave = clampi(int(town[0]["t"]) - 40, 7 * 60, 11 * 60)
		back = clampi(int(town[town.size() - 1]["t"]) + 40, 15 * 60, 20 * 60 + 40)
	var porch := mini(back + 90, 21 * 60 + 40)
	return PackedStringArray([
		"06:20 FarmPorch",
		"%02d:%02d FarmGate inside" % [leave / 60, leave % 60],
		"%02d:%02d FarmYard" % [back / 60, back % 60],
		"%02d:%02d FarmPorch" % [porch / 60, porch % 60],
		"22:00 FarmDoor inside",
	])


## 배우자의 마을 일과: 마지막에 집으로 들어가는 대신 북쪽 길(농장 쪽)로 떠난다.
func town_steps(npc: NpcData, raining: bool) -> Array[Dictionary]:
	var out := npc.steps(raining)
	for s: Dictionary in out:
		if s["inside"]:
			s["to"] = &"TownGate"
	return out


func reset() -> void:
	partner = &""
	engaged = false
	wedding_day = -1
	spouse = &""
	married_on = -1
	help_today = ""
	changed.emit()


func to_dict() -> Dictionary:
	return {"partner": String(partner), "engaged": engaged, "wedding_day": wedding_day,
		"spouse": String(spouse), "married_on": married_on, "help": help_today}


func from_dict(d: Dictionary) -> void:
	reset()
	partner = StringName(d.get("partner", ""))
	engaged = bool(d.get("engaged", false))
	wedding_day = int(d.get("wedding_day", -1))
	spouse = StringName(d.get("spouse", ""))
	married_on = int(d.get("married_on", -1))
	help_today = String(d.get("help", ""))
	changed.emit()
