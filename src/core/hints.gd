extends Node
## 한 번만 뜨는 도움말: 처음 겪는 일이 생길 때 그 자리에서 짧게 알려 준다(튜토리얼이 끝난 뒤의 새 기능).
## 이미 본 도움말은 저장한다.

const TEXTS := {
	&"bag_overflow": "핫바가 가득 찼어요. 왼쪽 위 '가방'에서 칸을 바꿀 수 있어요",
	&"forage_near": "반짝이는 산나물·열매는 주울 수 있어요. 먹거나 팔거나 선물해요",
	&"chest": "집 앞 보관 상자에 물건을 맡겨 둘 수 있어요",
	&"summer": "여름이에요! 봄 작물은 시들었어요. 잡화점에 여름 씨앗이 들어왔어요",
	&"fall": "가을이에요! 잡화점에 가을 씨앗이 들어왔어요",
	&"winter": "겨울에는 바깥 밭이 쉬어요. 온실이 있으면 겨울에도 농사지을 수 있어요. 눈사람을 만들고, 9일 김장 날에는 솔을 거들어 보세요",
	&"greenhouse": "돈이 꽤 모였네요. 바우에게 맡기면 농장 북쪽 낡은 온실을 다시 세워 줘요(사계절 농사)",
	&"hold": "버튼을 누른 채 걸으면 다음 칸도 이어서 해요(갈기, 물 주기, 심기, 수확)",
	&"sprinkler": "나무와 돌이 모였네요. 바우에게 가면 스프링클러를 만들어 줘요",
}

## 해도 아무 일이 없는 일을 했을 때 왜 안 되는지 알려 주는 말. 처음 한 번, 그 뒤로는 NUDGE_EVERY 번 헛손질할 때마다 다시.
## {slot} 은 그 도구가 든 핫바 칸("3번 칸 "). 가방에 넣어 두었으면 빈다.
const NUDGES := {
	&"twig": ["나뭇가지는 {slot}도끼로 치워요. 나무를 얻어요", &"axe"],
	&"stone": ["돌은 {slot}곡괭이로 부숴요. 돌도 쓸 데가 있어요", &"pickaxe"],
	&"wet": ["이미 촉촉해요. 물은 하루에 한 번이면 돼요", &""],
	&"untilled": ["물은 괭이로 간 땅에 줘요", &""],
}
const NUDGE_EVERY := 4

var save_key := "hints"
var shown: Dictionary = {}
## 도구를 한 칸씩 눌러 쓴 횟수. HOLD_AFTER 번이면 누르고 있어도 된다고 알려 준다(이미 그렇게 하고 있으면 Player 가 본 것으로 친다).
var _taps := 0
var _nudged := {}  # NUDGES id → 헛손질한 횟수
const HOLD_AFTER := 6


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	EventBus.season_changed.connect(_on_season)
	Inventory.changed.connect(_on_inventory)
	EventBus.money_changed.connect(_on_money)
	EventBus.tool_used.connect(func(tool: int, _cell: Vector2i, ok: bool) -> void:
		if ok and tool >= 0 and not shown.has(&"hold"):
			_taps += 1
			if _taps >= HOLD_AFTER:
				show(&"hold"))


func reset() -> void:
	shown.clear()
	_nudged.clear()
	_taps = 0


## 아직 안 본 도움말이면 띄운다. 띄웠으면 true.
func show(id: StringName) -> bool:
	if shown.has(id) or not TEXTS.has(id) or not GameClock.running:
		return false
	shown[id] = true
	EventBus.toast.emit(tr(TEXTS[id]))
	AudioDirector.play_ui("ui_notify")
	return true


## 헛손질했다. 알려 줬으면 true.
func nudge(id: StringName) -> bool:
	var n: int = _nudged.get(id, 0)
	_nudged[id] = n + 1
	if n % NUDGE_EVERY != 0 or not GameClock.running:
		return false
	var slot := ""
	for i in Inventory.HOTBAR_SIZE:
		var it := Inventory.item_at(i)
		if it != null and it.id == NUDGES[id][1]:
			slot = tr("%d번 칸 ") % (i + 1)
	EventBus.toast.emit(tr(NUDGES[id][0]).format({"slot": slot}))
	return true


func _on_season(season: int) -> void:
	match season:
		GameClock.Season.SUMMER:
			show(&"summer")
		GameClock.Season.FALL:
			show(&"fall")
		GameClock.Season.WINTER:
			show(&"winter")


## 온실 값의 절반이 모이면 한 번 알려 준다(지을 목표가 생기게).
func _on_money(amount: int) -> void:
	if not shown.has(&"greenhouse") and not Buildings.is_built(Buildings.GREENHOUSE) and not Buildings.is_pending(Buildings.GREENHOUSE) \
			and amount >= int(Buildings.LIST[Buildings.GREENHOUSE]["cost"]) / 2:
		show(&"greenhouse")


func _on_inventory() -> void:
	if not GameClock.running:
		return
	if not shown.has(&"bag_overflow"):
		for i in range(Inventory.HOTBAR_SIZE, Inventory.SIZE):
			var it := Inventory.item_at(i)
			if it != null and it.kind != ItemData.Kind.MATERIAL:
				show(&"bag_overflow")
				break
	if not shown.has(&"sprinkler") and Inventory.count_of(&"wood") >= 5 and Inventory.count_of(&"stone") >= 5 and Relationships.has_met(&"bau"):
		show(&"sprinkler")


func to_dict() -> Dictionary:
	return {"shown": shown.keys().map(func(k: StringName) -> String: return String(k))}


func from_dict(d: Dictionary) -> void:
	shown.clear()
	for k: String in d.get("shown", []):
		shown[StringName(k)] = true
