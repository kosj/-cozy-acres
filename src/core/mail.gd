extends Node
## 편지함. 우체부 도담이 아침마다 농장 우체통에 편지를 넣는다.
##   - 편지 글은 data/letters.csv (id, from, title, body, title_en, body_en). from 은 주민 id 나 &"town"(마을 회관).
##     글 안의 {npc} 는 args[0] 주민 이름으로, {name} 은 반려동물 이름으로 바뀐다.
##   - 첨부(돈·물건·요리법)는 처음 열어 볼 때 받는다. 가방이 가득하면 남은 물건은 편지에 남는다.
##   - 다른 시스템이 send(id, …) 로 부친다. 기본은 다음 날 아침 도착. 같은 편지(id+args)는 한 번만 부친다.
##   - 정해진 날의 편지(축제 초대, 생일 알림, 계절 씨앗 소식 등)는 여기서 아침마다 확인해 부친다.
## 저장 대상.

signal changed

const PATH := "res://data/letters.csv"
const COLUMNS := {"ko": ["title", "body"], "en": ["title_en", "body_en"]}
## 편지별 기본 첨부: money(G), items {id: 개수}, recipe(요리법 id)
const ATTACH := {
	&"welcome": {"money": 200},
	&"season_seeds_0": {"items": {&"turnip_seeds": 5}},
	&"season_seeds_1": {"items": {&"corn_seeds": 3}},
	&"season_seeds_2": {"items": {&"eggplant_seeds": 3}},
	&"season_seeds_3": {"items": {&"wood": 10}},
	&"anniversary": {"money": 1000, "items": {&"sprinkler": 2}},
}
## 도담의 길가 선물이 오는 확률(10하트 혜택)
const MAIL_GIFT_CHANCE := 0.3
## 받아 둔 편지는 이만큼만 남긴다(오래된 읽은 편지부터 버림).
const KEEP := 40

var save_key := "mail"
## 받은 편지: {"id", "args", "day"(도착 총 날짜), "read", "attach"(아직 안 받은 첨부)}
var inbox: Array[Dictionary] = []
## 부칠 편지: {"id", "args", "day"(도착 총 날짜), "attach"}
var pending: Array[Dictionary] = []
## 부친 적 있는 편지 키(id|args)
var sent: Dictionary = {}

static var _texts: Dictionary = {}  # id -> {"from", "ko": [title, body], "en": [...]}


func _ready() -> void:
	add_to_group(&"saveable")
	EventBus.day_started.connect(func(_d: int) -> void: _morning())


# ---------------------------------------------------------------- 부치기

## 편지를 부친다. days 0 이면 바로 우체통에(오늘), 1 이면 내일 아침. 이미 부친 편지면 false.
func send(id: StringName, days := 1, args: Array = [], attach: Dictionary = {}) -> bool:
	var key := _key(id, args)
	if sent.has(key):
		return false
	sent[key] = true
	var a := attach.duplicate(true) if not attach.is_empty() else (ATTACH.get(id, {}) as Dictionary).duplicate(true)
	var letter := {"id": id, "args": args.duplicate(), "day": GameClock.total_days() + days, "attach": a}
	if days <= 0:
		_deliver(letter)
		changed.emit()
		EventBus.toast.emit(tr("우체통에 편지가 왔어요"))
	else:
		pending.append(letter)
	return true


func was_sent(id: StringName, args: Array = []) -> bool:
	return sent.has(_key(id, args))


func unread() -> int:
	return inbox.filter(func(l: Dictionary) -> bool: return not l["read"]).size()


## 편지를 연다: 읽은 것으로 하고 첨부를 받는다. 받은 것을 적은 글(없으면 "")을 돌려준다.
func open_letter(i: int) -> String:
	if i < 0 or i >= inbox.size():
		return ""
	var l: Dictionary = inbox[i]
	l["read"] = true
	var got := PackedStringArray()
	var a: Dictionary = l.get("attach", {})
	if a.has("money"):
		PlayerState.add_money(int(a["money"]))
		got.append("%sG" % Look.number(int(a["money"])))
		a.erase("money")
	if a.has("recipe"):
		var r := StringName(a["recipe"])
		if Cooking.learn(r):
			got.append(tr("요리법: %s") % Cooking.name_of(r))
		a.erase("recipe")
	var items: Dictionary = a.get("items", {})
	for item_id in items.keys():
		var want := int(items[item_id])
		var left := Inventory.add_item(StringName(item_id), want)
		var it := ItemDB.item(StringName(item_id))
		if want - left > 0:
			got.append(tr("%s %d개") % [tr(it.display_name) if it else String(item_id), want - left])
		if left > 0:
			items[item_id] = left
		else:
			items.erase(item_id)
	if items.is_empty():
		a.erase("items")
	changed.emit()
	return ", ".join(got)


## 편지에 아직 받지 못한 첨부가 남았는지
func has_attachment(i: int) -> bool:
	return i >= 0 and i < inbox.size() and not (inbox[i].get("attach", {}) as Dictionary).is_empty()


func title_of(l: Dictionary) -> String:
	return _fill(_text(l["id"])[0], l)


func body_of(l: Dictionary) -> String:
	return _fill(_text(l["id"])[1], l)


## 보낸 사람 이름(주민 이름, 또는 "마을 회관")
func from_of(l: Dictionary) -> String:
	var from := StringName(_entry(l["id"]).get("from", "town"))
	if from == &"arg":
		from = StringName(l["args"][0]) if not l["args"].is_empty() else &"town"
	if from == &"spouse":
		from = Romance.spouse
	if from == &"grandpa":
		return tr("할아버지")
	var npc := Relationships.npc(from)
	if npc:
		return tr(npc.display_name)
	return tr("들꽃 마을 회관")


func from_id(l: Dictionary) -> StringName:
	var from := StringName(_entry(l["id"]).get("from", "town"))
	if from == &"arg" and not l["args"].is_empty():
		return StringName(l["args"][0])
	if from == &"spouse":
		return Romance.spouse
	return from


## 바로 우체통에 넣는다(알림 없이, 새 게임 첫 편지처럼 곧장 펼칠 때). 넣은 칸 번호, 이미 보냈으면 -1.
func deliver_now(id: StringName, args: Array = []) -> int:
	var key := _key(id, args)
	if sent.has(key):
		return -1
	sent[key] = true
	inbox.push_front({"id": id, "args": args.duplicate(), "day": GameClock.total_days(), "read": false,
		"attach": (ATTACH.get(id, {}) as Dictionary).duplicate(true)})
	changed.emit()
	return 0


# ---------------------------------------------------------------- 아침

func _morning() -> void:
	_daily_rules()
	var today := GameClock.total_days()
	var arrived := 0
	var keep: Array[Dictionary] = []
	for l: Dictionary in pending:
		if int(l["day"]) <= today:
			_deliver(l)
			arrived += 1
		else:
			keep.append(l)
	pending = keep
	if arrived > 0:
		changed.emit()
		EventBus.toast.emit(tr("우체통에 편지가 %d통 왔어요") % arrived if arrived > 1 else tr("우체통에 편지가 왔어요"))


func _deliver(l: Dictionary) -> void:
	inbox.push_front({"id": l["id"], "args": l["args"], "day": GameClock.total_days(), "read": false, "attach": l.get("attach", {})})
	# 오래된, 읽었고 첨부도 없는 편지부터 버린다
	while inbox.size() > KEEP:
		var drop := -1
		for i in range(inbox.size() - 1, -1, -1):
			if inbox[i]["read"] and (inbox[i].get("attach", {}) as Dictionary).is_empty():
				drop = i
				break
		if drop < 0:
			break
		inbox.remove_at(drop)


## 날짜로 정해진 편지. 오늘 아침 도착하게 바로 부친다(days 0 은 알림을 따로 띄우므로 pending 에 오늘 날짜로 넣는다).
func _daily_rules() -> void:
	var today := GameClock.total_days()
	var d := GameClock.day
	var s := int(GameClock.season)
	# 둘째 날: 우체부 도담의 인사와 마을 회관의 환영 편지
	if today == 1:
		_queue_today(&"welcome")
		_queue_today(&"dodam_hello")
	# 두 번째 해부터 봄 첫날: 이장 솔의 한 해 감사 편지
	if d == 1 and s == 0 and GameClock.year >= 2:
		_queue_today(&"anniversary", [GameClock.year])
	# 넷째 주 첫날: 이장 솔의 마을 가꾸기 부탁
	if today == TownProjects.UNLOCK_DAY:
		_queue_today(&"project_intro")
	# 계절 첫날: 미라의 씨앗 소식(첫해 봄 첫날은 튜토리얼이 바쁘니 빼고)
	if d == 1 and today > 0:
		_queue_today(StringName("season_seeds_%d" % s), [GameClock.year])
	# 축제 이틀 전: 초대장
	var f := Festivals.of_season()
	if not f.is_empty() and d + 2 == int(f["day"]):
		_queue_today(StringName("festival_%s" % f["id"]), [GameClock.year])
	# 낚시 대회 이틀 전: 윤슬의 초대장(낚싯대가 있을 때)
	if s == Fishing.CONTEST_SEASON and d + 2 == Fishing.CONTEST_DAY and Fishing.rod_given:
		_queue_today(&"fish_contest", [GameClock.year])
	# 도담 10하트 혜택: 가끔 길에서 찾은 선물
	if Relationships.has_perk(&"mail_gift"):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("dodam_gift%d" % today)
		var pool := Forage.items_of(s)
		if rng.randf() < MAIL_GIFT_CHANCE and not pool.is_empty():
			var key := _key(&"dodam_gift", [today])
			if not sent.has(key):
				sent[key] = true
				pending.append({"id": &"dodam_gift", "args": [today], "day": today, "attach": {"items": {pool[rng.randi() % pool.size()]: 1}}})
	# 생일 하루 전: 마을 회관 알림
	for npc: NpcData in Relationships.npcs.values():
		if npc.birthday_season == s and npc.birthday_day == d + 1 and Relationships.has_met(npc.id):
			_queue_today(&"birthday_tomorrow", [String(npc.id), GameClock.year])


func _queue_today(id: StringName, args: Array = []) -> void:
	var key := _key(id, args)
	if sent.has(key):
		return
	sent[key] = true
	pending.append({"id": id, "args": args.duplicate(), "day": GameClock.total_days(), "attach": (ATTACH.get(id, {}) as Dictionary).duplicate(true)})


# ---------------------------------------------------------------- 글

static func _load() -> void:
	_texts.clear()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_warning("편지 파일이 없습니다: %s" % PATH)
		return
	var header := f.get_csv_line()
	var cols := {}
	for lang: String in COLUMNS:
		cols[lang] = [header.find(COLUMNS[lang][0]), header.find(COLUMNS[lang][1])]
	var col_id := header.find("id")
	var col_from := header.find("from")
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= col_from or row[col_id].is_empty():
			continue
		var e := {"from": row[col_from]}
		for lang: String in COLUMNS:
			var c: Array = cols[lang]
			var t: String = row[c[0]] if c[0] >= 0 and c[0] < row.size() else ""
			var b: String = row[c[1]] if c[1] >= 0 and c[1] < row.size() else ""
			e[lang] = [t, b.replace("\\n", "\n")]
		_texts[StringName(row[col_id])] = e


static func _entry(id: StringName) -> Dictionary:
	if _texts.is_empty():
		_load()
	return _texts.get(id, {})


## [제목, 본문] 고른 언어로(비면 한국어)
static func _text(id: StringName) -> Array:
	var e := _entry(id)
	if e.is_empty():
		return [String(id), ""]
	var lang := TranslationServer.get_locale().substr(0, 2)
	var ko: Array = e["ko"]
	var pick: Array = e.get(lang, ko)
	return [pick[0] if not String(pick[0]).is_empty() else ko[0], pick[1] if not String(pick[1]).is_empty() else ko[1]]


func _fill(text: String, l: Dictionary) -> String:
	var args: Array = l.get("args", [])
	if not args.is_empty() and args[0] is String:
		var npc := Relationships.npc(StringName(args[0]))
		if npc:
			text = text.replace("{npc}", tr(npc.display_name))
	if args.size() > 1 and text.contains("{date}"):
		var t := int(args[1])
		var per := GameClock.DAYS_PER_SEASON
		text = text.replace("{date}", tr("{season} {day}일").format({"season": GameClock.season_name((t / per) % 4), "day": t % per + 1}))
	# 낚시 대회 결과: args = [주민, cm, 물고기 id, 해, 등수 번호]
	if args.size() > 4 and text.contains("{cm}"):
		var fish := ItemDB.item(StringName(str(args[2])))
		text = text.replace("{cm}", str(int(args[1]))).replace("{fish}", tr(fish.display_name) if fish else str(args[2]))
		text = text.replace("{rank}", tr(Fishing.CONTEST_PRIZES[clampi(int(args[4]), 0, Fishing.CONTEST_PRIZES.size() - 1)][1]))
	text = text.replace("{name}", Pet.pet_name() if Pet.adopted else tr("강아지"))
	text = text.replace("{spouse}", tr(Relationships.npc(Romance.spouse).display_name) if Romance.is_married() else "")
	return Locale.josa(text)


static func _key(id: StringName, args: Array) -> String:
	return "%s|%s" % [id, "|".join(args.map(func(a: Variant) -> String: return str(a)))]


func has_letter_text(id: StringName) -> bool:
	return not _entry(id).is_empty()


# ---------------------------------------------------------------- 저장

func reset() -> void:
	inbox.clear()
	pending.clear()
	sent.clear()
	changed.emit()


func to_dict() -> Dictionary:
	return {"inbox": _plain(inbox), "pending": _plain(pending), "sent": sent.keys()}


func from_dict(d: Dictionary) -> void:
	reset()
	for l: Dictionary in d.get("inbox", []):
		inbox.append(_typed(l))
	for l: Dictionary in d.get("pending", []):
		pending.append(_typed(l))
	for k: String in d.get("sent", []):
		sent[k] = true
	changed.emit()


func _plain(list: Array[Dictionary]) -> Array:
	var out := []
	for l: Dictionary in list:
		var a: Dictionary = l.get("attach", {})
		var items := {}
		for k in a.get("items", {}):
			items[String(k)] = int(a["items"][k])
		var pa := {}
		if a.has("money"):
			pa["money"] = int(a["money"])
		if a.has("recipe"):
			pa["recipe"] = String(a["recipe"])
		if not items.is_empty():
			pa["items"] = items
		out.append({"id": String(l["id"]), "args": l["args"], "day": int(l["day"]), "read": l.get("read", false), "attach": pa})
	return out


func _typed(l: Dictionary) -> Dictionary:
	var a: Dictionary = l.get("attach", {})
	var items := {}
	for k in a.get("items", {}):
		items[StringName(k)] = int(a["items"][k])
	var ta := {}
	if a.has("money"):
		ta["money"] = int(a["money"])
	if a.has("recipe"):
		ta["recipe"] = StringName(a["recipe"])
	if not items.is_empty():
		ta["items"] = items
	# JSON 을 거치면 정수가 실수가 된다(28 → 28.0). 편지 키·글이 같도록 정수로 되돌린다.
	var args := []
	for v: Variant in l.get("args", []):
		args.append(int(v) if v is float and float(v) == floorf(v) else v)
	return {"id": StringName(l["id"]), "args": args, "day": int(l.get("day", 0)), "read": bool(l.get("read", false)), "attach": ta}
