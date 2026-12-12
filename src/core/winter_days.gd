extends Node
## 겨울 초입 즐길 거리. 온실이 다 자라기 전, 겨울 첫 두 주가 비지 않게 한다.
##   - 눈사람(겨울 2일부터): 밤새 쌓인 눈더미가 집 앞에 생긴다(snowman.gd). 세 번 다가가
##     몸통을 굴리고 → 머리를 얹고 → 나무 2개로 팔을 달아 꾸민다. 다 만든 눈사람은 겨울 내내 서 있다가 봄에 녹는다.
##   - 김장 날(겨울 9일): 솔이 마을 김장을 연다. 솔에게 "김장 거들기"를 고르면 가방의 채소 3개를 보태고
##     (없어도 배추 절이기는 거들 수 있다) 주민 모두와 가까워지며, 김치전을 얻어먹어 기력이 가득 찬다.
##   - 동지(겨울 18일): 솔이 쑨 팥죽을 한 그릇 얻어먹고(기력 가득), 미라·바우·하늘에게 한 그릇씩 날라다 준다.
##     그날 안에 건넬 때마다 그 사람과 가까워지고, 셋 다 건네면 일지 목표.
## 저장 대상.

signal changed

## 눈더미가 생기는 날(겨울 1일은 늘 맑은 날이라 그다음 날 아침)
const SNOW_FROM_DAY := 2
## 0 눈더미 → 1 몸통 → 2 머리 → 3 다 꾸밈
const SNOWMAN_DONE := 3
const SNOWMAN_ENERGY := 2
## 팔로 다는 나뭇가지(나무)
const ARM_WOOD := 2
const KIMJANG_DAY := 9
const KIMJANG_HOST := &"sol"
## 보태는 채소 수
const KIMJANG_VEG := 3
## 거들면 주민 모두와 오르는 호감도: 채소를 보태면 / 손만 보태면
const KIMJANG_POINTS := 120
const KIMJANG_POINTS_HANDS := 60
## 보탠 채소 값(판매가)의 몇 배를 솔이 마을 살림에서 쳐 주는지
const KIMJANG_PAY := 1.5
const DONGJI_DAY := 18
const DONGJI_HOST := &"sol"
const PORRIDGE_TO: Array[StringName] = [&"mira", &"bau", &"hanul", &"yunseul", &"dodam"]
const PORRIDGE_POINTS := 80

var save_key := "winter_days"
## 올겨울 눈사람 단계(0~3)
var snowman := 0
## 지금까지 다 만든 눈사람 수(일지)
var snowmen_built := 0
## 김장을 거든 해(그해 한 번)
var kimjang_year := 0
var kimjang_count := 0
## 팥죽 심부름을 받은 해와 오늘 남은 사람, 셋 다 건넨 횟수
var dongji_year := 0
var porridge_left: Array[StringName] = []
var dongji_count := 0


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.day_started.connect(func(_d: int) -> void: on_new_day())


func reset() -> void:
	snowman = 0
	snowmen_built = 0
	kimjang_year = 0
	kimjang_count = 0
	dongji_year = 0
	porridge_left.clear()
	dongji_count = 0
	changed.emit()


func on_new_day() -> void:
	var winter := GameClock.season == GameClock.Season.WINTER
	if not winter and snowman > 0:
		snowman = 0
		changed.emit()
	if not porridge_left.is_empty() and not is_dongji_day():
		porridge_left.clear()
		changed.emit()
	if winter and GameClock.day == SNOW_FROM_DAY:
		EventBus.toast.emit(tr("밤새 눈이 소복이 쌓였어요. 집 앞 눈더미로 눈사람을 만들어 볼까요?"))
		changed.emit()
	elif is_kimjang_day():
		EventBus.toast.emit(tr("오늘은 마을 김장 날이에요. 솔에게 가서 거들어 보세요"))
	elif is_dongji_day():
		EventBus.toast.emit(tr("오늘은 밤이 가장 긴 동지예요. 솔이 팥죽을 쑤었대요"))


# ---------------------------------------------------------------- 눈사람

## 집 앞 눈더미(또는 눈사람)가 보이는지
func snow_out() -> bool:
	return GameClock.season == GameClock.Season.WINTER and GameClock.day >= SNOW_FROM_DAY


## 다음에 할 일 이름(화면 안내). 다 만들었으면 "살펴보기".
func snowman_prompt() -> String:
	return ["눈 굴리기", "머리 얹기", "팔 달기", "살펴보기"][clampi(snowman, 0, SNOWMAN_DONE)]


## 눈사람을 한 단계 만든다. 돌려주는 것: 알림 글(빈 글이면 아무 일도 없었음).
func build_step() -> String:
	if not snow_out():
		return ""
	if snowman >= SNOWMAN_DONE:
		return tr("눈사람이 당근 코를 하고 웃고 있어요")
	if snowman == SNOWMAN_DONE - 1 and Inventory.count_of(&"wood") < ARM_WOOD:
		return tr("팔로 달 나뭇가지가 없어요(나무 %d개)") % ARM_WOOD
	if not PlayerState.use_energy(SNOWMAN_ENERGY):
		return tr("기력이 모자라요")
	if snowman == SNOWMAN_DONE - 1:
		Inventory.remove_item(&"wood", ARM_WOOD)
	snowman += 1
	var msg: String = [tr("눈을 굴려 커다란 몸통을 만들었어요"), tr("동그란 머리를 얹었어요. 팔만 달면 돼요"),
		tr("눈사람을 다 만들었어요! 봄이 올 때까지 집을 지켜 줄 거예요")][snowman - 1]
	if snowman == SNOWMAN_DONE:
		snowmen_built += 1
	changed.emit()
	return msg


# ---------------------------------------------------------------- 김장 날

func is_kimjang_day() -> bool:
	return GameClock.season == GameClock.Season.WINTER and GameClock.day == KIMJANG_DAY


## 오늘 솔에게 김장을 거들 수 있는지(그해 한 번)
func can_join_kimjang() -> bool:
	return is_kimjang_day() and kimjang_year != GameClock.year


## 가방에서 보탤 채소(거둔 작물) 칸 순서: 많이 든 것부터.
static func veg_slots() -> Array[int]:
	var products := {}
	for c: CropData in ItemDB.crops.values():
		products[c.product_id] = true
	var out: Array[int] = []
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and products.has(it.id):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return Inventory.count_at(a) > Inventory.count_at(b))
	return out


static func veg_count() -> int:
	var n := 0
	for i in veg_slots():
		n += Inventory.count_at(i)
	return n


## 김장을 거든다. 돌려주는 것: {lines: 솔이 하는 말, toast: 알림, veg: 보탠 수, pay: 받은 돈}
func join_kimjang() -> Dictionary:
	if not can_join_kimjang():
		return {"lines": [], "toast": "", "veg": 0, "pay": 0}
	var given := 0
	var value := 0
	if veg_count() >= KIMJANG_VEG:
		for i in veg_slots():
			while given < KIMJANG_VEG and Inventory.count_at(i) > 0:
				value += Inventory.item_at(i).sell_price
				Inventory.remove_at(i, 1)
				given += 1
			if given >= KIMJANG_VEG:
				break
	var pay := roundi(value * KIMJANG_PAY / 10.0) * 10
	var pts := KIMJANG_POINTS if given > 0 else KIMJANG_POINTS_HANDS
	for id: StringName in Relationships.EVENTS.keys():
		Relationships.add_points(id, pts)
	if pay > 0:
		PlayerState.add_money(pay)
	PlayerState.energy = PlayerState.max_energy
	PlayerState.energy_changed.emit(PlayerState.energy, PlayerState.max_energy)
	kimjang_year = GameClock.year
	kimjang_count += 1
	changed.emit()
	var lines: Array[String] = []
	if given > 0:
		lines.append(tr("채소를 이렇게나요? 올해 김장은 넉넉하겠어요. 마을 살림에서 값을 조금 쳐 드릴게요."))
	else:
		lines.append(tr("채소는 넉넉해요. 소매만 걷어붙이고 배추 절이는 것 좀 거들어 줘요."))
	lines.append(tr("다 같이 버무리니 금방이네요. 자, 갓 부친 김치전 하나 드세요. 속이 따끈해질 거예요."))
	var toast := tr("김장을 거들었어요. 주민 모두와 가까워지고 기력이 가득 찼어요")
	if pay > 0:
		toast = tr("김장을 거들었어요. 채소 값 %sG, 주민 모두와 가까워지고 기력이 가득 찼어요") % Look.number(pay)
	return {"lines": lines, "toast": toast, "veg": given, "pay": pay}


# ---------------------------------------------------------------- 동지

func is_dongji_day() -> bool:
	return GameClock.season == GameClock.Season.WINTER and GameClock.day == DONGJI_DAY


## 오늘 솔에게 팥죽을 얻을 수 있는지(그해 한 번)
func can_start_dongji() -> bool:
	return is_dongji_day() and dongji_year != GameClock.year


## 솔에게 팥죽을 얻고 심부름을 받는다. 돌려주는 것: {lines, toast}
func start_dongji() -> Dictionary:
	if not can_start_dongji():
		return {"lines": [], "toast": ""}
	dongji_year = GameClock.year
	porridge_left = PORRIDGE_TO.duplicate()
	PlayerState.energy = PlayerState.max_energy
	PlayerState.energy_changed.emit(PlayerState.energy, PlayerState.max_energy)
	changed.emit()
	var names: Array[String] = []
	for id in PORRIDGE_TO:
		names.append(tr(Relationships.npc(id).display_name))
	return {"lines": [tr("동지엔 팥죽을 먹어야 겨울을 무사히 나요. 뜨거우니 천천히 드세요."),
		tr("남은 건 %s에게 한 그릇씩 갖다줄래요? 오늘 안에요.") % ", ".join(names)],
		"toast": tr("팥죽을 먹고 기력이 가득 찼어요. 팥죽 %d그릇을 날라 주세요") % PORRIDGE_TO.size()}


## 이 사람에게 건넬 팥죽이 있는지
func porridge_for(id: StringName) -> bool:
	return is_dongji_day() and porridge_left.has(id)


## 팥죽을 건넨다. 돌려주는 것: 알림 글
func give_porridge(id: StringName) -> String:
	if not porridge_for(id):
		return ""
	porridge_left.erase(id)
	Relationships.add_points(id, PORRIDGE_POINTS)
	var done := PORRIDGE_TO.size() - porridge_left.size()
	if porridge_left.is_empty():
		dongji_count += 1
		changed.emit()
		return tr("팥죽을 모두 날랐어요! 이웃들 마음이 따끈해졌어요")
	changed.emit()
	return tr("팥죽을 건넸어요 (%d/%d)") % [done, PORRIDGE_TO.size()]


func to_dict() -> Dictionary:
	var left := []
	for id in porridge_left:
		left.append(String(id))
	return {"snowman": snowman, "snowmen": snowmen_built, "kimjang_year": kimjang_year, "kimjang": kimjang_count,
		"dongji_year": dongji_year, "porridge_left": left, "dongji": dongji_count}


func from_dict(d: Dictionary) -> void:
	snowman = int(d.get("snowman", 0))
	snowmen_built = int(d.get("snowmen", 0))
	kimjang_year = int(d.get("kimjang_year", 0))
	kimjang_count = int(d.get("kimjang", 0))
	dongji_year = int(d.get("dongji_year", 0))
	porridge_left.clear()
	for id in d.get("porridge_left", []):
		porridge_left.append(StringName(id))
	dongji_count = int(d.get("dongji", 0))
	changed.emit()
