class_name RainFx
extends Node3D
## 비: 떨어지는 빗줄기와 땅에 튀는 물방울. 카메라가 보는 곳(플레이어 주변)만 따라다니며 그린다.
## 입자 수는 품질 프리셋에 맞춘다. 각각 CPUParticles3D 하나라 드로우콜은 2개다.

@export var follow_path: NodePath = ^"../Player"

const DROPS := {0: 260, 1: 480, 2: 760}  # Quality.Preset -> 빗줄기 수
const AREA := Vector3(15.0, 0.0, 13.0)

var _follow: Node3D
var _drops: CPUParticles3D
var _splash: CPUParticles3D


func _ready() -> void:
	_follow = get_node_or_null(follow_path) as Node3D
	_drops = _make_drops()
	_splash = _make_splash()
	World.weather_changed.connect(func(_w: StringName) -> void: _apply())
	EventBus.quality_changed.connect(func(_p: int) -> void: _apply())
	_apply()


func _process(_delta: float) -> void:
	if _follow:
		global_position = Vector3(_follow.global_position.x, 0.0, _follow.global_position.z)


func _apply() -> void:
	var on := World.is_raining()
	_drops.amount = DROPS.get(Quality.preset, 400)
	_splash.amount = int(_drops.amount * 0.35)
	_drops.emitting = on
	_splash.emitting = on
	_drops.visible = on
	_splash.visible = on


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
