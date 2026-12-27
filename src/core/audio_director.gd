extends Node
## 음악·환경음·효과음 재생.
## 버스 구성: Master ← Music, Ambience, SFX, UI (default_bus_layout.tres)
## 음악과 환경음은 플레이어 두 개를 번갈아 써서 교차 전환한다.
## 소리는 data/audio_manifest.csv 의 id로 부르며, 파일이 아직 없으면 조용히 넘어간다.
##
## 웹 브라우저는 사용자가 화면을 누르기 전에는 소리를 내지 않으므로,
## 첫 화면(boot)에서 탭을 받은 뒤 unlock()을 부른다.
##
## 웹(스레드 없는 빌드)에서 소리 내는 법(2026-12-11, 참고: Godot "Web export in 4.3" 글):
## - 배경음: 웹 첫 화면(web/shell.html)의 window.cozyMusic 이 브라우저 <audio> 로 music/*.mp3 를 받아 가며 튼다.
##   Godot 의 Stream 재생은 메인 스레드에서 프레임마다 섞어서 프레임이 늦으면 소리가 끊기고, 기본 Sample 재생은
##   처음 틀 때 곡 전체를 풀어 0.4~0.5초 멈춘다. 배경음 파일은 게임 묶음(.pck)에 넣지 않고 빌드 옆 music/ 에 둔다.
## - 효과음·UI음·환경음: 웹 기본 Sample(브라우저 Web Audio 가 따로 튼다, 화면이 늦어도 안 끊김).
##   처음 틀 때 Sample 로 바꾸는(풀어 넘기는) 시간이 걸리므로, 불러오기 카드가 떠 있는 동안 미리 바꿔 둔다
##   (register_pending_samples, World 가 부른다).

const MANIFEST_PATH := "res://data/audio_manifest.csv"
const SFX_VOICES := 12
const DEFAULT_FADE := 2.0

var unlocked: bool = false

var _paths: Dictionary = {}  # id -> res:// 경로
var _cache: Dictionary = {}  # id -> AudioStream
var _music: Array[AudioStreamPlayer] = []
var _amb: Array[AudioStreamPlayer] = []
var _music_idx := 0
var _amb_idx := 0
var _music_id := ""
## 지금 배경음을 튼 시각(ms). 성능 재기에서 소리가 밀리지 않고 나오는지 볼 때 쓴다.
var music_started_ms := 0
var _amb_id := ""
var _sfx: Array[AudioStreamPlayer] = []
var _ui: AudioStreamPlayer
var _sfx_next := 0
## 미리 불러 둘 소리 id(첫 화면에서 조금씩). 처음 나는 소리마다 파일을 읽느라 멈칫하지 않게 한다.
var _preload: Array = []
## 웹: 배경음을 브라우저 <audio>(window.cozyMusic)로 트는가
var web_music := false
var _web_gain := -1.0
var _web_gain_t := 0.0
## 웹: 불러왔지만 아직 Sample 로 바꾸지 않은 소리 id(불러오기 카드가 뜰 때 바꾼다)
var _unregistered: Array[String] = []


## 메뉴의 소리 묶음: 효과음(효과·UI), 배경음(음악·환경음). 버스 기본 크기(default_bus_layout)에 곱한다.
const GROUPS := {"sfx": [&"SFX", &"UI"], "bg": [&"Music", &"Ambience"]}
var _bus_base_db := {}


func _ready() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(float(Settings.read("volume", 0.8)), 0.0001, 1.0)))
	for group: String in GROUPS:
		for bus: StringName in GROUPS[group]:
			var idx := AudioServer.get_bus_index(bus)
			if idx >= 0:
				_bus_base_db[bus] = AudioServer.get_bus_volume_db(idx)
		_apply_group(group)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_manifest()
	if OS.has_feature("web"):
		web_music = bool(JavaScriptBridge.eval("!!window.cozyMusic", true))
	# 뒤 순서 autoload 라 다음 프레임에 잇는다.
	(func() -> void:
		var packs := get_node_or_null("/root/ContentPacks")
		if packs:
			packs.pack_ready.connect(_on_pack_ready)).call_deferred()
	for i in 2:
		_music.append(_make_player(&"Music"))
		_amb.append(_make_player(&"Ambience"))
	for i in SFX_VOICES:
		_sfx.append(_make_player(&"SFX"))
	_ui = _make_player(&"UI")


## 목록의 소리를 모두 조금씩 미리 불러 둔다(한 프레임에 3ms 까지). 아직 받지 않은 묶음의 소리는 건너뛴다.
## 웹: 마을 묶음(나머지 배경음 포함)이 도착하면 그 소리들도 조금씩 미리 읽는다.
func _on_pack_ready(_id: StringName) -> void:
	preload_all()


## 이번 프레임에 읽은 소리(id와 걸린 시간). PerfProbe가 읽고 비운다.
var loads_this_frame: PackedStringArray = []


func preload_all() -> void:
	_preload = _paths.keys().filter(func(id: String) -> bool: return not _cache.has(id) and not _is_web_music(id))


func _process(delta: float) -> void:
	if web_music:
		_sync_web_volume(delta)
	if _preload.is_empty():
		# 웹: 첫 화면(아직 장소가 없을 때)에서는 효과음을 한 프레임에 하나씩 Sample 로 바꿔 둔다(작아서 몇 ms).
		# 게임 중에 받은 소리는 다음 불러오기 카드 때 바꾼다(register_pending_samples).
		# 환경음(긴 소리, 0.1초 넘게 걸린다)은 불러오기 카드 때로 미룬다.
		if OS.has_feature("web") and World.current_scene() == null:
			for i in range(_unregistered.size() - 1, -1, -1):
				if _unregistered[i].begins_with("amb_"):
					continue
				var s: AudioStream = _cache.get(_unregistered[i])
				_unregistered.remove_at(i)
				if s and not AudioServer.is_stream_registered_as_sample(s):
					AudioServer.register_stream_as_sample(s)
				break
		return
	var start := Time.get_ticks_usec()
	while not _preload.is_empty() and Time.get_ticks_usec() - start < 3000:
		_stream(_preload.pop_back())


## 웹: 배경음 id 는 게임 묶음에 없고 브라우저가 직접 받는다
func _is_web_music(id: String) -> bool:
	return web_music and id.begins_with("mus_")


## 웹: Master·Music 버스 크기(설정 슬라이더·끄기)를 브라우저 배경음에 옮긴다(0.25초마다).
func _sync_web_volume(delta: float) -> void:
	_web_gain_t -= delta
	if _web_gain_t > 0.0:
		return
	_web_gain_t = 0.25
	var music := AudioServer.get_bus_index(&"Music")
	var g := 0.0
	if not AudioServer.is_bus_mute(0) and (music < 0 or not AudioServer.is_bus_mute(music)):
		g = db_to_linear(AudioServer.get_bus_volume_db(0) + (AudioServer.get_bus_volume_db(music) if music >= 0 else 0.0))
	if absf(g - _web_gain) > 0.001:
		_web_gain = g
		JavaScriptBridge.eval("window.cozyMusic.setVolume(%f)" % g, true)


## 웹: 불러온 효과음·환경음을 Sample 로 바꿔 둔다(한 번에 다). 불러오기 카드가 떠 있을 때 부른다.
## 바꾸지 않은 소리는 처음 틀 때 바뀌며 그 프레임이 멈칫한다(환경음 하나에 휴대폰 0.1~0.2초).
func register_pending_samples() -> void:
	if not OS.has_feature("web"):
		return
	# 아직 안 읽은 소리도 지금 읽는다(카드가 가리고 있으니 멈춰도 괜찮다).
	for id: String in _preload:
		_stream(id)
	_preload.clear()
	var t := Time.get_ticks_usec()
	var n := 0
	for id in _unregistered:
		var s: AudioStream = _cache.get(id)
		if s and not AudioServer.is_stream_registered_as_sample(s):
			AudioServer.register_stream_as_sample(s)
			n += 1
	_unregistered.clear()
	if n > 0:
		print("[AudioDirector] 소리 %d개를 미리 Sample 로 바꿈 %.0fms" % [n, (Time.get_ticks_usec() - t) / 1000.0])


func unlock() -> void:
	unlocked = true


func play_music(id: String, fade: float = DEFAULT_FADE) -> void:
	if web_music:
		if id == _music_id:
			return
		var path: String = _paths.get(id, "")
		if path.is_empty():
			return
		_music_id = id
		music_started_ms = Time.get_ticks_msec()
		JavaScriptBridge.eval("window.cozyMusic.play(%s, %f)" % [JSON.stringify("music/" + path.get_file()), fade], true)
		return
	# 같은 곡이 이미 나오면 그대로. 파일이 아직 없어(웹 마을 묶음을 받는 중) 못 틀었으면 다음에 다시 시도한다.
	if id == _music_id and _music[_music_idx].playing:
		return
	_music_id = id
	_music_idx = _crossfade(_music, _music_idx, id, fade)
	music_started_ms = Time.get_ticks_msec()


func play_ambience(id: String, fade: float = DEFAULT_FADE) -> void:
	if id == _amb_id:
		return
	_amb_id = id
	_amb_idx = _crossfade(_amb, _amb_idx, id, fade)


## 효과음. pitch_jitter로 같은 소리를 반복할 때 단조로움을 줄인다.
func play_sfx(id: String, volume_db: float = 0.0, pitch_jitter: float = 0.06, pitch: float = 1.0) -> void:
	var stream := _stream(id)
	if stream == null or not unlocked:
		return
	var p := _sfx[_sfx_next]
	_sfx_next = (_sfx_next + 1) % SFX_VOICES
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_jitter, pitch_jitter))
	p.play()


## 주민의 목소리(인사·감탄). 같은 소리를 주민마다 다른 높이로 낸다.
func play_voice(id: String, npc: NpcData, volume_db: float = -3.0) -> void:
	play_sfx(id, volume_db, 0.04, npc.voice_pitch if npc else 1.0)


## 대화 글이 찍힐 때 나는 한 글자 웅얼거림. 글자의 모음을 따라간다(모음이 없는 글자면 조용하다).
func say_letter(letter: String, npc: NpcData) -> void:
	var v := vowel_of(letter)
	if v != "":
		play_sfx("vo_say_%s" % v, SAY_DB, 0.05, npc.voice_pitch if npc else 1.0)


const SAY_DB := -7.0
## 한글 가운뎃소리 21개(ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ) → 가까운 소리 다섯
const JUNG := "aeaeoeoeoaeeouoeiuuii"


static func vowel_of(letter: String) -> String:
	if letter.is_empty():
		return ""
	var code := letter.unicode_at(0)
	if code >= 0xAC00 and code <= 0xD7A3:
		return JUNG[((code - 0xAC00) / 28) % 21]
	var low := letter.to_lower()
	return low if low in ["a", "e", "i", "o", "u"] else ("i" if low == "y" else "")


func play_ui(id: String) -> void:
	var stream := _stream(id)
	if stream == null or not unlocked:
		return
	_ui.stream = stream
	_ui.play()


## 전체 소리 크기(0~1). 메뉴에서 바꾸고 설정에 남긴다.
func set_master_volume(linear: float) -> void:
	Settings.write("volume", linear)
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(linear, 0.0001, 1.0)))
	AudioServer.set_bus_mute(0, linear <= 0.001)


func master_volume() -> float:
	return float(Settings.read("volume", 0.8))


## 효과음("sfx")·배경음("bg") 크기(0~1). 설정에 남긴다.
func set_group_volume(group: String, linear: float) -> void:
	Settings.write("vol_" + group, linear)
	_apply_group(group)


func group_volume(group: String) -> float:
	return float(Settings.read("vol_" + group, 1.0))


func _apply_group(group: String) -> void:
	var v := group_volume(group)
	for bus: StringName in GROUPS[group]:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		AudioServer.set_bus_volume_db(idx, float(_bus_base_db.get(bus, 0.0)) + linear_to_db(clampf(v, 0.0001, 1.0)))
		AudioServer.set_bus_mute(idx, v <= 0.001)


func set_bus_volume(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.0001, 1.0)))


func _crossfade(players: Array[AudioStreamPlayer], current: int, id: String, fade: float) -> int:
	var old := players[current]
	var next_idx := (current + 1) % players.size()
	var new := players[next_idx]
	if old.playing:
		var t_out := create_tween()
		t_out.tween_property(old, "volume_db", -60.0, fade)
		t_out.tween_callback(old.stop)
	var stream := _stream(id)
	if stream == null or not unlocked:
		return next_idx
	new.stream = stream
	new.volume_db = -60.0
	var t := Time.get_ticks_usec()
	new.play()
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	if ms >= 5.0:
		loads_this_frame.append("틀기 %s %.0fms" % [id, ms])  # notr (성능 기록용)
	create_tween().tween_property(new, "volume_db", 0.0, fade)
	return next_idx


func _stream(id: String) -> AudioStream:
	if id.is_empty():
		return null
	if _cache.has(id):
		return _cache[id]
	var path: String = _paths.get(id, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var t := Time.get_ticks_usec()
	var s := load(path) as AudioStream
	_cache[id] = s
	if OS.has_feature("web") and s:
		_unregistered.append(id)
	# 성능 재기(PerfProbe)가 긴 프레임 옆에 무엇을 읽었는지 적을 수 있게 남긴다.
	loads_this_frame.append("%s %.0fms" % [id, (Time.get_ticks_usec() - t) / 1000.0])
	return s


## 재생 방식은 기본값: 웹은 Sample(브라우저가 따로 튼다), PC 는 Stream(소리 스레드).
## 2026-12-09 에 웹 배경음·환경음을 Stream 으로 바꿨다가, 스레드 없는 웹에서 프레임이 늦으면 소리가 끊겨 되돌렸다.
func _make_player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _load_manifest() -> void:
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return
	var header := f.get_csv_line()
	var id_col := header.find("id")
	var file_col := header.find("file")
	if id_col < 0 or file_col < 0:
		push_warning("audio_manifest.csv 에 id 또는 file 열이 없습니다")
		return
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= maxi(id_col, file_col) or row[id_col].is_empty():
			continue
		_paths[row[id_col]] = "res://assets/audio/" + row[file_col]
