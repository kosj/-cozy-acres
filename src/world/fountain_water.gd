class_name FountainWater
extends Node3D
## 광장 분수에 흐르는 물. 분수 모델(props/prop_fountain.glb)의 그려진 물 위에 얹는다.
##   - 아래·위 물그릇 물낯: 잔물결, 물줄기가 떨어지는 자리의 동그란 물결, 가장자리 거품(fountain_water.gdshader)
##   - 위 물그릇 가장자리에서 아래로 떨어지는 물줄기 여섯(fountain_stream.gdshader)
##   - 꼭대기에서 솟아 위 물그릇으로 떨어지는 물방울, 물줄기가 닿는 자리의 작은 물보라(CPUParticles3D)
## 겨울에는 물이 얼어 물줄기·물방울이 멈추고 물낯이 얼음이 된다. 크기는 모델을 재서 맞춘 값이다(분수 원점 기준).
## 휴대폰을 생각해 메시 몇 개와 셰이더, 작은 파티클 두 개로만 만든다. 화질이 낮으면 물방울 수를 줄인다.

const WATER_SHADER := preload("res://assets/shaders/fountain_water.gdshader")
const STREAM_SHADER := preload("res://assets/shaders/fountain_stream.gdshader")

## 아래 물그릇: 물 높이, 안쪽 벽 반지름, 가운데 기둥 반지름
const BASIN_Y := 0.8
const BASIN_R := 1.44
const PEDESTAL_R := 0.84
## 위 물그릇: 물 높이, 안쪽 반지름, 꼭대기 물 나오는 곳 높이
const BOWL_Y := 1.81
const BOWL_R := 0.7
const SPOUT_Y := 2.32
## 물줄기: 수, 시작 반지름, 첫 물줄기 각도(도, +Z 에서 +X 쪽으로), 위·아래 높이
const STREAMS := 6
const STREAM_R := 0.93
const STREAM_PHASE := -2.0
const STREAM_TOP := 1.84
const STREAM_BEND := 0.14

## 물뿌리개를 채울 수 있는 물가 무리(플레이어·길 안내가 찾는다)와, 분수 가운데에서 이만큼(m) 안이면 채울 수 있는 거리.
## 분수 충돌 반지름 1.75m + 몸 0.3m + 팔 0.6m 쯤.
const GROUP := &"water_source"
const REFILL_REACH := 2.7

var _surfaces: Array[ShaderMaterial] = []
var _streams: Array[Node3D] = []
var _jet: CPUParticles3D
var _splash: CPUParticles3D


func _ready() -> void:
	name = "FountainWater"
	add_to_group(GROUP)
	_surfaces.append(_surface(BASIN_Y, BASIN_R, PEDESTAL_R, STREAM_R + STREAM_BEND * 0.6, STREAMS))
	_surfaces.append(_surface(BOWL_Y, BOWL_R, 0.13, 0.0, 1))
	var length := STREAM_TOP - BASIN_Y
	var tube := CylinderMesh.new()
	tube.top_radius = 0.035
	tube.bottom_radius = 0.06
	tube.height = length
	tube.radial_segments = 8
	tube.rings = 6
	tube.cap_top = false
	tube.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = STREAM_SHADER
	mat.set_shader_parameter("height", length)
	mat.set_shader_parameter("bend", STREAM_BEND)
	tube.material = mat
	for i in STREAMS:
		var a := deg_to_rad(STREAM_PHASE + 360.0 * i / STREAMS)
		var s := MeshInstance3D.new()
		s.mesh = tube
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# +Z 가 바깥을 보게 돌리고, 가운데를 물줄기 높이의 가운데에 둔다
		s.rotation.y = a
		s.position = Vector3(sin(a), 0.0, cos(a)) * STREAM_R + Vector3(0, (STREAM_TOP + BASIN_Y) * 0.5, 0)
		add_child(s)
		_streams.append(s)
	_jet = _make_jet()
	_splash = _make_splash()
	EventBus.season_changed.connect(func(_s: int) -> void: _apply_season())
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply_season())
	_apply_season()


func _surface(y: float, r: float, hole: float, impact_r: float, impacts: int) -> ShaderMaterial:
	var plane := PlaneMesh.new()
	plane.size = Vector2(r * 2.0 + 0.02, r * 2.0 + 0.02)
	plane.subdivide_width = 0
	plane.subdivide_depth = 0
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mat.set_shader_parameter("radius", r)
	mat.set_shader_parameter("hole", hole)
	mat.set_shader_parameter("impact_r", impact_r)
	mat.set_shader_parameter("impact_count", impacts)
	mat.set_shader_parameter("impact_phase", STREAM_PHASE)
	plane.material = mat
	var m := MeshInstance3D.new()
	m.mesh = plane
	m.position.y = y
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return mat


## 꼭대기에서 솟았다가 위 물그릇으로 떨어지는 물방울
func _make_jet() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _drop_mesh(0.045)
	p.lifetime = 0.75
	p.position.y = SPOUT_Y
	p.direction = Vector3.UP
	p.spread = 24.0
	p.initial_velocity_min = 1.3
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, -6.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## 물줄기가 아래 물낯에 닿는 여섯 자리에서 튀는 작은 물보라
func _make_splash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _drop_mesh(0.03)
	p.lifetime = 0.45
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var pts := PackedVector3Array()
	for i in STREAMS:
		var a := deg_to_rad(STREAM_PHASE + 360.0 * i / STREAMS)
		pts.append(Vector3(sin(a), 0.0, cos(a)) * (STREAM_R + STREAM_BEND) + Vector3(0, BASIN_Y + 0.02, 0))
	p.emission_points = pts
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _drop_mesh(size: float) -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = size * 0.5
	sphere.height = size
	sphere.radial_segments = 6
	sphere.rings = 3
	# 빛을 받는 물방울: 낮에는 반짝이고 밤에는 어두워진다
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.96, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	mat.metallic_specular = 0.8
	sphere.material = mat
	return sphere


func _apply_season() -> void:
	var frozen := GameClock.season == GameClock.Season.WINTER
	for m in _surfaces:
		m.set_shader_parameter("frozen", 1.0 if frozen else 0.0)
	for s in _streams:
		s.visible = not frozen
	var low := Quality.preset == Quality.Preset.LOW
	_jet.amount = 14 if low else 28
	_splash.amount = 12 if low else 24
	_jet.emitting = not frozen
	_splash.emitting = not frozen
	_jet.visible = not frozen
	_splash.visible = not frozen


## 검사용
func is_flowing() -> bool:
	return _jet.emitting and _streams[0].visible
