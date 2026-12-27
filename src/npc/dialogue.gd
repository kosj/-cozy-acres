class_name Dialogue
extends RefCounted
## data/dialogue.csv 에서 대사를 고른다.
## 열: npc, key, text(한국어), text_en(영어). 고른 언어 열이 비어 있으면 한국어를 쓴다.
## 같은 npc·key 줄이 여러 개면 날짜에 따라 하나를 고른다(같은 날에는 같은 줄, 언어와 상관없이 같은 줄).
## key 종류
##   intro          처음 만났을 때
##   day            평소 인사(계절 상관없이)
##   day_s0..day_s3 그 계절에만 섞여 나오는 평소 인사(0 봄, 1 여름, 2 가을, 3 겨울)
##   rain           비 오는 날
##   h2 h4 h6 h8    하트가 그만큼 이상일 때 섞여 나오는 친한 대사
##   again          오늘 이미 이야기했을 때
##   gift_loved gift_liked gift_neutral gift_disliked   선물 반응
##   gift_done      오늘 이미 선물을 받았을 때
##   closed         (가게 주인) 영업시간이 아닐 때
##   y2, y2_s0~3    두 번째 해부터 섞여 나오는 말(지난 한 해 이야기, 두 번째로 맞는 그 계절 이야기)
##   y3             세 번째 해부터 섞여 나오는 말
##   s<계절>_d<날>   그 날짜에만 하는 말(가장 먼저 고른다). 예: s0_d13 = 봄 13일
## 글 안의 \n 은 줄바꿈으로 바뀐다.

const PATH := "res://data/dialogue.csv"

## 언어별 대사 열 이름. 없는 언어는 한국어(text)를 쓴다.
const COLUMNS := {"ko": "text", "en": "text_en"}

static var _lines: Dictionary = {}  # "npc/key" -> {"ko": PackedStringArray, "en": PackedStringArray}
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
	var cols := {}
	for lang: String in COLUMNS:
		cols[lang] = header.find(COLUMNS[lang])
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= cols["ko"] or row[col_npc].is_empty():
			continue
		var k := "%s/%s" % [row[col_npc], row[col_key]]
		var pools: Dictionary = _lines.get(k, {})
		var ko: String = row[cols["ko"]].replace("\\n", "\n")
		for lang: String in COLUMNS:
			var c: int = cols[lang]
			var text: String = row[c].replace("\\n", "\n") if c >= 0 and c < row.size() else ""
			# PackedStringArray 는 값으로 복사되므로 꺼내서 더한 뒤 다시 넣는다.
			var pool: PackedStringArray = pools.get(lang, PackedStringArray())
			pool.append(text if not text.is_empty() else ko)
			pools[lang] = pool
		_lines[k] = pools


## 그 npc·key 의 줄들(고른 언어로). lang 을 주면 그 언어로.
static func lines(npc_id: StringName, key: String, lang: String = "") -> PackedStringArray:
	if not _loaded:
		_load()
	if lang.is_empty():
		lang = TranslationServer.get_locale().substr(0, 2)
	if not COLUMNS.has(lang):
		lang = "ko"
	var pools: Dictionary = _lines.get("%s/%s" % [npc_id, key], {})
	return pools.get(lang, PackedStringArray())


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
	pool.append_array(lines(npc_id, "day_s%d" % int(GameClock.season)))
	if raining:
		# 비 오는 날은 비 대사가 나올 확률을 높인다.
		for i in 3:
			pool.append_array(lines(npc_id, "rain"))
	for h in [2, 4, 6, 8]:
		if hearts >= h:
			pool.append_array(lines(npc_id, "h%d" % h))
	# 두 번째 해부터: 지난 한 해를 돌아보는 말(두 번 넣어 자주 나오게)
	if GameClock.year >= 2:
		for i in 2:
			pool.append_array(lines(npc_id, "y2"))
			pool.append_array(lines(npc_id, "y2_s%d" % int(GameClock.season)))
	if GameClock.year >= 3:
		pool.append_array(lines(npc_id, "y3"))
	if pool.is_empty():
		return "..."
	return pool[_day_seed(npc_id, 0) % pool.size()]


static func _day_seed(npc_id: StringName, salt: int) -> int:
	var total_day := (GameClock.year - 1) * 112 + int(GameClock.season) * 28 + GameClock.day
	return absi(hash("%s:%d:%d" % [npc_id, total_day, salt]))
