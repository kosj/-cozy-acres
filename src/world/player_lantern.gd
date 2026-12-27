class_name PlayerLantern
extends Node3D
## 주인공이 밤(과 비 오는 날 저녁)에 허리에 차고 다니는 작은 초롱.
##   - 땅에 비친 따뜻한 빛 웅덩이(더하기 섞기 한 장, LampGlow 와 같은 방식): 모든 화질
##   - 둘레 물건과 주인공을 비추는 그림자 없는 등 하나(OmniLight3D): MEDIUM 이상
## 땅은 이 등의 빛을 받지 않는다(GROUND_LAYER). 땅 메시는 화면 대부분을 덮는 한 장이라 넣으면 픽셀마다 등을 계산한다.
## 처음 켜질 때 셰이더를 컴파일하느라 멈추지 않게, Warmup.sweep() 이 화면이 어두운 동안 warm(true) 로 장소 전체에 비춰 둔다.

const COLOR := Color(1.0, 0.76, 0.45)
const ENERGY := 1.15
const RANGE := 4.2
const POOL := 5.6
## 땅·풀밭 메시만 두는 그리기 층(비트). 카메라와 해는 모든 층을 본다.
const GROUND_LAYER := 1 << 1
const GROUP := &"player_lantern"

var _light: OmniLight3D
var _pool: MeshInstance3D
var _pool_mat: StandardMaterial3D
var _lamp: MeshInstance3D
var _lamp_mat: StandardMaterial3D
var _warming := false
var _t := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.omni_range = RANGE
	_light.omni_attenuation = 1.2
	_light.light_specular = 0.1
	_light.shadow_enabled = false
	_light.light_cull_mask = 0xFFFFF & ~GROUND_LAYER
	# 카메라 쪽(남쪽) 앞 위에서 비춰 얼굴이 어둡지 않게
	_light.position = Vector3(0.0, 1.5, 0.9)
	_light.top_level = true
	add_child(_light)
	_pool = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(POOL, POOL)
	_pool.mesh = plane
	_pool_mat = LampGlow.pool_material()
	_pool.material_override = _pool_mat
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	_lamp = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.055
	cyl.height = 0.12
	cyl.radial_segments = 8
	cyl.rings = 1
	_lamp.mesh = cyl
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp_mat.albedo_color = Color(1.0, 0.86, 0.55)
	_lamp.material_override = _lamp_mat
	_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp.position = Vector3(0.24, 0.72, 0.06)
	add_child(_lamp)
	_apply(0.0)


func _process(delta: float) -> void:
	if _warming:
		return
	_t += delta
	_apply(DayLighting.night_amount(GameClock.get_day_fraction()))


## 지금 켜진 정도(0~1, 검사용)
func amount() -> float:
	return DayLighting.night_amount(GameClock.get_day_fraction())


func is_lit() -> bool:
	return _pool.visible


func _apply(night: float) -> void:
	var on := night > 0.01
	_pool.visible = on
	_lamp.visible = on
	_light.visible = on and Quality.value("lantern_light")
	if not on:
		return
	# 촛불처럼 아주 조금 흔들린다
	var flicker := 1.0 + sin(_t * 7.3) * 0.02 + sin(_t * 12.7) * 0.015
	_light.light_energy = ENERGY * night * flicker
	_light.global_position = global_position + Vector3(0.0, 1.5, 0.9)
	_pool.position.y = 0.04
	_pool_mat.albedo_color = Color(COLOR, 0.36 * night * flicker)


## 장소 전체에 아주 약하게 비춰 "등이 닿는 물체" 셰이더를 미리 컴파일한다(Warmup.sweep).
func warm(on: bool) -> void:
	if not Quality.value("lantern_light"):
		return
	_warming = on
	_light.omni_range = 80.0 if on else RANGE
	_light.light_energy = 0.001 if on else ENERGY
	_light.visible = on
	_pool.visible = on
	_lamp.visible = on
	if not on:
		_apply(amount())
