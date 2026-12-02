extends Node
## 번역 검사. 화면에 보이는 한국어 글마다 영어 번역이 있는지, 형식 자리(%s, {name})가 맞는지 본다.
##   godot --headless --path . res://tests/i18n_test.tscn
## 글을 모으는 규칙은 tools/i18n/extract.py 와 같다:
##   src/**/*.gd    한글이 든 문자열(주석, push_warning/push_error/print/printerr/print_rich/assert 줄,
##                  @export_group 줄, "# notr" 를 붙인 줄 제외)
##   scenes/**/*.tscn  text / prompt / tooltip_text / placeholder_text
##   data/**/*.tres    display_name / role / description
## 대사(data/dialogue.csv)는 줄마다 text_en 이 있는지, 줄바꿈 수가 같은지 본다.
## 빠진 번역은 "파일:줄: 원문" 으로 늘어놓는다. 영어는 locale/en/*.po 에 더한다.

## 영어 대사 한 줄 길이 상한(대화창 3~4줄). 한국어보다 글자가 많아서 따로 둔다.
const MAX_EN_LINE_CHARS := 240

var _hangul := RegEx.create_from_string("[가-힣]")
var _skip_line := RegEx.create_from_string("\\b(push_warning|push_error|printerr|print_rich|print|assert)\\s*\\(|@export_(group|subgroup|category)|#\\s*notr\\b")
var _scene_keys := RegEx.create_from_string("^(text|prompt|tooltip_text|placeholder_text) = \"((?:[^\"\\\\]|\\\\.)*)\"\\s*$")
var _data_keys := RegEx.create_from_string("^(display_name|role|description) = \"((?:[^\"\\\\]|\\\\.)*)\"\\s*$")
var _placeholders := RegEx.create_from_string("%[-0-9.]*[sdif%]|\\{[a-z_]+\\}")

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	var found := _collect()
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var missing := PackedStringArray()
	for msgid: String in found:
		_checks += 1
		var en: String = TranslationServer.translate(msgid)
		if en == msgid:
			missing.append("%s: %s" % [found[msgid], msgid.c_escape()])
			continue
		var a := _placeholder_list(msgid)
		var b := _placeholder_list(en)
		if a != b:
			_fail("형식 자리가 다르다 %s: %s → %s (%s / %s)" % [found[msgid], msgid.c_escape(), en.c_escape(), a, b])
	_check_runtime_english()
	TranslationServer.set_locale(before)
	_check_po_conflicts()
	_check_dialogue()
	print("번역 검사: 글 %d개, 영어 빠짐 %d개" % [found.size(), missing.size()])
	for m in missing:
		print("  MISSING  " + m)
		_failures.append(m)
	print("번역 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("번역 검사 통과")
	get_tree().quit(0 if _failures.is_empty() else 1)


## 같은 원문이 여러 PO 파일에 있으면 번역도 같아야 한다(다르면 Godot이 아무거나 고른다).
func _check_po_conflicts() -> void:
	var seen := {}
	var re := RegEx.create_from_string("msgid \"((?:[^\"\\\\]|\\\\.)*)\"\nmsgstr \"((?:[^\"\\\\]|\\\\.)*)\"")
	for po in DirAccess.get_files_at("res://locale/en"):
		if po.get_extension() != "po":
			continue
		for m in re.search_all(FileAccess.get_file_as_string("res://locale/en/" + po)):
			var id := m.get_string(1)
			if id.is_empty():
				continue
			_checks += 1
			if seen.has(id) and seen[id][0] != m.get_string(2):
				_fail("같은 원문의 번역이 다르다: %s → %s (%s) / %s (%s)" % [id, seen[id][0], seen[id][1], m.get_string(2), po])
			seen[id] = [m.get_string(2), po]


## 화면 글 원문 -> 처음 나온 곳("파일:줄")
func _collect() -> Dictionary:
	var found := {}
	for path in _files("res://src", ".gd"):
		var no := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			no += 1
			if line.strip_edges().begins_with("#") or _skip_line.search(line):
				continue
			for s in _gd_strings(line):
				_add(found, s, path, no)
	for spec in [["res://scenes", ".tscn", _scene_keys], ["res://data", ".tres", _data_keys]]:
		for path in _files(spec[0], spec[1]):
			var no := 0
			for line in FileAccess.get_file_as_string(path).split("\n"):
				no += 1
				var m: RegExMatch = (spec[2] as RegEx).search(line)
				if m:
					_add(found, _unescape(m.get_string(2)), path, no)
	return found


func _add(found: Dictionary, msgid: String, path: String, no: int) -> void:
	if _hangul.search(msgid) and not found.has(msgid):
		found[msgid] = "%s:%d" % [path.trim_prefix("res://"), no]


## 한 줄에서 주석 앞까지의 "..." 문자열. &"" (StringName), ^"" (NodePath) 는 뺀다.
func _gd_strings(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	var i := 0
	var n := line.length()
	while i < n:
		var c := line[i]
		if c == "#":
			break
		if c == "\"" or c == "'":
			var j := i + 1
			while j < n and line[j] != c:
				j += 2 if line[j] == "\\" else 1
			var prefix := line[i - 1] if i > 0 else ""
			if prefix != "&" and prefix != "^":
				out.append(_unescape(line.substr(i + 1, j - i - 1)))
			i = j + 1
			continue
		i += 1
	return out


func _unescape(s: String) -> String:
	return s.c_unescape()


func _placeholder_list(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	for m in _placeholders.search_all(s):
		out.append(m.get_string())
	# {name} 자리는 순서가 바뀌어도 된다(영어 어순).
	var named := PackedStringArray()
	var positional := PackedStringArray()
	for p in out:
		if p.begins_with("{"):
			named.append(p)
		else:
			positional.append(p)
	named.sort()
	positional.append_array(named)
	return positional


## 영어로 바꾸면 날짜·요일·날씨·대사가 실제로 영어로 나오는지.
func _check_runtime_english() -> void:
	var day := GameClock.day
	var season := GameClock.season
	GameClock.day = 5
	GameClock.season = GameClock.Season.SPRING
	_expect(GameClock.format_date() == "Spring 5, Year %d" % GameClock.year, "영어 날짜 (%s)" % GameClock.format_date())
	_expect(GameClock.season_name() == "Spring", "영어 계절 (%s)" % GameClock.season_name())
	_expect(World.weekday() == "Fri" and World.weekday_index() == 4, "5일은 금요일 (%s, %d)" % [World.weekday(), World.weekday_index()])
	_expect(World.weather_name(World.RAIN) == "Rain", "영어 날씨 (%s)" % World.weather_name(World.RAIN))
	for id: StringName in Relationships.npcs:
		var line := Dialogue.pick(id, "intro")
		_expect(not line.is_empty() and _hangul.search(line) == null, "%s 첫 대사가 영어 (%s)" % [id, line.left(30)])
		_expect(Dialogue.lines(id, "intro", "ko")[0] != line, "%s 한국어 대사는 따로 남아 있다" % id)
	GameClock.day = day
	GameClock.season = season


func _check_dialogue() -> void:
	var f := FileAccess.open(Dialogue.PATH, FileAccess.READ)
	if f == null:
		_fail("대사 파일이 없다")
		return
	var header := f.get_csv_line()
	var col_ko := header.find("text")
	var col_en := header.find("text_en")
	_expect(col_en >= 0, "대사 파일에 text_en 열이 있다")
	if col_en < 0:
		return
	var row_no := 1
	while not f.eof_reached():
		var row := f.get_csv_line()
		row_no += 1
		if row.size() < 2 or row[0].is_empty():
			continue
		var where := "data/dialogue.csv:%d %s/%s" % [row_no, row[0], row[1]]
		var ko := row[col_ko]
		var en := row[col_en] if row.size() > col_en else ""
		_expect(not en.strip_edges().is_empty(), "영어 대사가 있다 (%s)" % where)
		if en.is_empty():
			continue
		_expect(_hangul.search(en) == null, "영어 대사에 한글이 없다 (%s)" % where)
		_expect(ko.count("\\n") == en.count("\\n"), "줄바꿈 수가 같다 (%s)" % where)
		_expect(en.length() <= MAX_EN_LINE_CHARS, "영어 대사가 %d자 이하 (%s: %d자)" % [MAX_EN_LINE_CHARS, where, en.length()])


func _files(dir: String, ext: String) -> PackedStringArray:
	var out := PackedStringArray()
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
		_fail(what)


func _fail(what: String) -> void:
	print("  FAIL  " + what)
	_failures.append(what)
