class_name DayLighting
extends Node
## 시각과 날씨에 따라 해, 환경광, 하늘색을 바꾼다. 야외 장소(농장·마을)가 같이 쓴다.
## 비 오는 날은 해를 약하게, 하늘을 회색으로, 그림자를 옅게 하고 땅을 젖은 듯 어둡게 한다.

## 시간대별 조명 키: [하루 진행도, 해 색, 해 세기, 환경광 색, 환경광 세기, 하늘 위 색, 하늘 지평선 색]
## 진행도 0.0 = 06:00, 0.3 = 12:00, 0.6 = 18:00, 0.75 = 21:00, 1.0 = 02:00
## 환경광을 해보다 차갑게 두어 그림자 쪽이 푸르게 떨어지도록 한다(따뜻한 빛 + 시원한 그림자).
## Compatibility 렌더러에서는 환경광이 눈으로 보기에 훨씬 세게 들어가서 세기를 0.08~0.12로 낮게 둔다(화면 캡처로 맞춘 값).
const LIGHT_KEYS := [
	[0.000, Color(1.00, 0.80, 0.62), 0.95, Color(0.68, 0.66, 0.74), 0.12, Color(0.52, 0.64, 0.84), Color(0.98, 0.82, 0.68)],
	[0.120, Color(1.00, 0.93, 0.82), 1.05, Color(0.62, 0.70, 0.86), 0.08, Color(0.36, 0.60, 0.90), Color(0.80, 0.86, 0.90)],
	[0.450, Color(1.00, 0.94, 0.84), 1.05, Color(0.64, 0.70, 0.84), 0.08, Color(0.36, 0.60, 0.90), Color(0.82, 0.86, 0.88)],
	[0.570, Color(1.00, 0.74, 0.50), 0.85, Color(0.66, 0.58, 0.66), 0.10, Color(0.42, 0.48, 0.74), Color(1.00, 0.72, 0.52)],
	[0.615, Color(1.00, 0.58, 0.42), 0.04, Color(0.46, 0.44, 0.62), 0.10, Color(0.22, 0.24, 0.46), Color(0.70, 0.48, 0.46)],
	[0.640, Color(0.60, 0.68, 1.00), 0.22, Color(0.32, 0.38, 0.62), 0.10, Color(0.10, 0.13, 0.28), Color(0.28, 0.30, 0.48)],
	[1.000, Color(0.56, 0.64, 0.98), 0.18, Color(0.26, 0.31, 0.54), 0.09, Color(0.06, 0.08, 0.18), Color(0.20, 0.22, 0.36)],
]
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


func _ready() -> void:
	_sun = get_node(sun_path) as DirectionalLight3D
	_env = (get_node(env_path) as WorldEnvironment).environment
	if _env.sky:
		_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial
	var ground := get_node_or_null(ground_path) as MeshInstance3D
	if ground and ground.mesh:
		_ground_mat = ground.mesh.surface_get_material(0) as ShaderMaterial
	_rain = 1.0 if World.is_raining() else 0.0
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply_quality())
	_apply_quality()
	update(GameClock.get_day_fraction())


func _process(delta: float) -> void:
	_rain = move_toward(_rain, 1.0 if World.is_raining() else 0.0, delta * 0.4)
	update(GameClock.get_day_fraction())


func _apply_quality() -> void:
	_sun.directional_shadow_max_distance = Quality.value("shadow_distance")
	# 빛번짐(glow)은 화면 전체를 여러 번 다시 그린다. 효과가 은은해서 LOW에서는 끈다.
	_env.glow_enabled = Quality.value("glow")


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
	_sun.shadow_opacity = lerpf(1.0, 0.4, _rain)
	_env.ambient_light_color = amb_color
	_env.ambient_light_energy = amb_energy
	if _sky_mat:
		_sky_mat.sky_top_color = top
		_sky_mat.sky_horizon_color = horizon
		_sky_mat.ground_horizon_color = horizon
	if _ground_mat:
		_ground_mat.set_shader_parameter("wetness", _rain)

	# 해가 지는 순간(진행도 0.62)은 조명 세기가 거의 0이라 방향을 바꿔도 그림자가 튀지 않는다.
	var day_t := clampf(f / 0.62, 0.0, 1.0)
	var elevation := 26.0 + sin(day_t * PI) * 36.0 if f < 0.62 else 40.0
	var azimuth := SUN_AZIMUTH + lerpf(-60.0, 60.0, day_t) if f < 0.62 else SUN_AZIMUTH + 150.0
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)
