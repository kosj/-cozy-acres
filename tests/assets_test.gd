extends Node
## 에셋 검사: 배포해도 되는 파일만 들어 있는지, 저작권 표시가 빠지지 않았는지, 글꼴에 모든 글자가 있는지.
##   godot --headless --path . res://tests/assets_test.tscn
## - assets/ 의 모든 파일이 docs/licenses.md 표에 있다(출처·라이선스를 적지 않은 파일은 실패).
## - 글꼴마다 라이선스 글이 옆에 있고, 웹·윈도우 빌드에 함께 들어간다(export 필터).
## - 게임 안 라이선스 화면에 글꼴·엔진·VARCO 표시와 라이선스 전문이 있다.
## - 게임에 나오는 모든 글(한국어 원문, 영어 번역, 대사)의 글자가 글꼴에 있다(줄인 글꼴에서 빠진 글자 찾기).
## - 리소스 UID(.import·.uid)가 겹치지 않는다(겹치면 내보낸 빌드에서 다른 그림이 불릴 수 있다).
## - 코드가 부르는 소리 id 가 audio_manifest.csv 에 있고, 파일이 있는 id 는 불러와진다. 환경음은 반복한다.

const MANIFEST := "res://docs/licenses.md"
const SKIP_EXT := ["import", "uid"]
const SKIP_NAMES := [".gitkeep", ".gdignore"]

var _failures: PackedStringArray = []
var _checks := 0


func _all_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_all_files(dir.path_join(sub)))
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	return out


## .import 의 uid= 줄과 .uid 파일 내용을 모은다.
func _collect_uids(dir: String, uids: Dictionary, dupes: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_collect_uids(dir.path_join(sub), uids, dupes)
	for f in DirAccess.get_files_at(dir):
		var path := dir.path_join(f)
		var uid := ""
		if f.ends_with(".uid"):
			uid = FileAccess.get_file_as_string(path).strip_edges()
		elif f.ends_with(".import"):
			for line in FileAccess.get_file_as_string(path).split("\n"):
				if line.begins_with("uid="):
					uid = line.trim_prefix("uid=").trim_prefix("\"").trim_suffix("\"")
		if uid.is_empty():
			continue
		if uids.has(uid):
			dupes.append("%s = %s" % [path.get_file(), uids[uid].get_file()])
		uids[uid] = path


func _ready() -> void:
	Locale.set_language("ko", false)
	var patterns := _manifest_patterns()
	_expect(patterns.size() >= 5, "라이선스 표를 읽었다 (%d줄)" % patterns.size())
	var files := PackedStringArray()
	_walk("res://assets", files)
	files.append("icon.svg")
	files.append("icon.ico")
	var missing := PackedStringArray()
	for f in files:
		if not _matches(f, patterns):
			missing.append(f)
	_expect(missing.is_empty(), "assets/의 파일 %d개가 모두 라이선스 표에 있다%s" % [files.size(), "" if missing.is_empty() else " — 없음: " + ", ".join(missing)])

	# 글꼴마다 라이선스 글
	for f in files:
		if f.get_extension() in ["ttf", "otf", "woff", "woff2"]:
			var family := f.get_file().get_basename().split("-")[0]
			var lic := "res://assets/fonts/%s-OFL.txt" % family
			_expect(FileAccess.file_exists(lic), "%s 의 라이선스 글 %s" % [f.get_file(), lic.get_file()])

	# 빌드에 라이선스 글이 들어간다
	var presets := ConfigFile.new()
	presets.load("res://export_presets.cfg")
	for section in presets.get_sections():
		if not section.begins_with("preset.") or section.ends_with(".options"):
			continue
		var name: String = presets.get_value(section, "name", "")
		if presets.get_value(section, "export_filter", "") != "all_resources":
			continue
		var include: String = presets.get_value(section, "include_filter", "")
		_expect(include.contains("assets/fonts/*.txt"), "%s 빌드에 글꼴 라이선스 글이 들어간다" % name)

	# 웹 기본 묶음에서 뺀 파일은 모두 마을 묶음에 들어간다(빠지면 웹에서만 마을 창문 불빛 같은 것이 사라진다).
	var web_excl := PackedStringArray()
	var town_files := {}
	for section in presets.get_sections():
		if section.ends_with(".options"):
			continue
		match str(presets.get_value(section, "name", "")):
			"Web":
				for pat in str(presets.get_value(section, "exclude_filter", "")).split(","):
					if pat.strip_edges().begins_with("assets/"):
						web_excl.append(pat.strip_edges())
			"Web Town Pack":
				for f: String in presets.get_value(section, "export_files", PackedStringArray()):
					town_files[f] = true
					for dep in ResourceLoader.get_dependencies(f):
						town_files[dep.get_slice("::", dep.get_slice_count("::") - 1)] = true
	var missing_town := PackedStringArray()
	for f in _all_files("res://assets"):
		if f.ends_with(".import") or f.ends_with(".uid"):
			continue
		var rel := f.trim_prefix("res://")
		# 배경음은 묶음 대신 빌드 옆 music/ 에 둔다(브라우저 <audio> 가 받는다, src/core/audio_director.gd).
		if rel.begins_with("assets/audio/music/"):
			continue
		for pat in web_excl:
			if rel.match(pat) and not town_files.has(f) and not missing_town.has(rel):
				missing_town.append(rel)
	_expect(web_excl.size() > 5 and missing_town.is_empty(), "웹에서 뺀 파일이 모두 마을 묶음에 있다%s" % ("" if missing_town.is_empty() else " — 빠짐: " + ", ".join(missing_town)))
	# 농장 씬(과 그 스크립트가 preload 하는 것)은 마을 묶음 없이 떠야 한다(웹은 농장에서 시작하고 마을 묶음은 나중에 받는다).
	var farm_deps := {}
	_collect_deps("res://scenes/farm.tscn", farm_deps)
	var farm_town := PackedStringArray()
	for f: String in farm_deps:
		for pat in web_excl:
			if f.trim_prefix("res://").match(pat) and not farm_town.has(f):
				farm_town.append(f)
	_expect(farm_deps.size() > 10 and farm_town.is_empty(), "농장 씬이 마을 묶음 파일에 기대지 않는다 (의존 %d개)%s" % [farm_deps.size(), "" if farm_town.is_empty() else " — " + ", ".join(farm_town)])

	# 리소스 UID 가 겹치지 않는다
	var uids := {}
	var dupes := PackedStringArray()
	for dir in ["res://assets", "res://src", "res://scenes", "res://data"]:
		_collect_uids(dir, uids, dupes)
	_expect(uids.size() > 50 and dupes.is_empty(), "리소스 UID %d개가 겹치지 않는다%s" % [uids.size(), "" if dupes.is_empty() else " — 겹침: " + ", ".join(dupes)])

	# 대신 보여 줄 언어가 ko·ja·zh 등이면 Godot이 ICU 줄바꿈 자료(4.6MB)를 웹 빌드에 넣는다(docs/localization.md).
	var fallback := str(ProjectSettings.get_setting("internationalization/locale/fallback", "")).get_slice("_", 0)
	_expect(not fallback in ["my", "zh", "ja", "ko", "km", "lo", "th"] and not ProjectSettings.get_setting("internationalization/locale/include_text_server_data", false), "웹 빌드에 ICU 줄바꿈 자료를 넣지 않는다 (fallback '%s')" % fallback)

	# 게임 안 라이선스 화면
	var text := Credits.build_text()
	for need in ["Gaegu", "Gowun Dodum", "SIL Open Font License", "VARCO 3D", "Godot Engine", "FreeType"]:
		_expect(text.contains(need), "라이선스 화면에 '%s'" % need)
	_expect(text.contains(Engine.get_license_text().strip_edges().split("\n")[0]), "라이선스 화면에 Godot 라이선스 전문")
	for f in Credits.FONT_LICENSES:
		var body := FileAccess.get_file_as_string(f[2]).strip_edges()
		_expect(not body.is_empty() and text.contains(body.split("\n")[0]) and text.contains("PERMISSION & CONDITIONS"), "라이선스 화면에 %s OFL 전문" % f[0])

	_check_glyphs()
	_check_audio()

	print("에셋 검사 %d개 중 실패 %d" % [_checks, _failures.size()])
	for f in _failures:
		print("  FAIL  ", f)
	print("에셋 검사 통과" if _failures.is_empty() else "에셋 검사 실패")
	get_tree().quit(0 if _failures.is_empty() else 1)


## 게임 글의 모든 글자가 본문 글꼴이나 손글씨 글꼴(서로 대신해 준다)에 있는지.
func _check_glyphs() -> void:
	var body: Font = (Look.BODY as FontVariation).base_font
	var hand: Font = (Look.HAND as FontVariation).base_font
	var texts := PackedStringArray()
	for po in DirAccess.get_files_at("res://locale/en"):
		if po.get_extension() == "po":
			texts.append_array(_po_strings("res://locale/en/" + po))
	# 코드에 직접 쓴 글자(▼, ×, … 등). 개발자만 보는 기록(print, push_*) 줄은 뺀다.
	var literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	for path in _gd_files("res://src"):
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var code := line.strip_edges()
			if code.begins_with("#") or code.begins_with("print") or code.begins_with("push_") or code.contains("print(") or code.contains("printerr("):
				continue
			for m in literal.search_all(line):
				texts.append(m.get_string(1))
	var csv := FileAccess.open("res://data/dialogue.csv", FileAccess.READ)
	while csv and not csv.eof_reached():
		texts.append_array(csv.get_csv_line())
	for id: StringName in Relationships.npcs:
		var npc := Relationships.npc(id)
		texts.append(npc.display_name)
		texts.append(npc.role)
	var missing := {}
	var hand_only := {}
	for t in texts:
		for i in t.length():
			var ch := t.unicode_at(i)
			if ch < 32:
				continue
			var in_body := body.has_char(ch)
			var in_hand := hand.has_char(ch)
			if not in_body and not in_hand:
				missing[String.chr(ch)] = t
			elif not in_hand and ch >= 0xAC00 and ch <= 0xD7A3:
				hand_only[String.chr(ch)] = true
	var sample := PackedStringArray()
	for ch: String in missing:
		sample.append("'%s' (%s)" % [ch, missing[ch].left(24)])
	_expect(missing.is_empty(), "게임 글 %d개의 글자가 모두 글꼴에 있다%s" % [texts.size(), "" if missing.is_empty() else " — 없음: " + ", ".join(sample)])
	if not hand_only.is_empty():
		print("  참고: 손글씨 글꼴에 없어 본문 글꼴로 대신 그리는 한글 %d자" % hand_only.size())


static func _gd_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir + "/" + d))
	return out


static func _po_strings(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var current := ""
	var open := false
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.begins_with("msgid ") or line.begins_with("msgstr "):
			if open:
				out.append(current)
			current = line.substr(line.find("\"") + 1).trim_suffix("\"").c_unescape()
			open = true
		elif line.begins_with("\"") and open:
			current += line.trim_prefix("\"").trim_suffix("\"").c_unescape()
		elif line.is_empty() and open:
			out.append(current)
			open = false
	if open:
		out.append(current)
	return out


static func _manifest_patterns() -> PackedStringArray:
	var out := PackedStringArray()
	var re := RegEx.create_from_string("`([^`]+)`")
	for line in FileAccess.get_file_as_string(MANIFEST).split("\n"):
		if not line.begins_with("| `"):
			continue
		var first := line.split("|")[1]
		for m in re.search_all(first):
			out.append(m.get_string(1))
	return out


static func _matches(path: String, patterns: PackedStringArray) -> bool:
	for p in patterns:
		if path.match(p):
			return true
	return false


## 효과음 파일(16비트 모노 WAV)을 재 본다: 무음이거나, 누르고 한참 뒤에야 들리거나, 혼자 너무 크면 그 까닭을 돌려준다.
## 귀로 듣지 않으면 모르는 문제라 수치로 지킨다(우체통 소리가 무음인 채로 나간 적이 있다).
func _check_wav(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""  # 내보낸 게임 안에는 원본이 없다
	var bytes := f.get_buffer(f.get_length())
	var rate := bytes.decode_u32(24)
	var at := 12
	while at + 8 < bytes.size() and bytes.slice(at, at + 4).get_string_from_ascii() != "data":
		at += 8 + bytes.decode_u32(at + 4)
	at += 8
	var n := (bytes.size() - at) / 2
	var peak := 0
	for i in n:
		peak = maxi(peak, absi(bytes.decode_s16(at + i * 2)))
	if peak < 330:  # -40 dB
		return "무음"
	var onset := n
	var loudest := 0.0
	var sum := 0.0
	var step := rate / 20
	for i in n:
		var v := bytes.decode_s16(at + i * 2)
		if onset == n and absi(v) > peak / 5:
			onset = i
		sum += (v / 32768.0) ** 2
		if i % step == step - 1:
			loudest = maxf(loudest, sum / step)
			sum = 0.0
	if onset > rate * 0.15 and not path.get_file().begins_with("sfx_tree_fall"):
		return "%.2f초 늦게 들림" % (float(onset) / rate)
	if 10.0 * log(loudest + 1e-9) / log(10.0) > -7.0:
		return "너무 큼"
	return ""


func _check_audio() -> void:
	var f := FileAccess.open("res://data/audio_manifest.csv", FileAccess.READ)
	var head := f.get_csv_line()
	var ids := {}
	var with_file := 0
	var bad := PackedStringArray()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < head.size() or row[0].is_empty():
			continue
		var path := "res://assets/audio/" + row[head.find("file")]
		ids[row[0]] = path
		if ResourceLoader.exists(path):
			with_file += 1
			var s := load(path) as AudioStream
			if s == null:
				bad.append(row[0])
			elif row[head.find("loop")] == "1" and s is AudioStreamOggVorbis and not (s as AudioStreamOggVorbis).loop:
				bad.append(row[0] + "(반복 안 됨)")
			var wav_bad := _check_wav(path) if path.ends_with(".wav") else ""
			if wav_bad != "":
				bad.append("%s(%s)" % [row[0], wav_bad])
	_expect(bad.is_empty(), "소리 파일 %d개를 불러온다%s" % [with_file, "" if bad.is_empty() else " — 문제: " + ", ".join(bad)])
	# 코드에 적힌 소리 id(발소리는 sfx_step_<바닥>_<a|b|c>)
	var used := PackedStringArray()
	var re := RegEx.create_from_string("play_(?:sfx|ui|ambience|music)\\(\"([a-z0-9_]+)\"")
	var src := PackedStringArray()
	_walk("res://src", src)
	for p in src:
		if p.get_extension() != "gd":
			continue
		for m in re.search_all(FileAccess.get_file_as_string(p)):
			used.append(m.get_string(1))
	for floor_kind in ["grass", "dirt", "stone"]:
		for v in ["a", "b", "c"]:
			used.append("sfx_step_%s_%s" % [floor_kind, v])
	for v in ["a", "e", "i", "o", "u"]:
		used.append("vo_say_%s" % v)
	_expect([AudioDirector.vowel_of("안"), AudioDirector.vowel_of("녕"), AudioDirector.vowel_of("희"), AudioDirector.vowel_of("E"), AudioDirector.vowel_of("!"), AudioDirector.vowel_of(" ")] == ["a", "o", "i", "e", "", ""], "글자에서 모음을 읽는다(한글·영어)")
	var unknown := PackedStringArray()
	var silent := PackedStringArray()
	for id in used:
		if not ids.has(id):
			unknown.append(id)
		elif not ResourceLoader.exists(ids[id]) and not id.begins_with("mus_"):
			silent.append(id)
	_expect(unknown.is_empty(), "코드가 부르는 소리 id 가 목록에 있다%s" % ["" if unknown.is_empty() else " — 없음: " + ", ".join(unknown)])
	_expect(silent.is_empty(), "코드가 부르는 효과음·목소리는 파일이 있다(음악 제외)%s" % ["" if silent.is_empty() else " — 없음: " + ", ".join(silent)])


func _walk(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in SKIP_EXT or f in SKIP_NAMES:
			continue
		out.append((dir + "/" + f).trim_prefix("res://"))
	for d in DirAccess.get_directories_at(dir):
		_walk(dir + "/" + d, out)


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)


## 리소스가 기대는 파일을 끝까지 따라간다. 스크립트는 글에서 preload/load 경로와 쓰는 전역 클래스(class_name)도 따라간다
## (ResourceLoader.get_dependencies 는 스크립트의 preload 를 알려 주지 않는다).
func _collect_deps(path: String, out: Dictionary) -> void:
	if out.has(path) or not ResourceLoader.exists(path):
		return
	out[path] = true
	var next: Array[String] = []
	for dep in ResourceLoader.get_dependencies(path):
		next.append(dep.get_slice("::", dep.get_slice_count("::") - 1))
	if path.ends_with(".gd"):
		var src := FileAccess.get_file_as_string(path)
		var re := RegEx.create_from_string("(?:preload|load)\\(\"(res://[^\"]+)\"\\)")
		for m in re.search_all(src):
			next.append(m.get_string(1))
		if _classes.is_empty():
			for c: Dictionary in ProjectSettings.get_global_class_list():
				_classes[str(c["class"])] = str(c["path"])
		for cls: String in _classes:
			if src.contains(cls) and RegEx.create_from_string("\\b%s\\b" % cls).search(src):
				next.append(_classes[cls])
	for p in next:
		if p.begins_with("uid://"):
			var id := ResourceUID.text_to_id(p)
			p = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
		if p.begins_with("res://"):
			_collect_deps(p, out)


var _classes := {}
