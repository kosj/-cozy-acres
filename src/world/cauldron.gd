extends Interactable
## 집 옆 아궁이와 가마솥(Cooking). 요리법을 하나라도 알면 요리 창을 연다.
## 김이 조금씩 오른다(요리할 수 있을 때).

const MODEL := "res://assets/models/props/prop_cauldron.glb"

var _steam: CPUParticles3D


func _ready() -> void:
	super._ready()
	prompt = "요리하기"
	radius = 0.9
	if ResourceLoader.exists(MODEL):
		add_child((ResKeep.load_kept(MODEL) as PackedScene).instantiate())
	else:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.45
		c.bottom_radius = 0.55
		c.height = 0.8
		mi.mesh = c
		mi.position.y = 0.4
		add_child(mi)
	_steam = CPUParticles3D.new()
	_steam.amount = 6
	_steam.lifetime = 2.4
	_steam.position.y = 1.1
	_steam.direction = Vector3.UP
	_steam.spread = 12.0
	_steam.gravity = Vector3(0, 0.25, 0)
	_steam.initial_velocity_min = 0.15
	_steam.initial_velocity_max = 0.3
	_steam.scale_amount_min = 0.25
	_steam.scale_amount_max = 0.45
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.22)
	m.albedo_texture = _soft_dot()
	q.material = m
	_steam.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.25, Color(1, 1, 1, 1.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_steam.color_ramp = fade
	add_child(_steam)
	Cooking.changed.connect(func() -> void: _steam.emitting = not Cooking.known.is_empty())
	_steam.emitting = not Cooking.known.is_empty()


static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


func interact(_player: Node3D) -> void:
	if Cooking.known.is_empty():
		EventBus.toast.emit(tr("아직 아는 요리법이 없어요. 마을 국숫집 윤슬과 친해져 보세요"))
		AudioDirector.play_ui("ui_error")
		return
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs:
		AudioDirector.play_sfx("sfx_cook", -6.0)
		dialogs.call("open_cooking")
