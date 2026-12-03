class_name RainFx
extends Node3D
## 날씨·밤 입자: 비(빗줄기 + 튀는 물방울), 겨울 눈송이, 봄·여름 맑은 밤의 반딧불.
## 카메라가 보는 곳(플레이어 주변)만 따라다니며 그린다. 입자 수는 품질 프리셋에 맞춘다.

@export var follow_path: NodePath = ^"../Player"

const DROPS := {0: 260, 1: 480, 2: 760}  # Quality.Preset -> 빗줄기 수
const AREA := Vector3(15.0, 0.0, 13.0)

const FLAKES := {0: 240, 1: 420, 2: 640}
const FIREFLIES := {0: 18, 1: 32, 2: 48}

var _follow: Node3D
var _drops: CPUParticles3D
var _splash: CPUParticles3D
var _flakes: CPUParticles3D
var _fireflies: CPUParticles3D
var _firefly_check := 0.0


func _ready() -> void:
	_follow = get_node_or_null(follow_path) as Node3D
	_drops = _make_drops()
	_splash = _make_splash()
	_flakes = _make_flakes()
	_fireflies = _make_fireflies()
	World.weather_changed.connect(func(_w: StringName) -> void: _apply())
	EventBus.season_changed.connect(func(_s: int) -> void: _update_fireflies())
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply())
	_apply()


func _process(delta: float) -> void:
	if _follow:
		global_position = Vector3(_follow.global_position.x, 0.0, _follow.global_position.z)
	_firefly_check -= delta
	if _firefly_check <= 0.0:
		_firefly_check = 1.0
		_update_fireflies()


## 반딧불: 봄(15일부터)·여름의 맑은 밤.
func _update_fireflies() -> void:
	var s := GameClock.season
	var warm := s == GameClock.Season.SUMMER or (s == GameClock.Season.SPRING and GameClock.day >= 15)
	var on := warm and World.weather == World.SUNNY and DayLighting.night_amount(GameClock.get_day_fraction()) > 0.6
	if on != _fireflies.emitting:
		_fireflies.emitting = on
	_fireflies.visible = on or _fireflies.emitting


func _apply() -> void:
	var on := World.is_raining()
	_drops.amount = DROPS.get(Quality.preset, 400)
	_splash.amount = int(_drops.amount * 0.35)
	_drops.emitting = on
	_splash.emitting = on
	_drops.visible = on
	_splash.visible = on
	var snow := World.is_snowing()
	_flakes.amount = FLAKES.get(Quality.preset, 280)
	_flakes.emitting = snow
	_flakes.visible = snow
	_fireflies.amount = FIREFLIES.get(Quality.preset, 32)
	_update_fireflies()


func _make_flakes() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.9)
	mat.albedo_texture = _soft_dot()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.disable_receive_shadows = true
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.position = Vector3(0, 9.0, -2.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = AREA + Vector3(0, 0.5, 0)
	p.direction = Vector3(0.25, -1.0, 0.05)
	p.spread = 18.0
	p.gravity = Vector3(0, -0.15, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 1.5
	p.angular_velocity_min = -90.0
	p.angular_velocity_max = 90.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 14, 40))
	add_child(p)
	return p


## 동그란 빛 그림: 가운데 밝고 바깥으로 흐려진다(눈송이·반딧불).
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


func _make_fireflies() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.85, 1.0, 0.45, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.disable_receive_shadows = true
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.position = Vector3(0, 0.9, -1.5)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(11.0, 0.7, 9.0)
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.damping_min = 0.0
	p.damping_max = 0.05
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	# 깜빡임: 수명 동안 두 번 켜졌다 꺼진다
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0.0, 0.2, 0.35, 0.5, 0.7, 0.85, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
	p.color_ramp = blink
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 6, 40))
	add_child(p)
	return p


func _make_drops() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.022, 0.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.78, 0.84, 0.95, 0.38)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.disable_receive_shadows = true
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.lifetime = 0.75
	p.preprocess = 0.75
	p.position = Vector3(0, 11.0, -2.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = AREA + Vector3(0, 0.5, 0)
	p.direction = Vector3(0.06, -1.0, 0.0)
	p.spread = 2.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 16.0
	p.local_coords = false
	# 화면 밖 판정에 걸려 사라지지 않게 넉넉히 잡는다.
	p.visibility_aabb = AABB(Vector3(-20, -14, -20), Vector3(40, 16, 40))
	add_child(p)
	return p


func _make_splash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 0.9, 1.0, 0.35)
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	plane.material = mat
	p.mesh = plane
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.lifetime = 0.35
	p.position = Vector3(0, 0.04, -2.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = AREA
	p.direction = Vector3.UP
	p.spread = 0.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	p.local_coords = false
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.3))
	curve.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 4, 40))
	add_child(p)
	return p
