class_name ForageSpot
extends Interactable
## 땅에 놓인 채집물 하나: 그림 한 장(세워 둔 종이 인형처럼 카메라를 본다)과 둥근 그림자.
## 살짝 위아래로 흔들려 눈에 띈다. 다가가 "줍기"를 누르면 Forage.pick.

const SIZE := 0.8

var location: StringName
var index := -1
var item_id: StringName
var _sprite: MeshInstance3D
var _t := 0.0


func setup(loc: StringName, i: int, id: StringName) -> ForageSpot:
	location = loc
	index = i
	item_id = id
	prompt = "줍기"
	radius = 0.5
	position = Forage.spot_position(loc, i)
	return self


func _ready() -> void:
	super._ready()
	var item := ItemDB.item(item_id)
	# 세워 둔 그림 한 장: 늘 카메라를 본다(위에서 내려다봐도 납작해지지 않게).
	_sprite = MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(SIZE, SIZE)
	_sprite.mesh = card
	var pic := StandardMaterial3D.new()
	pic.albedo_texture = item.icon if item else null
	pic.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pic.alpha_scissor_threshold = 0.4
	pic.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED  # 카메라를 똑바로 봐서 납작해 보이지 않게
	pic.cull_mode = BaseMaterial3D.CULL_DISABLED
	pic.roughness = 1.0
	pic.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR  # 아이콘은 밉맵이 없다
	_sprite.material_override = pic
	_sprite.position.y = SIZE * 0.5
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)
	var shadow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.42)
	quad.orientation = PlaneMesh.FACE_Y
	shadow.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.35))
	g.set_color(1, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	mat.albedo_texture = tex
	shadow.material_override = mat
	shadow.position.y = 0.02
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_t = float(index) * 0.7
	# 반짝임: 가끔 작은 빛 알갱이가 위로 떠오른다(멀리서도 눈에 띄게)
	var glint := CPUParticles3D.new()
	var dot := QuadMesh.new()
	dot.size = Vector2(0.07, 0.07)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.albedo_color = Color(1.0, 0.95, 0.7)
	gm.vertex_color_use_as_albedo = true
	dot.material = gm
	glint.mesh = dot
	glint.amount = 3
	glint.lifetime = 1.6
	glint.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	glint.emission_sphere_radius = 0.3
	glint.position.y = SIZE * 0.6
	glint.direction = Vector3.UP
	glint.spread = 20.0
	glint.gravity = Vector3.ZERO
	glint.initial_velocity_min = 0.15
	glint.initial_velocity_max = 0.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	glint.color_ramp = fade
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glint)


func _process(delta: float) -> void:
	_t += delta
	_sprite.position.y = SIZE * 0.5 + 0.04 + sin(_t * 2.2) * 0.035
	# 처음 가까이 오면 한 번 알려 준다
	if not Hints.shown.has(&"forage_near") and int(_t * 4.0) % 4 == 0:
		var player := get_tree().get_first_node_in_group(&"player") as Node3D
		if player and player.global_position.distance_to(global_position) < 4.0:
			Hints.show(&"forage_near")


func interact(_player: Node3D) -> void:
	if Forage.pick(location, index) != &"":
		queue_free()
