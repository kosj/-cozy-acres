extends Node
## 품질 프리셋. 웹 모바일은 LOW, 웹 데스크톱은 MEDIUM, 네이티브(윈도우)는 HIGH로 시작한다.
## 게임 씬에 들어가면 benchmark()로 몇 초간 프레임 시간을 재서 목표에 못 미치면 한 단계 내린다.

enum Preset { LOW, MEDIUM, HIGH }

const PRESETS := {
	Preset.LOW: {
		"scale_3d": 0.7,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_atlas": 1024,
		"shadow_distance": 24.0,
		"foliage_density": 0.5,
		"target_fps": 30.0,
	},
	Preset.MEDIUM: {
		"scale_3d": 0.85,
		"msaa": Viewport.MSAA_2X,
		"shadow_atlas": 2048,
		"shadow_distance": 32.0,
		"foliage_density": 0.75,
		"target_fps": 50.0,
	},
	Preset.HIGH: {
		"scale_3d": 1.0,
		"msaa": Viewport.MSAA_4X,
		"shadow_atlas": 4096,
		"shadow_distance": 48.0,
		"foliage_density": 1.0,
		"target_fps": 55.0,
	},
}

const BENCH_WARMUP_SEC := 1.0
const BENCH_SECONDS := 3.0

enum _Bench { IDLE, WARMUP, MEASURE }

var preset: Preset = Preset.MEDIUM

var _bench_state := _Bench.IDLE
var _bench_time := 0.0
var _bench_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		var mobile := OS.has_feature("web_android") or OS.has_feature("web_ios")
		apply(Preset.LOW if mobile else Preset.MEDIUM)
	elif OS.has_feature("mobile"):
		apply(Preset.LOW)
	else:
		apply(Preset.HIGH)


## 현재 프리셋의 값 하나를 읽는다. 예: Quality.value("shadow_distance")
func value(key: String) -> Variant:
	return PRESETS[preset][key]


func apply(p: Preset) -> void:
	preset = p
	var s: Dictionary = PRESETS[p]
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s["scale_3d"]
	vp.msaa_3d = s["msaa"]
	RenderingServer.directional_shadow_atlas_set_size(s["shadow_atlas"], true)
	EventBus.quality_changed.emit(p)


## 게임 씬이 준비되면 호출. 평균 FPS가 목표의 85%보다 낮으면 한 단계 내린다.
func benchmark() -> void:
	_bench_state = _Bench.WARMUP
	_bench_time = 0.0
	_bench_frames = 0


func _process(delta: float) -> void:
	match _bench_state:
		_Bench.IDLE:
			return
		_Bench.WARMUP:
			_bench_time += delta
			if _bench_time >= BENCH_WARMUP_SEC:
				_bench_state = _Bench.MEASURE
				_bench_time = 0.0
				_bench_frames = 0
		_Bench.MEASURE:
			_bench_time += delta
			_bench_frames += 1
			if _bench_time >= BENCH_SECONDS:
				_bench_state = _Bench.IDLE
				var fps := _bench_frames / _bench_time
				var target: float = value("target_fps")
				if fps < target * 0.85 and preset > Preset.LOW:
					print("Quality: 평균 %.1f fps, 목표 %.0f fps에 못 미쳐 한 단계 낮춤" % [fps, target])
					apply((preset - 1) as Preset)
