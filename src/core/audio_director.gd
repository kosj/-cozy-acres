extends Node
## 음악·환경음·효과음 재생.
## 버스 구성: Master ← Music, Ambience, SFX, UI (default_bus_layout.tres)
## 음악과 환경음은 플레이어 두 개를 번갈아 써서 교차 전환한다.
## 소리는 data/audio_manifest.csv 의 id로 부르며, 파일이 아직 없으면 조용히 넘어간다.
##
## 웹 브라우저는 사용자가 화면을 누르기 전에는 소리를 내지 않으므로,
## 첫 화면(boot)에서 탭을 받은 뒤 unlock()을 부른다.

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
	# 뒤 순서 autoload 라 다음 프레임에 잇는다.
	(func() -> void:
		var packs := get_node_or_null("/root/ContentPacks")
		if packs:
			packs.pack_ready.connect(_on_pack_ready)).call_deferred()
	for i in 2:
		_music.append(_make_player(&"Music", true))
		_amb.append(_make_player(&"Ambience", true))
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
	_preload = _paths.keys().filter(func(id: String) -> bool: return not _cache.has(id))


func _process(_delta: float) -> void:
	if _preload.is_empty():
		return
	var start := Time.get_ticks_usec()
	while not _preload.is_empty() and Time.get_ticks_usec() - start < 3000:
		_stream(_preload.pop_back())


func unlock() -> void:
	unlocked = true


func play_music(id: String, fade: float = DEFAULT_FADE) -> void:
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
func play_sfx(id: String, volume_db: float = 0.0, pitch_jitter: float = 0.06) -> void:
	var stream := _stream(id)
	if stream == null or not unlocked:
		return
	var p := _sfx[_sfx_next]
	_sfx_next = (_sfx_next + 1) % SFX_VOICES
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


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
	# 성능 재기(PerfProbe)가 긴 프레임 옆에 무엇을 읽었는지 적을 수 있게 남긴다.
	loads_this_frame.append("%s %.0fms" % [id, (Time.get_ticks_usec() - t) / 1000.0])
	return s


## long=true(배경음·환경음)는 조금씩 풀면서 튼다(PLAYBACK_TYPE_STREAM).
## 웹의 기본(Sample)은 처음 틀 때 곡 전체를 한꺼번에 풀어 브라우저에 넘겨서, 2~3분 곡 하나에 PC 브라우저 0.4초,
## 휴대폰 0.5초 멈췄고(17:00 저녁 곡, 20:00 밤 곡) 곡마다 PCM 40MB가 넘게 들었다(2026-12-09).
## 짧은 효과음은 Sample 그대로(지연이 적고 화면이 끊겨도 소리가 안 끊긴다).
func _make_player(bus: StringName, long := false) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	if long:
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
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
