extends Node
## 데이터 검사(콘텐츠 린트). 게임을 돌리지 않고 데이터끼리 맞는지만 본다. 1초 안에 끝난다.
##   godot --headless --path . res://tests/content_test.tscn
## - 아이템: 아이콘, 씨앗 → 작물, 작물 → 수확물, 상점 가격
## - 작물: 모델, 계절, 성장일
## - 주민: 대사 종류가 다 있는지, 대사 길이, 일과 표식이 마을에 있는지, 일과 시각 순서, 선물 아이템이 있는지
## - 소리: 코드와 씬이 부르는 소리 id 가 audio_manifest.csv 에 있는지

const NEED_KEYS := ["intro", "again", "gift_loved", "gift_liked", "gift_neutral", "gift_disliked", "gift_done"]
const MIN_DAY_LINES := 4
const MIN_RAIN_LINES := 1
## 대화창 한 번에 보이는 글자 수(세로 화면 기준 대략 3~4줄).
const MAX_LINE_CHARS := 130

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	# 원문(한국어) 글과 비교하므로 기기 언어와 상관없이 한국어로 돌린다.
	Locale.set_language("ko", false)
	_check_items()
	_check_crops()
	_check_npcs()
	_check_audio_ids()
	print("데이터 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("데이터 검사 통과")
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check_items() -> void:
	for id: StringName in ItemDB.items:
		var it: ItemData = ItemDB.items[id]
		_expect(it.icon != null, "아이템 %s 에 아이콘이 있다" % id)
		_expect(not it.display_name.is_empty(), "아이템 %s 에 이름이 있다" % id)
		if it.kind == ItemData.Kind.SEED:
			var c := ItemDB.crop(it.crop_id)
			_expect(c != null, "씨앗 %s 의 작물 %s 이 있다" % [id, it.crop_id])
			_expect(it.buy_price > 0, "씨앗 %s 을 상점에서 판다" % id)
			_expect(it.shop_from_day <= it.shop_until_day, "씨앗 %s 판매 기간 %d~%d일" % [id, it.shop_from_day, it.shop_until_day])
		if it.kind == ItemData.Kind.PRODUCE:
			_expect(it.sell_price > 0, "수확물 %s 을 팔 수 있다" % id)


func _check_crops() -> void:
	for id: StringName in ItemDB.crops:
		var c: CropData = ItemDB.crops[id]
		_expect(c.model != null, "작물 %s 에 다 자란 모델이 있다" % id)
		_expect(ItemDB.item(c.product_id) != null, "작물 %s 의 수확물 %s 이 있다" % [id, c.product_id])
		_expect(not c.seasons.is_empty(), "작물 %s 에 계절이 있다" % id)
		_expect(c.total_days() > 0 and c.total_days() <= 28, "작물 %s 이 한 계절 안에 자란다 (%d일)" % [id, c.total_days()])


func _check_npcs() -> void:
	var town_script: GDScript = load("res://src/world/town.gd")
	var markers: Dictionary = town_script.get_script_constant_map().get("MARKERS", {})
	_expect(not markers.is_empty(), "마을 일과 표식 목록을 읽었다")
	for id: StringName in Relationships.npcs:
		var npc: NpcData = Relationships.npcs[id]
		for key in NEED_KEYS:
			_expect(not Dialogue.lines(id, key).is_empty(), "%s 대사 %s 가 있다" % [id, key])
		# 평소 인사는 계절 상관없는 줄(day)과 그 계절 줄(day_s0~3)을 섞어 고른다. 계절마다 모자라지 않아야 한다.
		for s in 4:
			var n := Dialogue.lines(id, "day").size() + Dialogue.lines(id, "day_s%d" % s).size()
			_expect(n >= MIN_DAY_LINES, "%s 계절 %d 평소 대사 %d줄 이상 (%d)" % [id, s, MIN_DAY_LINES, n])
		_expect(Dialogue.lines(id, "rain").size() >= MIN_RAIN_LINES, "%s 비 오는 날 대사가 있다" % id)
		if npc.shop_marker != &"":
			_expect(not Dialogue.lines(id, "closed").is_empty(), "%s(가게 주인) 영업 끝 대사가 있다" % id)
		for key in ["intro", "day", "rain", "again", "h2", "h4", "h6", "h8"] + NEED_KEYS:
			for line in Dialogue.lines(id, key):
				for part in line.split("\n"):
					_expect(part.length() <= MAX_LINE_CHARS, "%s %s 대사 한 줄 %d자 이하: %s…" % [id, key, MAX_LINE_CHARS, part.substr(0, 20)])
		var greet := Dialogue.greeting(id, 0, false)
		_expect(not greet.is_empty() and greet != "...", "%s 인사말을 고를 수 있다" % id)
		# 일과
		_expect(markers.has(npc.home), "%s 집 표식 %s 이 마을에 있다" % [id, npc.home])
		for raining in [false, true]:
			var steps := npc.steps(raining)
			_expect(not steps.is_empty(), "%s 일과가 있다 (비=%s)" % [id, raining])
			var last := -1
			for s in steps:
				_expect(markers.has(s["to"]), "%s 일과 표식 %s 이 마을에 있다" % [id, s["to"]])
				_expect(int(s["t"]) >= GameClock.DAY_START_MINUTES and int(s["t"]) < GameClock.DAY_END_MINUTES, "%s 일과 시각 %d 이 하루 안" % [id, s["t"]])
				_expect(int(s["t"]) > last, "%s 일과 시각이 순서대로" % id)
				last = int(s["t"])
			if not steps.is_empty():
				_expect(steps[-1]["inside"], "%s 는 하루 끝에 집에 들어간다 (비=%s)" % [id, raining])
		if npc.shop_marker != &"":
			_expect(markers.has(npc.shop_marker), "%s 계산대 표식이 있다" % id)
		# 선물 취향
		for list in [npc.loved, npc.liked, npc.disliked]:
			for item_id in list:
				_expect(ItemDB.item(StringName(item_id)) != null, "%s 선물 취향의 %s 가 실제 아이템" % [id, item_id])
		_expect(not npc.loved.is_empty(), "%s 에게 아주 좋아하는 선물이 있다" % id)


## 코드·씬에서 문자열로 부르는 소리 id 가 목록에 있는지.
func _check_audio_ids() -> void:
	var manifest := {}
	var f := FileAccess.open("res://data/audio_manifest.csv", FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() > 0 and not row[0].is_empty():
			manifest[row[0]] = true
	var re := RegEx.new()
	re.compile("(?:play_(?:sfx|ui|music|ambience)\\(|(?:music|ambience) = )\"([a-z0-9_]+)\"")
	var used := {}
	for path in _files("res://src", ".gd") + _files("res://scenes", ".tscn"):
		var text := FileAccess.get_file_as_string(path)
		for m in re.search_all(text):
			used[m.get_string(1)] = path
	# 반응별 목소리 표처럼 사전에 적힌 id
	var dict_re := RegEx.new()
	# &"ui_accept" 같은 입력 동작 이름(StringName)은 빼고 문자열만 본다.
	dict_re.compile("(?<!&)\"((?:vo|sfx|ui|amb|mus)_[a-z0-9_]+)\"")
	for path in _files("res://src", ".gd"):
		for m in dict_re.search_all(FileAccess.get_file_as_string(path)):
			used[m.get_string(1)] = path
	_expect(used.size() > 10, "소리 id 를 코드에서 찾았다 (%d개)" % used.size())
	for id: String in used:
		_expect(manifest.has(id), "소리 %s (%s) 가 audio_manifest.csv 에 있다" % [id, used[id]])


func _files(dir: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_files(dir.path_join(sub), ext))
	return out


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		print("  FAIL  " + what)
		_failures.append(what)
