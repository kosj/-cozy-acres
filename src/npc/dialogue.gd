class_name Dialogue
extends RefCounted
## data/dialogue.csv 에서 대사를 고른다.
## 열: npc, key, text. 같은 npc·key 줄이 여러 개면 날짜에 따라 하나를 고른다(같은 날에는 같은 줄).
## key 종류
##   intro          처음 만났을 때
##   day            평소 인사(봄 아무 날)
##   rain           비 오는 날
##   h2 h4 h6 h8    하트가 그만큼 이상일 때 섞여 나오는 친한 대사
##   again          오늘 이미 이야기했을 때
##   gift_loved gift_liked gift_neutral gift_disliked   선물 반응
##   gift_done      오늘 이미 선물을 받았을 때
##   closed         (가게 주인) 영업시간이 아닐 때
##   s<계절>_d<날>   그 날짜에만 하는 말(가장 먼저 고른다). 예: s0_d13 = 봄 13일
## 글 안의 \n 은 줄바꿈으로 바뀐다.

const PATH := "res://data/dialogue.csv"

static var _lines: Dictionary = {}  # "npc/key" -> PackedStringArray
static var _loaded := false


static func _load() -> void:
	_loaded = true
	_lines.clear()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_warning("대사 파일이 없습니다: %s" % PATH)
		return
	var header := f.get_csv_line()
	var col_npc := header.find("npc")
	var col_key := header.find("key")
	var col_text := header.find("text")
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= col_text or row[col_npc].is_empty():
			continue
		var k := "%s/%s" % [row[col_npc], row[col_key]]
		# PackedStringArray 는 값으로 복사되므로 꺼내서 더한 뒤 다시 넣는다.
		var pool: PackedStringArray = _lines.get(k, PackedStringArray())
		pool.append(row[col_text].replace("\\n", "\n"))
		_lines[k] = pool


static func lines(npc_id: StringName, key: String) -> PackedStringArray:
	if not _loaded:
		_load()
	return _lines.get("%s/%s" % [npc_id, key], PackedStringArray())


## key 의 줄 하나를 날짜로 정해 고른다. 없으면 빈 문자열.
static func pick(npc_id: StringName, key: String, salt: int = 0) -> String:
	var pool := lines(npc_id, key)
	if pool.is_empty():
		return ""
	return pool[_day_seed(npc_id, salt) % pool.size()]


## 오늘의 첫 대화. 비 오는 날 대사와 친해진 만큼의 대사를 평소 대사에 섞어 고른다.
static func greeting(npc_id: StringName, hearts: int, raining: bool) -> String:
	var dated := lines(npc_id, "s%d_d%d" % [int(GameClock.season), GameClock.day])
	if not dated.is_empty():
		return dated[_day_seed(npc_id, 0) % dated.size()]
	var pool := PackedStringArray()
	pool.append_array(lines(npc_id, "day"))
	if raining:
		# 비 오는 날은 비 대사가 나올 확률을 높인다.
		for i in 3:
			pool.append_array(lines(npc_id, "rain"))
	for h in [2, 4, 6, 8]:
		if hearts >= h:
			pool.append_array(lines(npc_id, "h%d" % h))
	if pool.is_empty():
		return "..."
	return pool[_day_seed(npc_id, 0) % pool.size()]


static func _day_seed(npc_id: StringName, salt: int) -> int:
	var total_day := (GameClock.year - 1) * 112 + int(GameClock.season) * 28 + GameClock.day
	return absi(hash("%s:%d:%d" % [npc_id, total_day, salt]))
