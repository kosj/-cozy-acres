class_name PerfProbe
extends Node
## 끊김 재기(진짜 기기용). 주소에 ?autostart&probe=150 을 붙여 열면(웹) 또는 -- --probe=150(PC) 으로 띄우면
## 봇이 그 초 동안 걷고, 도구를 쓰고, 마을을 오가며(시계 6배) 놀고, 프레임마다 걸린 시간을 잰다.
## 오래 걸린 프레임에는 그때 일어난 일(EventBus 신호, 봇 행동)과 그 프레임에 처음 화면에 들어온 그림을 붙인다.
## 처음 화면에 들어온 그림과 겹치는 끊김은 대개 셰이더를 처음 컴파일하는 것이다(WebGL·휴대폰).
## 끝나면 콘솔에 [Probe] 줄을 찍고, 웹이면 window.__cozyProbe 에 JSON 으로도 남긴다. 소리는 끈다.
## 화면이 어두운 이동 중 프레임은 따로 센다(플레이어에게 보이지 않는 끊김).
## 주소에 &ab 를 붙이면(PC는 --ab) 제자리에 선 채 설정을 하나씩 끄고 켜며 무엇이 프레임을 잡아먹는지 비교한다.
##   기본 → 그림자 끔 → 빛 번짐·계단 펴기 끔 → 3D 해상도 0.7배 → 풀 숨김 → 기본(다시)

const LONG_MS := 50.0
## 시작 직후(첫 장소를 막 읽고 셰이더를 데우는 동안)는 재지 않는다
const WARMUP_SEC := 2.0
const MOVES := [&"move_left", &"move_right", &"move_up", &"move_down"]

var seconds := 150.0
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _last := 0
var _frames: PackedFloat32Array = []
var _spikes: Array[Dictionary] = []
var _tags: PackedStringArray = []
var _held: StringName = &""
var _hold_left := 0.0
var _cooldown := 0.0
var _next_travel := 30.0
## 아직 화면에 들어온 적 없는 그림(장소가 바뀌면 다시 모은다), 이미 본 그림 종류
var _unseen: Array[VisualInstance3D] = []
var _seen_kinds := {}
var _scene: Node
var _new_now: PackedStringArray = []
var _done := false
## 휴대폰에서도 볼 수 있게 화면에 남은 시간과 결과를 띄운다(콘솔을 못 여는 기기용).
var _layer: CanvasLayer
var _status: Label
## 비교 모드: 단계 이름, 단계별 프레임 시간, 지금 단계(-1 이면 아직)
const AB_PHASES := ["기본", "그림자 끔", "빛 번짐·계단 펴기 끔", "3D 해상도 0.7배", "풀 숨김", "기본(다시)"]  # notr (보고서는 개발용)
## 단계가 바뀐 직후 이 시간(초)은 버린다(셰이더·그림자 지도 다시 만들기)
const AB_SETTLE := 1.0
var ab := false
var _ab_frames: Array[PackedFloat32Array] = []
var _ab_phase := -1
var _ab_phase_t := 0.0
var _ab_saved := {}
## 프레임마다 스크립트·물리에 쓴 시간(ms)과 그리기 정보
var _script_ms: PackedFloat32Array = []
var _draws := 0
var _prims := 0
var _quality_log: PackedStringArray = []
## 창이 뒤로 가거나 가려진 동안의 프레임(브라우저가 멈추거나 1초에 한 번만 그린다)은 따로 센다.
var _away := false
var _away_frames := 0
var _away_ms := 0.0


## 주소나 명령줄에 probe 가 있으면 초 수, 없으면 0
static func requested_seconds() -> float:
	if OS.has_feature("web"):
		var q := str(JavaScriptBridge.eval("window.location.search", true))
		var m := RegEx.create_from_string("probe(?:=(\\d+))?").search(q)
		if m:
			return float(m.get_string(1)) if not m.get_string(1).is_empty() else 150.0
		return 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe"):
			var v := a.trim_prefix("--probe").trim_prefix("=")
			return float(v) if not v.is_empty() else 150.0
	return 0.0


## 주소의 &clock=1659 처럼 시작 시각(시분)을 정한다(시간 바뀌는 순간 재기용). 없으면 -1
static func requested_clock() -> int:
	if not OS.has_feature("web"):
		return -1
	var m := RegEx.create_from_string("[?&]clock=(\\d{3,4})").search(str(JavaScriptBridge.eval("window.location.search", true)))
	if m == null:
		return -1
	var v := int(m.get_string(1))
	return (v / 100) * 60 + v % 100


static func requested_ab() -> bool:
	if OS.has_feature("web"):
		return RegEx.create_from_string("[?&]ab(?:[=&]|$)").search(str(JavaScriptBridge.eval("window.location.search", true))) != null
	return "--ab" in OS.get_cmdline_user_args()


func _ready() -> void:
	name = "PerfProbe"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1 << 30
	_rng.seed = 3
	AudioServer.set_bus_mute(0, true)
	for s in EventBus.get_signal_list():
		var sig: String = s["name"]
		EventBus.connect(sig, _on_event.bind(sig))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){if(window.__caAwayN!==undefined)return;window.__caAwayN=0;document.addEventListener('visibilitychange',function(){if(document.hidden)window.__caAwayN++;});})()", true)
	ab = ab or requested_ab()
	_clock = requested_clock()
	GameClock.game_minutes_per_second = GameClock.default_speed() * (1.0 if ab else 6.0)
	# 긴 프레임의 원인 찾기: 이번 프레임에 새로 생긴 노드 종류
	get_tree().node_added.connect(func(n: Node) -> void:
		if _t >= WARMUP_SEC and not _done and not (n is Control) and _tags.size() < 24:
			var k := "+" + n.get_class()
			if not _tags.has(k):
				_tags.append(k))
	Quality.scale_changed.connect(func(sc: float) -> void:
		_quality_log.append("%.0f초 3D %.2f배" % [_t, sc]))  # notr
	EventBus.quality_changed.connect(func(p: int) -> void:
		_quality_log.append("%.0f초 %s %.2f배" % [_t, Quality.NAMES.find_key(p), get_viewport().scaling_3d_scale]))  # notr
	if ab:
		# 비교하는 동안 자동 화질 낮추기가 끼어들지 않게 한다.
		_ab_saved["auto"] = Quality.auto_adjust
		Quality.auto_adjust = false
		for i in AB_PHASES.size():
			_ab_frames.append(PackedFloat32Array())
	_last = Time.get_ticks_usec()
	print("[Probe] 시작: %.0f초" % seconds)
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_status = Look.hand("", Look.SIZE_M, Look.INK)
	_status.add_theme_color_override("font_outline_color", Look.PAGE)
	_status.add_theme_constant_override("outline_size", 6)
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status.position.y = 8.0
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_status)


func _on_event(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
	for v in [d, c, b, a]:
		if v is String:
			_tags.append(v)
			return


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_away = true


## 이 긴 프레임 동안 창이 뒤로 가거나 포커스를 잃었는가
func _was_away() -> bool:
	if _away:
		return true
	if OS.has_feature("web"):
		# 지금도 가려져 있으면 -1, 아니면 가려졌던 횟수
		var n := int(JavaScriptBridge.eval("document.hidden?-1:(window.__caAwayN||0)", true))
		if n < 0:
			return true
		if n != _away_seen:
			_away_seen = n
			return true
	return false


var _away_seen := 0
var _clock := -1


func _process(delta: float) -> void:
	if _done:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	# 창이 가려졌거나, 브라우저가 1초에 한 번만 그린 프레임(앱 안 브라우저는 포커스가 채팅창으로 가면
	# hidden 표시 없이 이렇게 늦춘다: 노트북 측정에서 1007~1010ms가 줄지어 나왔다)
	var throttled := ms >= 980.0 and ms <= 1060.0
	if ms > Quality.AWAY_DT * 1000.0 and (throttled or _was_away()):
		# 자리 비움: 기기 속도가 아니니 기록에서 뺀다(측정 시간도 흐르지 않는다).
		_away = false
		_away_frames += 1
		_away_ms += ms
		_tags = PackedStringArray()
		AudioDirector.loads_this_frame.clear()
		return
	_away = false
	_watch_new()
	if _t < WARMUP_SEC:
		_t += delta
		_tags = PackedStringArray()
		_new_now = PackedStringArray()
		AudioDirector.loads_this_frame.clear()
		_bot(delta)
		return
	if _clock >= 0:
		GameClock.minutes = _clock
		_clock = -1
	_frames.append(ms)
	for l in AudioDirector.loads_this_frame:
		_tags.append("소리 " + l)  # notr
	AudioDirector.loads_this_frame.clear()
	_script_ms.append((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	if ab:
		_ab_step(delta, ms)
	if ms >= LONG_MS and _frames.size() > 3:
		_spikes.append({"t": snappedf(_t, 0.01), "ms": snappedf(ms, 0.1), "loc": String(World.location),
			"clock": "%02d:%02d" % [GameClock.minutes / 60, GameClock.minutes % 60],
			"dark": World.is_busy(), "tags": ",".join(_tags), "new": ",".join(_new_now.slice(0, 6)), "new_n": _new_now.size()})
	_tags = PackedStringArray()
	_new_now = PackedStringArray()
	_t += delta
	if _status and Engine.get_process_frames() % 15 == 0:
		_status.text = tr("성능 재는 중 · %d초 남음 · 화면을 만지지 마세요") % ceili(seconds - _t)
		_status.reset_size()
		_status.position.x = (_layer.get_viewport().get_visible_rect().size.x - _status.size.x) * 0.5
	if _t >= seconds:
		_finish()
		return
	if Engine.get_process_frames() % 30 == 0:
		_draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_prims = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	if not ab:
		_bot(delta)


## 비교 모드: 시간에 맞춰 단계를 바꾸고, 자리 잡은 뒤의 프레임 시간을 그 단계에 모은다.
func _ab_step(delta: float, ms: float) -> void:
	var span := (seconds - WARMUP_SEC) / AB_PHASES.size()
	var phase := clampi(int((_t - WARMUP_SEC) / span), 0, AB_PHASES.size() - 1)
	if phase != _ab_phase:
		_ab_set(_ab_phase, false)
		_ab_phase = phase
		_ab_phase_t = 0.0
		_ab_set(phase, true)
		return
	_ab_phase_t += delta
	if _ab_phase_t >= AB_SETTLE:
		_ab_frames[phase].append(ms)


## 단계 하나의 설정을 끄거나(on=true) 되돌린다(on=false).
func _ab_set(phase: int, on: bool) -> void:
	var scene := World.current_scene()
	if phase < 0 or not is_instance_valid(scene):
		return
	var vp := get_viewport()
	match phase:
		1:
			for l: DirectionalLight3D in scene.find_children("*", "DirectionalLight3D", true, false):
				if on:
					_ab_saved[l] = l.shadow_enabled
					l.shadow_enabled = false
				elif _ab_saved.has(l):
					l.shadow_enabled = _ab_saved[l]
		2:
			for we: WorldEnvironment in scene.find_children("*", "WorldEnvironment", true, false):
				if we.environment == null:
					continue
				if on:
					_ab_saved["glow"] = we.environment.glow_enabled
					we.environment.glow_enabled = false
				else:
					we.environment.glow_enabled = _ab_saved.get("glow", we.environment.glow_enabled)
			if on:
				_ab_saved["msaa"] = vp.msaa_3d
				vp.msaa_3d = Viewport.MSAA_DISABLED
			else:
				vp.msaa_3d = _ab_saved.get("msaa", vp.msaa_3d)
		3:
			if on:
				_ab_saved["scale"] = vp.scaling_3d_scale
				vp.scaling_3d_scale = maxf(vp.scaling_3d_scale * 0.7, 0.25)
			else:
				vp.scaling_3d_scale = _ab_saved.get("scale", vp.scaling_3d_scale)
		4:
			for g: MultiMeshInstance3D in scene.find_children("*", "MultiMeshInstance3D", true, false):
				if String(g.name).to_lower().contains("grass") or String(g.get_parent().name).to_lower().contains("grass"):
					if on:
						_ab_saved[g] = g.visible
						g.visible = false
					elif _ab_saved.has(g):
						g.visible = _ab_saved[g]


static func _median(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var v := a.duplicate()
	v.sort()
	return v[v.size() / 2]


static func _pct(a: PackedFloat32Array, q: float) -> float:
	if a.is_empty():
		return 0.0
	var v := a.duplicate()
	v.sort()
	return v[mini(int(v.size() * q), v.size() - 1)]


## 이번 프레임에 처음 화면(카메라 시야)에 들어온 그림 종류를 모은다.
func _watch_new() -> void:
	var scene := World.current_scene()
	if scene != _scene:
		_scene = scene
		_unseen.clear()
		if is_instance_valid(scene):
			for n in scene.find_children("*", "VisualInstance3D", true, false):
				_unseen.append(n)
	var cam := get_viewport().get_camera_3d()
	if cam == null or _unseen.is_empty():
		return
	var planes := cam.get_frustum()
	var i := 0
	while i < _unseen.size():
		var v := _unseen[i]
		if not is_instance_valid(v):
			_unseen.remove_at(i)
			continue
		if v.is_visible_in_tree() and _in_view(v.get_global_transform() * v.get_aabb(), planes):
			var kind := _kind(v)
			if not _seen_kinds.has(kind):
				_seen_kinds[kind] = true
				_new_now.append(kind)
			_unseen.remove_at(i)
			continue
		i += 1


static func _in_view(box: AABB, planes: Array[Plane]) -> bool:
	for p in planes:
		# 상자 꼭짓점 중 평면 안쪽(법선 반대)에 있는 것이 하나도 없으면 밖이다.
		var c := box.get_center()
		var e := box.size * 0.5
		var r := absf(p.normal.x) * e.x + absf(p.normal.y) * e.y + absf(p.normal.z) * e.z
		if p.distance_to(c) > r:
			return false
	return true


## 그림 종류: 메시(또는 재질) 이름. 같은 재질을 쓰는 것끼리는 셰이더를 함께 쓴다.
static func _kind(v: VisualInstance3D) -> String:
	var mesh: Mesh = null
	if v is MeshInstance3D:
		mesh = (v as MeshInstance3D).mesh
	elif v is MultiMeshInstance3D and (v as MultiMeshInstance3D).multimesh:
		mesh = (v as MultiMeshInstance3D).multimesh.mesh
	elif v is CPUParticles3D:
		mesh = (v as CPUParticles3D).mesh
	var label := v.get_class()
	if mesh:
		var mat: Material = null
		if v is GeometryInstance3D:
			mat = (v as GeometryInstance3D).material_override
		if mat == null and mesh.get_surface_count() > 0:
			mat = mesh.surface_get_material(0)
		label += ":" + (mat.resource_path.get_file() if mat and not mat.resource_path.is_empty() else (mat.get_class() if mat else "-"))
		label += ":" + (mesh.resource_path.get_file() if not mesh.resource_path.is_empty() else String(v.name))
	else:
		label += ":" + String(v.name)
	return label


func _bot(delta: float) -> void:
	if World.is_busy() or get_tree().paused and not _dialog_open():
		return
	if _dialog_open():
		var dialogs := get_tree().get_first_node_in_group(&"dialogs")
		if dialogs.get("_talk_label") != null:
			dialogs.call("_advance")
		else:
			dialogs.emit_signal(&"_chosen", -1)
			dialogs.emit_signal(&"_closed", false)
			dialogs.emit_signal(&"_menu_closed", null)
		return
	var scene := World.current_scene()
	var player := scene.get_node_or_null("Player") as Player if is_instance_valid(scene) else null
	if player == null:
		return
	var pack := ContentPacks.pack_for_location(&"town")
	var town_ok := pack == &"" or ContentPacks.is_ready(pack)
	if _t >= _next_travel and (World.location != &"farm" or town_ok):
		_next_travel = _t + _rng.randf_range(30.0, 40.0)
		_tags.append("bot:travel")
		World.travel(&"town" if World.location == &"farm" else &"farm", &"from_farm" if World.location == &"farm" else &"from_town")
		return
	if _held != &"":
		_hold_left -= delta
		if _hold_left <= 0.0:
			Input.action_release(_held)
			_held = &""
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = _rng.randf_range(0.4, 1.2)
	var r := _rng.randf()
	if r < 0.55:
		if _held != &"":
			Input.action_release(_held)
		_held = MOVES[_rng.randi_range(0, 3)]
		_hold_left = _rng.randf_range(0.6, 2.2)
		Input.action_press(_held)
		var loc := scene as Location
		if loc and not loc.bounds.grow(-3.0).has_point(Vector2(player.global_position.x, player.global_position.z)):
			var c := loc.bounds.get_center()
			player.global_position = Vector3(c.x, 0.05, c.y)
	elif r < 0.7:
		Inventory.select(_rng.randi_range(0, 4))
	elif r < 0.9:
		player.use_tool()
		_tags.append("bot:use")
	else:
		player.interact()
		_tags.append("bot:interact")


func _dialog_open() -> bool:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	return dialogs != null and dialogs.call("is_open")


func _finish() -> void:
	_done = true
	if _held != &"":
		Input.action_release(_held)
	if ab:
		_ab_set(_ab_phase, false)
		Quality.auto_adjust = _ab_saved.get("auto", Quality.auto_adjust)
	var v := _frames.duplicate()
	v.sort()
	var n := v.size()
	if n == 0:
		v.append(0.0)
		n = 1
	var playing := _spikes.filter(func(s: Dictionary) -> bool: return not s["dark"])
	var with_new := playing.filter(func(s: Dictionary) -> bool: return s["new_n"] > 0)
	var summary := {
		"seconds": seconds, "frames": n, "fps": n / maxf(_t - WARMUP_SEC, 0.001),
		"median_ms": v[n / 2], "p95_ms": v[int(n * 0.95)], "p99_ms": v[int(n * 0.99)], "max_ms": v[n - 1],
		"long": _spikes.size(), "long_playing": playing.size(), "long_with_new": with_new.size(),
		"kinds_seen": _seen_kinds.size(), "renderer": RenderingServer.get_video_adapter_name(),
		"spikes": _spikes,
		"script_ms": _median(_script_ms), "script_p95_ms": _pct(_script_ms, 0.95),
		"draws": _draws, "prims": _prims, "quality_log": _quality_log,
		"away_frames": _away_frames, "away_sec": _away_ms / 1000.0,
	}
	if ab:
		var phases := []
		for i in AB_PHASES.size():
			phases.append({"name": AB_PHASES[i], "frames": _ab_frames[i].size(),
				"median_ms": _median(_ab_frames[i]), "p95_ms": _pct(_ab_frames[i], 0.95)})
		summary["ab"] = phases
	for line in _ab_lines(summary):
		print("[Probe] " + line)
	if AudioDirector.web_music:
		print("[Probe] 배경음 %s 브라우저 %s" % [AudioDirector._music_id, str(JavaScriptBridge.eval("window.cozyMusic.state()", true))])
	else:
		var mp: AudioStreamPlayer = AudioDirector._music[AudioDirector._music_idx]
		print("[Probe] 배경음 %s 재생 중 %s, 위치 %.1f초 / 튼 뒤 %.1f초, 소리 켜짐 %s" % [AudioDirector._music_id, mp.playing, mp.get_playback_position(), (Time.get_ticks_msec() - AudioDirector.music_started_ms) / 1000.0, AudioDirector.unlocked])
	print("[Probe] 끝: 프레임 %d개(%.0ffps), 중앙 %.1fms, 99%% %.1fms, 최대 %.0fms, %.0fms 넘은 프레임 %d개(플레이 중 %d, 그중 처음 보인 그림과 겹침 %d)" % [
		n, summary["fps"], summary["median_ms"], summary["p99_ms"], summary["max_ms"], LONG_MS, _spikes.size(), playing.size(), with_new.size()])
	var top := playing.duplicate()
	top.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	for s: Dictionary in top.slice(0, 25):
		print("[Probe] %6.0fms %6.1fs %s %s 신호[%s] 처음보임(%d)[%s]" % [s["ms"], s["t"], s["loc"], s["clock"], s["tags"], s["new_n"], s["new"]])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__cozyProbe = %s;" % JSON.stringify(JSON.stringify(summary)), true)
	_show_result(summary, top.slice(0, 5))
	AudioServer.set_bus_mute(0, false)
	GameClock.game_minutes_per_second = GameClock.default_speed()
	if not OS.has_feature("web") and DisplayServer.get_name() == "headless":
		get_tree().quit(0)


## 클립보드에 넣는다. 웹은 브라우저마다 막는 길이 달라서(앱 안 브라우저·iframe) 숨긴 글상자 + execCommand 로 먼저 하고,
## 안 되면 navigator.clipboard 를 쓴다. 성공 여부를 돌려준다(웹에서 비동기 쪽은 성공으로 친다).
static func copy_text(text: String) -> bool:
	if not OS.has_feature("web"):
		DisplayServer.clipboard_set(text)
		return true
	var js := "(function(t){try{var a=document.createElement('textarea');a.value=t;a.setAttribute('readonly','');a.style.position='fixed';a.style.opacity='0';document.body.appendChild(a);a.select();var ok=document.execCommand('copy');document.body.removeChild(a);if(ok)return true;}catch(e){}try{if(navigator.clipboard){navigator.clipboard.writeText(t);return true;}}catch(e){}return false;})(%s)" % JSON.stringify(text)
	return bool(JavaScriptBridge.eval(js, true))


## 한 줄 요약(복사해서 보내기 좋게). 기기·화질·화면 크기와 프레임 시간.
func report_text(summary: Dictionary, top: Array) -> String:
	var vp := get_viewport()
	var lines := PackedStringArray()
	lines.append("Cozy Acres probe v%s" % ProjectSettings.get_setting("application/config/version", "?"))
	var gpu := str(summary["renderer"])
	var agent := ""
	if OS.has_feature("web"):
		# 브라우저가 숨긴 실제 그래픽 칩 이름과 기기(사용자 에이전트)
		gpu = str(JavaScriptBridge.eval("(()=>{try{const g=document.createElement('canvas').getContext('webgl2');const e=g.getExtension('WEBGL_debug_renderer_info');return e?g.getParameter(e.UNMASKED_RENDERER_WEBGL):'?'}catch(_){return '?'}})()", true))
		agent = str(JavaScriptBridge.eval("navigator.userAgent", true))
	lines.append("기기 %s / %s / 화면 %dx%d / 화질 %s, 3D %.2f배" % [OS.get_name(), gpu, vp.size.x, vp.size.y,  # notr (보고서는 개발용)
		Quality.NAMES.find_key(Quality.preset), vp.scaling_3d_scale])
	if not agent.is_empty():
		lines.append(agent)  # notr
	if not Quality.start_reason.is_empty():
		lines.append("시작 화질 %s" % Quality.start_reason)  # notr (보고서는 개발용)
	lines.append("%.0ffps, 중앙 %.1fms, 95%% %.1fms, 99%% %.1fms, 최대 %.0fms" % [summary["fps"], summary["median_ms"], summary["p95_ms"], summary["p99_ms"], summary["max_ms"]])  # notr (보고서는 개발용)
	lines.append("%.0fms 넘은 프레임 %d개(플레이 중 %d, 처음 보인 그림과 겹침 %d)" % [LONG_MS, summary["long"], summary["long_playing"], summary["long_with_new"]])  # notr (보고서는 개발용)
	lines.append("1초마다 가장 긴 스크립트·물리 중앙 %.1fms(95%% %.1fms), 그리기 %d번, 삼각형 %d" % [summary["script_ms"], summary["script_p95_ms"], summary["draws"], summary["prims"]])  # notr (보고서는 개발용)
	if summary["away_frames"] > 0:
		lines.append("창이 가려졌거나 브라우저가 늦춰서 뺀 프레임 %d개(%.0f초)" % [summary["away_frames"], summary["away_sec"]])  # notr (보고서는 개발용)
	if not (summary["quality_log"] as PackedStringArray).is_empty():
		lines.append("화질 바뀜: " + ", ".join(summary["quality_log"]))  # notr
	lines.append_array(_ab_lines(summary))
	for s_: Dictionary in top:
		lines.append("- %.0fms %.0f초 %s %s [%s] 새그림 %d" % [s_["ms"], s_["t"], s_["loc"], s_["clock"], s_["tags"], s_["new_n"]])  # notr (보고서는 개발용)
	return "\n".join(lines)


## 비교 모드 결과: 단계마다 중앙·95% 프레임 시간과 기본 대비 차이
static func _ab_lines(summary: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not summary.has("ab"):
		return out
	var phases: Array = summary["ab"]
	var base: float = phases[0]["median_ms"]
	for p: Dictionary in phases:
		var d: float = p["median_ms"] - base
		out.append("비교 %s: 중앙 %.1fms, 95%% %.1fms (%s%.1fms, %d프레임)" % [p["name"], p["median_ms"], p["p95_ms"], "+" if d >= 0.0 else "", d, p["frames"]])  # notr (보고서는 개발용)
	return out


func _show_result(summary: Dictionary, top: Array) -> void:
	if _layer == null:
		return
	if is_instance_valid(_status):
		_status.queue_free()
	var text := report_text(summary, top)
	var card := PanelContainer.new()
	var st := PaperStyle.new()
	st.fill = Look.PAGE
	st.corner = 3.0
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", st)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_layer.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	box.add_child(Look.hand(tr("성능 측정 결과"), Look.SIZE_L, Look.INK))
	var body := Label.new()
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = minf(560.0, get_viewport().get_visible_rect().size.x - 80.0)
	body.add_theme_color_override("font_color", Look.INK)
	body.add_theme_font_size_override("font_size", 15)
	box.add_child(body)
	box.add_child(Look.hand(tr("아래 '복사'를 누르고 대화창에 붙여 보내 주세요(안 되면 이 화면을 캡처해 주세요)."), Look.SIZE_S, Look.INK_SOFT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var copy := Button.new()
	copy.text = tr("복사")
	copy.pressed.connect(func() -> void:
		copy.text = tr("복사했어요") if copy_text(text) else tr("복사가 안 돼요. 화면을 캡처해 주세요"))
	row.add_child(copy)
	var close := Button.new()
	close.text = tr("닫기")
	close.pressed.connect(card.queue_free)
	row.add_child(close)
	await get_tree().process_frame
	card.reset_size()
	card.position = (get_viewport().get_visible_rect().size - card.size) * 0.5
	copy.grab_focus()
