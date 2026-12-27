class_name DayLighting
extends Node
## 시각과 날씨에 따라 해, 환경광, 하늘색을 바꾼다. 야외 장소(농장·마을)가 같이 쓴다.
## 비 오는 날은 해를 약하게, 하늘을 회색으로, 그림자를 옅게 하고 땅을 젖은 듯 어둡게 한다.

## 시간대별 조명 키: [하루 진행도, 해 색, 해 세기, 환경광 색, 환경광 세기, 하늘 위 색, 하늘 지평선 색]
## 진행도 0.0 = 06:00, 0.3 = 12:00, 0.6 = 18:00, 0.7 = 20:00, 1.0 = 02:00
## 해는 20시 무렵에 진다. 17~19시는 금빛(골든 아워), 19시 반부터 노을, 20시 반부터 달빛.
## 환경광을 해보다 차갑게 두어 그림자 쪽이 푸르게 떨어지도록 한다(따뜻한 빛 + 시원한 그림자).
## 환경광을 더 올리면 볕이 든 쪽까지 하얗게 떠서, 그늘 속은 환경광(푸른빛)과 그림자 짙기(SHADOW_*)를 나눠 밝힌다(화면 캡처로 맞춘 값).
const LIGHT_KEYS := [
	[0.000, Color(1.00, 0.80, 0.62), 0.92, Color(0.60, 0.62, 0.82), 0.24, Color(0.52, 0.64, 0.84), Color(0.98, 0.82, 0.68)],
	[0.120, Color(1.00, 0.93, 0.82), 1.00, Color(0.52, 0.64, 0.92), 0.17, Color(0.36, 0.60, 0.90), Color(0.80, 0.86, 0.90)],
	[0.450, Color(1.00, 0.94, 0.84), 1.00, Color(0.54, 0.64, 0.90), 0.17, Color(0.36, 0.60, 0.90), Color(0.82, 0.86, 0.88)],
	[0.560, Color(1.00, 0.86, 0.66), 0.98, Color(0.58, 0.60, 0.86), 0.18, Color(0.40, 0.58, 0.86), Color(0.94, 0.84, 0.72)],
	[0.640, Color(1.00, 0.70, 0.44), 0.86, Color(0.62, 0.52, 0.76), 0.23, Color(0.44, 0.48, 0.74), Color(1.00, 0.70, 0.48)],
	[0.685, Color(1.00, 0.56, 0.38), 0.34, Color(0.54, 0.46, 0.72), 0.25, Color(0.30, 0.30, 0.54), Color(0.92, 0.54, 0.44)],
	[0.700, Color(1.00, 0.52, 0.40), 0.06, Color(0.46, 0.44, 0.74), 0.27, Color(0.22, 0.24, 0.46), Color(0.70, 0.48, 0.46)],
	[0.725, Color(0.60, 0.68, 1.00), 0.30, Color(0.36, 0.42, 0.76), 0.27, Color(0.10, 0.13, 0.28), Color(0.28, 0.30, 0.48)],
	[1.000, Color(0.56, 0.64, 0.98), 0.26, Color(0.32, 0.38, 0.70), 0.25, Color(0.06, 0.08, 0.18), Color(0.20, 0.22, 0.36)],
]
## 그림자 짙기. 1이면 그늘 속에 해가 전혀 들지 않아 거의 검게 보인다. 낮은 살짝, 달밤은 더 옅게 해서
## 나무 그늘이나 집 그림자 속에서도 주인공과 작물이 보이게 한다.
const SHADOW_DAY := 0.78
const SHADOW_NIGHT := 0.55
const SHADOW_RAIN := 0.4
## 해가 지는 순간(진행도). 이때 해 세기가 거의 0이라 방향을 달 쪽으로 바꿔도 그림자가 튀지 않는다.
const SUNSET := 0.70
const SUN_AZIMUTH := -35.0
const RAIN_SKY_TOP := Color(0.50, 0.55, 0.62)
const RAIN_SKY_HORIZON := Color(0.66, 0.69, 0.72)
const RAIN_AMBIENT := Color(0.62, 0.66, 0.74)

@export var sun_path: NodePath = ^"../Sun"
@export var env_path: NodePath = ^"../WorldEnvironment"
## 젖음(wetness) 값을 받을 땅 메시.
@export var ground_path: NodePath = ^"../Ground/Mesh"

var _sun: DirectionalLight3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _ground_mat: ShaderMaterial
## 0 = 맑음, 1 = 비. 날씨가 바뀌면 천천히 따라간다.
var _rain := 0.0
## 빛 번짐(glow)을 낮에도 켜 둘 남은 프레임. 장소에 들어와 화면이 밝아지는 동안 켜 두어 빛 번짐 셰이더를
## 미리 컴파일한다(해 질 녘 처음 켤 때 멈추지 않게).
var _glow_warm := 12


func _ready() -> void:
	_sun = get_node(sun_path) as DirectionalLight3D
	_env = (get_node(env_path) as WorldEnvironment).environment
	if _env.sky:
		_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial
	var ground := get_node_or_null(ground_path) as MeshInstance3D
	if ground and ground.mesh:
		_ground_mat = ground.mesh.surface_get_material(0) as ShaderMaterial
	_rain = World.overcast()
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply_quality())
	_apply_quality()
	update(GameClock.get_day_fraction())


func _process(delta: float) -> void:
	_rain = move_toward(_rain, World.overcast(), delta * 0.4)
	update(GameClock.get_day_fraction())
	if _glow_warm > 0:
		_glow_warm -= 1


func _apply_quality() -> void:
	_sun.directional_shadow_max_distance = Quality.value("shadow_distance")
	# 그림자를 가까운 곳·먼 곳 두 장으로 나눠 그리면 주인공 둘레 그림자 가장자리가 덜 깨진다(LOW 는 한 장).
	if int(Quality.value("shadow_splits")) >= 2:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_split_1 = 0.45
	else:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_update_glow(night_amount(GameClock.get_day_fraction(), _rain))


## 빛번짐(glow)은 화면 전체를 여러 번 다시 그려 MEDIUM 한 프레임의 13~17%를 쓴다(2026-12 tests/perf_breakdown).
## 낮에는 켜도 화면이 거의 같아서(평균 밝기 차 1/255) 창문·가로등이 켜지는 저녁~밤(비 오는 날 포함)에만 켠다.
## LOW 에서는 늘 끈다.
func _update_glow(night: float) -> void:
	var want := bool(Quality.value("glow")) and (night > 0.01 or _glow_warm > 0)
	if _env.glow_enabled != want:
		_env.glow_enabled = want


func update(f: float) -> void:
	var i := 0
	while i < LIGHT_KEYS.size() - 2 and f > LIGHT_KEYS[i + 1][0]:
		i += 1
	var a: Array = LIGHT_KEYS[i]
	var b: Array = LIGHT_KEYS[i + 1]
	var t := clampf(inverse_lerp(a[0], b[0], f), 0.0, 1.0)
	var sun_color := (a[1] as Color).lerp(b[1], t)
	var sun_energy := lerpf(a[2], b[2], t)
	var amb_color := (a[3] as Color).lerp(b[3], t)
	var amb_energy := lerpf(a[4], b[4], t)
	var top := (a[5] as Color).lerp(b[5], t)
	var horizon := (a[6] as Color).lerp(b[6], t)

	# 겨울 해는 낮고 차갑다(눈이 하얗게 날아가지 않도록 조금 약하게).
	if GameClock.season == GameClock.Season.WINTER:
		sun_energy *= 0.86
		sun_color = sun_color.lerp(Color(0.92, 0.96, 1.0), 0.3)
	if _rain > 0.0:
		# 흐린 날: 해는 약하고 색이 빠지며, 하늘은 그 시각 밝기를 유지한 회색이 된다.
		var lum := horizon.get_luminance()
		sun_energy *= lerpf(1.0, 0.3, _rain)
		sun_color = sun_color.lerp(Color(0.86, 0.88, 0.92), _rain * 0.7)
		amb_color = amb_color.lerp(RAIN_AMBIENT, _rain * 0.6)
		amb_energy += 0.03 * _rain
		top = top.lerp(RAIN_SKY_TOP * (lum / RAIN_SKY_HORIZON.get_luminance()), _rain * 0.85)
		horizon = horizon.lerp(RAIN_SKY_HORIZON * (lum / RAIN_SKY_HORIZON.get_luminance()), _rain * 0.85)

	_sun.light_color = sun_color
	_sun.light_energy = sun_energy
	_sun.shadow_opacity = lerpf(SHADOW_DAY if f < SUNSET else SHADOW_NIGHT, SHADOW_RAIN, _rain)
	_env.ambient_light_color = amb_color
	_env.ambient_light_energy = amb_energy
	if _sky_mat:
		_sky_mat.sky_top_color = top
		_sky_mat.sky_horizon_color = horizon
		_sky_mat.ground_horizon_color = horizon
	if _ground_mat:
		_ground_mat.set_shader_parameter("wetness", _rain if World.is_raining() else 0.0)

	var day_t := clampf(f / SUNSET, 0.0, 1.0)
	var elevation := 26.0 + sin(day_t * PI) * 36.0 if f < SUNSET else 40.0
	var azimuth := SUN_AZIMUTH + lerpf(-60.0, 60.0, day_t) if f < SUNSET else SUN_AZIMUTH + 150.0
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)
	var night := night_amount(f, _rain)
	RenderingServer.global_shader_parameter_set(&"night_glow", night)
	_update_glow(night)


## 창문·가로등이 켜진 정도(0~1). 해 질 녘에 켜지고 새벽 6시 40분쯤 꺼진다. 비 오는 낮에도 조금 켠다.
static func night_amount(f: float, rain: float = 0.0) -> float:
	var n := maxf(smoothstep(0.665, 0.725, f), 1.0 - smoothstep(0.0, 0.035, f))
	return maxf(n, 0.3 * rain)
