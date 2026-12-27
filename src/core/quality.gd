extends Node
## 품질 프리셋. 웹은 그래픽 칩 이름(WEBGL_debug_renderer_info)으로 시작 단계를 고른다(gpu_tier):
##   휴대폰 최상급 칩(Adreno 740~7xx·825 이상) → HIGH: Adreno 830에서 그림자·빛 번짐·해상도를 꺼도 프레임이 그대로
##   (화면 주사율 60Hz에 묶여 16.5ms)라 그래픽 칩이 남았다(2026-12-08 비교 측정).
##   휴대폰 최신 칩(Adreno 730·810, Mali-G710 이상·Immortalis, 아이폰) → MEDIUM, 그 밖의 휴대폰 → LOW,
##   PC 외장 그래픽(GeForce·Radeon·Apple M) → HIGH, 그 밖의 PC → MEDIUM. 네이티브(윈도우)는 HIGH.
## 느리면 아래 감시가 스스로 낮춘다(올리지는 않는다).
## - 3D 해상도는 화면 픽셀 수에 맞춰 정한다(pixel_budget). 휴대폰은 기기 픽셀 비율이 2~3이라
##   같은 0.7배라도 픽셀이 너무 많다. UI(2D)는 언제나 화면 해상도 그대로라 글자는 선명하다.
## - 게임 중에는 몇 초마다 프레임 속도를 재서, 목표에 계속 못 미치면 먼저 3D 해상도를, 그다음 프리셋을 낮춘다.

enum Preset { LOW, MEDIUM, HIGH }
const NAMES := {"low": Preset.LOW, "medium": Preset.MEDIUM, "high": Preset.HIGH}

const PRESETS := {
	Preset.LOW: {
		"scale_3d": 0.7,
		"pixel_budget": 0.6e6,
		"glow": false,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_atlas": 1024,
		"shadow_distance": 24.0,
		"shadow_splits": 1,
		"foliage_density": 0.5,
		"lantern_light": false,
		"ground_detail": false,
		"target_fps": 30.0,
	},
	Preset.MEDIUM: {
		"scale_3d": 0.85,
		"pixel_budget": 1.4e6,
		"glow": true,
		"msaa": Viewport.MSAA_2X,
		"shadow_atlas": 2048,
		"shadow_distance": 32.0,
		"shadow_splits": 2,
		"foliage_density": 0.75,
		"lantern_light": true,
		"ground_detail": true,
		"target_fps": 50.0,
	},
	Preset.HIGH: {
		"scale_3d": 1.0,
		"pixel_budget": 3.7e6,
		"glow": true,
		"msaa": Viewport.MSAA_4X,
		"shadow_atlas": 4096,
		"shadow_distance": 48.0,
		"shadow_splits": 2,
		"foliage_density": 1.0,
		"lantern_light": true,
		"ground_detail": true,
		"target_fps": 55.0,
	},
}

const BENCH_WARMUP_SEC := 1.0
const BENCH_SECONDS := 3.0
## 게임 중 감시: 이 길이(초)마다 평균 FPS를 보고, 두 번 잇달아 목표의 80%에 못 미치면 낮춘다.
const WATCH_SECONDS := 4.0
## 3D 해상도를 낮출 때 픽셀 예산에 곱하는 값과 가장 작은 배율
const BUDGET_STEP := 0.7
## 부드럽게 맞추기: 목표보다는 빠르지만 화면 주사율(60Hz)에 못 미치면(중앙 SMOOTH_FPS 미만이 두 번)
## 3D 해상도만 조금씩(SOFT_STEP) 낮춘다. SOFT_FLOOR 아래로는 내리지 않는다.
## 노트북 Radeon 610M: 중간 화질 0.85배에서 51fps, 0.7배로 낮추면 66fps(2026-12-08 비교 측정).
## 창이 뒤로 가거나 가려지면 브라우저가 그리기를 멈추거나 1초에 한 번으로 줄인다. 그런 프레임(AWAY_DT초 넘는)이
## 끼었거나 창이 포커스를 잃었다 돌아오면 그 구간은 버리고 AWAY_COOLDOWN초 쉬었다 다시 잰다.
## (노트북 측정 2026-12-08: 창을 뒤로 둔 동안의 1초 프레임 때문에 3D 해상도가 0.85→0.63배까지 내려갔다.)
const AWAY_DT := 0.75
const AWAY_COOLDOWN := 2.0
const SMOOTH_FPS := 56.0
const SOFT_STEP := 0.88
const SOFT_FLOOR := 0.6
const MIN_SCALE := 0.4

enum _Bench { IDLE, WARMUP, MEASURE }

var preset: Preset = Preset.MEDIUM
## 자동으로 낮춘 픽셀 예산 배수(1이면 프리셋 그대로)
var budget_factor := 1.0
## 부드럽게 맞추기로 줄인 3D 해상도 배율(프리셋을 바꾸면 1로 돌아간다)
var scale_factor := 1.0
var _soft_windows := 0
var _away_cool := 0.0
## 3D 해상도를 스스로 바꿨을 때(성능 재기 기록용)
signal scale_changed(scale: float)
## 자동 조절을 끈다(테스트·사용자가 직접 고른 경우)
var auto_adjust := true

var _bench_state := _Bench.IDLE
var _bench_time := 0.0
var _bench_frames := 0
var _watch_time := 0.0
var _watch_frames := 0
var _slow_windows := 0
var _benched := false
## 지금 재는 구간의 프레임 시간(초). 평균 대신 중앙값을 써서 한두 번의 긴 끊김(셰이더 컴파일)에 휘둘리지 않는다.
var _bench_dts: PackedFloat32Array = []
var _watch_dts: PackedFloat32Array = []
## 시작할 때 고른 근거(성능 재기 보고용): 칩 이름과 등급
var gpu_name := ""
var start_reason := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		var mobile := OS.has_feature("web_android") or OS.has_feature("web_ios")
		gpu_name = web_gpu_name()
		var p := start_preset(gpu_name, mobile)
		start_reason = "%s %s → %s" % ["휴대폰" if mobile else "PC", gpu_name, NAMES.find_key(p)]  # notr
		apply(p)
	elif OS.has_feature("mobile"):
		apply(Preset.LOW)
	else:
		apply(Preset.HIGH)
	# 메뉴에서 직접 고른 화질이 있으면 그것을 쓰고 자동 조절은 끈다.
	var saved := str(Settings.read("quality", "auto"))
	if NAMES.has(saved):
		auto_adjust = false
		apply(NAMES[saved])
	get_viewport().size_changed.connect(_on_size_changed)


## 웹: 브라우저가 알려 주는 실제 그래픽 칩 이름(없으면 "")
static func web_gpu_name() -> String:
	if not OS.has_feature("web"):
		return ""
	var v: Variant = JavaScriptBridge.eval("(()=>{try{const g=document.createElement('canvas').getContext('webgl2');const e=g.getExtension('WEBGL_debug_renderer_info');return e?g.getParameter(e.UNMASKED_RENDERER_WEBGL):''}catch(_){return ''}})()", true)
	return str(v) if v != null else ""


## 칩 이름으로 시작 프리셋을 고른다(테스트하기 쉽게 따로 뺐다).
static func start_preset(gpu: String, mobile: bool) -> Preset:
	var g := gpu.to_lower()
	if mobile:
		var m := RegEx.create_from_string("adreno[^0-9]*(\\d{3})").search(g)
		if m:
			var n := int(m.get_string(1))
			# 8xx는 뒤 두 자리가 등급(810은 중급, 825·830은 최상급)
			if (n >= 740 and n < 800) or n >= 825:
				return Preset.HIGH
			if n >= 730:
				return Preset.MEDIUM
		if g.contains("apple"):
			return Preset.MEDIUM
		var mali := RegEx.create_from_string("mali-g(\\d+)").search(g)
		if g.contains("immortalis") or (mali and int(mali.get_string(1)) >= 710):
			return Preset.MEDIUM
		return Preset.LOW
	for k in ["nvidia", "geforce", "rtx", "radeon rx", "radeon pro", "apple m"]:
		if g.contains(k):
			return Preset.HIGH
	return Preset.MEDIUM


## 현재 프리셋의 값 하나를 읽는다. 예: Quality.value("shadow_distance")
func value(key: String) -> Variant:
	return PRESETS[preset][key]


func apply(p: Preset) -> void:
	preset = p
	var s: Dictionary = PRESETS[p]
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale_for(vp.size)
	vp.msaa_3d = s["msaa"]
	RenderingServer.directional_shadow_atlas_set_size(s["shadow_atlas"], true)
	EventBus.quality_changed.emit(p)


## 메뉴에서 고른 화질. "auto" 이면 기기에 맞춰 정하고 느리면 스스로 낮춘다.
func choose(name: String) -> void:
	Settings.write("quality", name)
	if NAMES.has(name):
		auto_adjust = false
		budget_factor = 1.0
		scale_factor = 1.0
		_soft_prev_fps = 0.0
		_soft_done = false
		apply(NAMES[name])
	else:
		auto_adjust = true


func chosen() -> String:
	return str(Settings.read("quality", "auto"))


## 화면 크기에 맞는 3D 배율: 프리셋 배율과 "픽셀 예산 ÷ 화면 픽셀"의 제곱근 가운데 작은 것.
func scale_for(size: Vector2i) -> float:
	var s: Dictionary = PRESETS[preset]
	var pixels := maxf(float(size.x) * float(size.y), 1.0)
	var budget: float = s["pixel_budget"] * budget_factor
	return clampf(minf(s["scale_3d"], sqrt(budget / pixels)) * scale_factor, MIN_SCALE, 1.0)


func _on_size_changed() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = scale_for(vp.size)


## 게임 씬이 준비되면 호출. 프레임 시간 중앙값으로 잰 FPS가 목표의 85%보다 낮으면 한 단계 내린다.
## 한 번 켤 때 처음 한 번만 잰다(농장에 돌아올 때마다 재면 장소를 막 읽은 끊김 때문에 자꾸 내려간다).
## 메뉴에서 화질을 직접 골랐으면 재지 않는다.
func benchmark() -> void:
	if not auto_adjust or _benched:
		return
	_benched = true
	_bench_state = _Bench.WARMUP
	_bench_time = 0.0
	_bench_frames = 0


## 3D 해상도를 한 단계(SOFT_STEP) 낮춘다. 바로 앞에서 낮췄는데 빨라지지 않았으면(5% 미만) 그래픽 칩이 아니라
## 다른 데(CPU·브라우저)가 막는 것이니 그 단계를 되돌리고 이번 실행 동안은 더 낮추지 않는다.
var _soft_prev_fps := 0.0
var _soft_done := false


func _soft_step(fps: float) -> void:
	var v := get_viewport()
	if _soft_prev_fps > 0.0 and fps < _soft_prev_fps * 1.05:
		_soft_done = true
		scale_factor = minf(scale_factor / SOFT_STEP, 1.0)
		v.scaling_3d_scale = scale_for(v.size)
		print("Quality: 해상도를 낮춰도 빨라지지 않음(%.1f → %.1f fps) → %.2f배로 되돌리고 그만" % [_soft_prev_fps, fps, v.scaling_3d_scale])
		scale_changed.emit(v.scaling_3d_scale)
		return
	if v.scaling_3d_scale * SOFT_STEP < SOFT_FLOOR:
		_soft_done = true
		return
	_soft_prev_fps = fps
	scale_factor *= SOFT_STEP
	v.scaling_3d_scale = scale_for(v.size)
	print("Quality: 중앙 %.1f fps(주사율 못 미침) → 3D 해상도 %.2f배" % [fps, v.scaling_3d_scale])
	scale_changed.emit(v.scaling_3d_scale)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		_forget_window()


## 지금까지 재던 구간을 버리고 잠깐 쉰다(창이 가려졌던 동안의 프레임은 기기 속도가 아니다).
func _forget_window() -> void:
	_away_cool = AWAY_COOLDOWN
	_watch_time = 0.0
	_watch_frames = 0
	_watch_dts.clear()
	_slow_windows = 0
	_soft_windows = 0
	if _bench_state == _Bench.MEASURE:
		_bench_state = _Bench.WARMUP
		_bench_time = 0.0


func _process(delta: float) -> void:
	if delta > AWAY_DT:
		_forget_window()
	if _away_cool > 0.0:
		_away_cool -= delta
		return
	_watch(delta)
	match _bench_state:
		_Bench.IDLE:
			return
		_Bench.WARMUP:
			_bench_time += delta
			if _bench_time >= BENCH_WARMUP_SEC:
				_bench_state = _Bench.MEASURE
				_bench_time = 0.0
				_bench_frames = 0
				_bench_dts.clear()
		_Bench.MEASURE:
			_bench_time += delta
			_bench_frames += 1
			_bench_dts.append(delta)
			if _bench_time >= BENCH_SECONDS:
				_bench_state = _Bench.IDLE
				var fps := steady_fps(_bench_dts)
				var target: float = value("target_fps")
				# 막 켠 참이라 뒤에서 마을 묶음을 받고 읽느라 평소보다 느릴 수 있다. 크게 모자랄 때(60% 미만)만
				# 프리셋을 내리고, 조금 모자라면 3D 해상도만 한 번 낮춘다(나머지는 게임 중 감시가 맞춘다).
				# 노트북 Radeon 610M: 중간 화질로 평소 51fps인데 켠 직후 잰 값 때문에 낮음으로 떨어졌다(2026-12-08).
				if fps < target * 0.6 and preset > Preset.LOW:
					print("Quality: 중앙 %.1f fps, 목표 %.0f fps에 크게 못 미쳐 한 단계 낮춤" % [fps, target])
					apply((preset - 1) as Preset)
				elif fps < target * 0.85:
					_soft_step(fps)


## 프레임 시간(초) 목록의 중앙값으로 본 FPS. 가끔 있는 긴 프레임은 무시하고 평소 속도를 본다.
static func steady_fps(dts: PackedFloat32Array) -> float:
	if dts.is_empty():
		return 0.0
	var v := dts.duplicate()
	v.sort()
	return 1.0 / maxf(v[v.size() / 2], 0.0001)


## 게임이 돌아가는 동안(멈춤·창이 아닐 때) 계속 재서, 느린 구간이 이어지면 한 단계씩 낮춘다.
## 먼저 3D 해상도(픽셀 예산)를, 더 낮출 수 없으면 프리셋을 낮춘다. 올리지는 않는다(깜박이지 않게).
func _watch(delta: float) -> void:
	if not auto_adjust or get_tree().paused or _bench_state != _Bench.IDLE:
		_watch_time = 0.0
		_watch_frames = 0
		_watch_dts.clear()
		return
	_watch_time += delta
	_watch_frames += 1
	_watch_dts.append(delta)
	if _watch_time < WATCH_SECONDS:
		return
	var fps := steady_fps(_watch_dts)
	_watch_time = 0.0
	_watch_frames = 0
	_watch_dts.clear()
	var target: float = value("target_fps")
	_slow_windows = _slow_windows + 1 if fps < target * 0.8 else 0
	_soft_windows = _soft_windows + 1 if fps < SMOOTH_FPS and _slow_windows == 0 and not _soft_done else 0
	if _soft_windows >= 2:
		_soft_windows = 0
		_soft_step(fps)
		return
	if _slow_windows < 2:
		return
	_slow_windows = 0
	var vp := get_viewport()
	if scale_for(vp.size) > MIN_SCALE + 0.01:
		budget_factor *= BUDGET_STEP
		vp.scaling_3d_scale = scale_for(vp.size)
		scale_changed.emit(vp.scaling_3d_scale)
		print("Quality: 평균 %.1f fps → 3D 해상도 %.2f배" % [fps, vp.scaling_3d_scale])
	elif preset > Preset.LOW:
		budget_factor = 1.0
		scale_factor = 1.0
		_soft_prev_fps = 0.0
		_soft_done = false
		print("Quality: 평균 %.1f fps → 프리셋 한 단계 낮춤" % fps)
		apply((preset - 1) as Preset)
