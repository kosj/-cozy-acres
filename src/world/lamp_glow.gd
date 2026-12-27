class_name LampGlow
extends Node3D
## 등불 빛무리: 밤(과 비 오는 날)에만 켜지는 빛무리 사각형과 땅에 비친 빛 웅덩이(더하기 섞기).
## 실제 조명은 웹에서 비싸서 쓰지 않는다(town.gd 가로등과 같은 방식). 청사초롱·정자 등에 붙인다.

const COLOR := Color(1.0, 0.72, 0.38)

static var _halo_mat: StandardMaterial3D
static var _pool_mat: StandardMaterial3D
static var _last_frame := -1

var height := 1.3
var halo_size := 0.9
var pool_size := 4.0
var _root: Node3D


func _init(h := 1.3, halo := 0.9, pool := 4.0) -> void:
	height = h
	halo_size = halo
	pool_size = pool
	name = "LampGlow"


func _ready() -> void:
	if _halo_mat == null:
		_halo_mat = _material(true)
		_pool_mat = _material(false)
	_root = Node3D.new()
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(halo_size, halo_size)
	halo.mesh = quad
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position.y = height
	_root.add_child(halo)
	var pool := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(pool_size, pool_size)
	pool.mesh = plane
	pool.material_override = _pool_mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position.y = 0.035
	_root.add_child(pool)
	_root.visible = false
	add_child(_root)


func _process(_delta: float) -> void:
	var night := DayLighting.night_amount(GameClock.get_day_fraction(), 1.0 if World.is_raining() else 0.0)
	_root.visible = night > 0.01
	# 재질은 모두 같이 쓰므로 한 프레임에 한 번만 바꾼다
	if _root.visible and Engine.get_process_frames() != _last_frame:
		_last_frame = Engine.get_process_frames()
		_halo_mat.albedo_color = Color(COLOR, 0.9 * night)
		_pool_mat.albedo_color = Color(COLOR, 0.55 * night)


## 땅에 비친 빛 웅덩이 재질(주인공 초롱 PlayerLantern 도 쓴다. 밝기를 따로 바꾸도록 부를 때마다 새로 만든다)
static func pool_material() -> StandardMaterial3D:
	return _material(false)


static func _material(billboard: bool) -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.35))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = true
	return m
