class_name PetDog
extends Interactable
## 농장 강아지(Pet). 낮에는 플레이어를 졸졸 따라다니거나 개집 둘레를 돌아다니고,
## 밤(20시 뒤)과 비 오는 날에는 개집 앞에 웅크리고 있다. 다가가 행동하면 쓰다듬는다(처음엔 이름 짓기).
## 뼈대 없이 셰이더(pet_wiggle)로 다리·꼬리·고개를 움직인다.

const MODEL := "res://assets/models/characters/pet_puppy.glb"
const SHADER := preload("res://assets/shaders/pet_wiggle.gdshader")
const RUN_SPEED := 2.6
const WALK_SPEED := 1.2
const FOLLOW_NEAR := 1.6
const FOLLOW_FAR := 2.8
const FOLLOW_RANGE := 14.0
const YARD := Rect2(-13.0, -9.0, 32.0, 29.0)

var home := Vector3.ZERO
var player: Node3D

var _mat: ShaderMaterial
var _target := Vector3.ZERO
var _speed := 0.0
var _phase := 0.0
var _wag_t := 0.0
var _wag_amp := 0.3
var _excited := 0.0
var _think := 0.0
var _facing := Vector3.BACK
var _rng := RandomNumberGenerator.new()
var _visual: Node3D
var _body: AnimatableBody3D


func _ready() -> void:
	add_to_group(&"pet")
	super._ready()
	name = "PetDog"
	radius = 0.6
	_rng.randomize()
	_build()
	global_position = home
	_target = home
	_think = 0.5


func _build() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	if ResourceLoader.exists(MODEL):
		var model := (ResKeep.load_kept(MODEL) as PackedScene).instantiate()
		_visual.add_child(model)
		_apply_shader(model)
	else:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.3, 0.35, 0.5)
		mi.mesh = b
		mi.position.y = 0.2
		_visual.add_child(mi)
	_body = AnimatableBody3D.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.18
	cap.height = 0.5
	shape.shape = cap
	shape.rotation_degrees.x = 90.0
	shape.position.y = 0.25
	_body.add_child(shape)
	_body.sync_to_physics = false
	add_child(_body)


## 원래 재질의 그림을 가져와 꼬리·다리를 움직이는 셰이더로 바꾼다. 기준선은 메시 크기에 맞춘다.
func _apply_shader(model: Node) -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var src := mi.get_active_material(0) as BaseMaterial3D
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		if src:
			_mat.set_shader_parameter("albedo_tex", src.albedo_texture)
			if src.normal_enabled and src.normal_texture:
				_mat.set_shader_parameter("normal_tex", src.normal_texture)
				_mat.set_shader_parameter("has_normal", true)
		var a := mi.get_aabb()
		var h := a.size.y
		var lo := a.position
		_mat.set_shader_parameter("leg_top", lo.y + h * 0.34)
		_mat.set_shader_parameter("stride", a.size.z * 0.14)
		_mat.set_shader_parameter("tail_z", lo.z + a.size.z * 0.27)
		_mat.set_shader_parameter("tail_y", lo.y + h * 0.55)
		_mat.set_shader_parameter("head_z", lo.z + a.size.z * 0.62)
		_mat.set_shader_parameter("head_y", lo.y + h * 0.52)
		mi.material_override = _mat


# ---------------------------------------------------------------- 움직임

func _at_home_time() -> bool:
	return GameClock.minutes >= 20 * 60 or World.is_raining()


func _process(delta: float) -> void:
	_think -= delta
	_excited = maxf(0.0, _excited - delta)
	if _think <= 0.0:
		_decide()
	var to := _target - global_position
	to.y = 0.0
	var moving := to.length() > 0.08 and _speed > 0.0
	if moving:
		var step := minf(to.length(), _speed * delta)
		global_position += to.normalized() * step
		# 연못에는 들어가지 않고 물가를 따라 돈다
		global_position = FarmPond.push_out(global_position, 0.35)
		_facing = _facing.slerp(to.normalized(), minf(1.0, delta * 8.0)).normalized()
	elif player and global_position.distance_to(player.global_position) < 4.0 and not _at_home_time():
		var look := player.global_position - global_position
		look.y = 0.0
		if look.length() > 0.1:
			_facing = _facing.slerp(look.normalized(), minf(1.0, delta * 3.0)).normalized()
	rotation.y = atan2(_facing.x, _facing.z)
	_animate(moving, delta)


## 몇 초마다 어디로 갈지 정한다.
func _decide() -> void:
	_think = _rng.randf_range(0.4, 0.9)
	if _at_home_time():
		_target = home
		_speed = WALK_SPEED
		return
	if player and global_position.distance_to(player.global_position) < FOLLOW_RANGE and not player.get("fishing"):
		var d := global_position.distance_to(player.global_position)
		if d > FOLLOW_FAR:
			# 플레이어 뒤쪽 옆자리로 달려간다
			var behind := player.global_position + (global_position - player.global_position).normalized() * FOLLOW_NEAR
			_target = _clamp_yard(behind)
			_speed = RUN_SPEED if d > 5.0 else WALK_SPEED * 1.4
			return
		if d < FOLLOW_NEAR * 0.7:
			_target = _clamp_yard(global_position + (global_position - player.global_position).normalized() * 0.8)
			_speed = WALK_SPEED
			return
		_speed = 0.0
		_target = global_position
		if _rng.randf() < 0.15:
			_think = _rng.randf_range(2.0, 4.0)
		return
	# 혼자 개집 둘레를 돌아다닌다
	if _rng.randf() < 0.5:
		var a := _rng.randf() * TAU
		_target = _clamp_yard(home + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.0, 5.0))
		_speed = WALK_SPEED
		_think = _rng.randf_range(3.0, 6.0)
	else:
		_speed = 0.0
		_target = global_position
		_think = _rng.randf_range(2.0, 5.0)


func _clamp_yard(p: Vector3) -> Vector3:
	return FarmPond.push_out(Vector3(clampf(p.x, YARD.position.x, YARD.end.x), 0.0, clampf(p.z, YARD.position.y, YARD.end.y)), 0.35)


func _animate(moving: bool, delta: float) -> void:
	if _mat == null:
		return
	var amount := clampf(_speed / RUN_SPEED * 1.4, 0.0, 1.0) if moving else 0.0
	_phase += delta * (6.0 + 8.0 * amount) * (1.0 if moving else 0.0)
	var sleepy := _at_home_time() and not moving
	_wag_t += delta * (14.0 if _excited > 0.0 else (3.0 if sleepy else 9.0))
	var amp := 0.55 if _excited > 0.0 else (0.08 if sleepy else 0.3)
	_wag_amp = lerpf(_wag_amp, amp, minf(1.0, delta * 4.0))
	_mat.set_shader_parameter("walk_phase", _phase)
	_mat.set_shader_parameter("walk_amount", amount)
	_mat.set_shader_parameter("wag", sin(_wag_t) * _wag_amp)
	var nod := -0.25 if sleepy else (sin(_wag_t * 0.25) * 0.06 + (0.12 * sin(_wag_t * 0.5) if _excited > 0.0 else 0.0))
	_mat.set_shader_parameter("nod", nod)
	# 걷는 동안 몸이 통통 튄다
	_visual.position.y = absf(sin(_phase)) * 0.025 * amount
	_visual.scale = Vector3(1.0, 0.94 if sleepy else 1.0, 1.0)


# ---------------------------------------------------------------- 쓰다듬기

func get_prompt(_player: Node3D) -> String:
	if not Pet.named():
		return tr("이름 지어 주기")
	return tr("%s 쓰다듬기") % Pet.pet_name() if not Pet.petted_today else Pet.pet_name()


func interact(_player: Node3D) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null:
		return
	if not Pet.named():
		AudioDirector.play_sfx("sfx_dog_bark")
		var names := PackedStringArray()
		for n: String in Pet.NAMES:
			names.append(tr(n))
		var pick: int = await dialogs.pick(tr("하얀 강아지가 꼬리를 흔들어요. 이름을 지어 줄까요?"), names, tr("도담이 길에서 데려온 진돗개 강아지예요. 이제 이 농장 식구예요."))
		if pick < 0:
			return
		Pet.set_name_index(pick)
		EventBus.toast.emit(tr("강아지 이름을 %s(이)라고 지었어요!") % Pet.pet_name())
	_excited = 2.5
	_speed = 0.0
	_target = global_position
	_think = 2.5
	if Pet.pet():
		AudioDirector.play_sfx("sfx_dog_happy")
		_hearts()
		var found := Pet.take_found()
		if found != "":
			AudioDirector.play_ui("ui_quest_done")
			EventBus.toast.emit(found)
	else:
		AudioDirector.play_sfx("sfx_dog_bark", -4.0)


## 머리 위로 작은 하트가 떠오른다.
func _hearts() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 5
	p.lifetime = 1.2
	p.explosiveness = 0.6
	p.position.y = 0.65
	p.direction = Vector3.UP
	p.spread = 35.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _heart_texture()
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


static var _heart_tex: ImageTexture


static func _heart_texture() -> ImageTexture:
	if _heart_tex:
		return _heart_tex
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x - n * 0.5) / (n * 0.42)
			var v := -(y - n * 0.55) / (n * 0.42)
			var f := pow(u * u + v * v - 1.0, 3.0) - u * u * v * v * v
			img.set_pixel(x, y, Color(0.93, 0.4, 0.5, 1.0) if f <= 0.0 else Color(0, 0, 0, 0))
	_heart_tex = ImageTexture.create_from_image(img)
	return _heart_tex
