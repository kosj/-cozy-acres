extends Interactable
## 농장 우체통(Mail). 안 읽은 편지가 있으면 위에 작은 봉투가 떠서 까딱거린다.

const MODEL := "res://assets/models/props/prop_mailbox.glb"

var _envelope: Node3D
var _t := 0.0


func _ready() -> void:
	super._ready()
	prompt = "우체통"
	radius = 0.8
	if ResourceLoader.exists(MODEL):
		add_child((ResKeep.load_kept(MODEL) as PackedScene).instantiate())
	else:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.4, 1.2, 0.4)
		mi.mesh = box
		mi.position.y = 0.6
		add_child(mi)
	_envelope = _make_envelope()
	add_child(_envelope)
	Mail.changed.connect(_refresh)
	_refresh()


## 크래프트지 봉투: 접힌 덮개(세모)와 덮개 끝의 초록 봉랍.
## 흰 네모 한가운데 빨간 동그라미는 멀리서 일장기로 보여 쓰지 않는다.
func _make_envelope() -> Node3D:
	var root := Node3D.new()
	root.position.y = 1.75
	var box := BoxMesh.new()
	box.size = Vector3(0.38, 0.26, 0.03)
	_part(root, box, Color("#D9B07A"))
	# 덮개는 앞뒤 모두(까딱거리며 돌아서 뒤도 보인다)
	for side: float in [1.0, -1.0]:
		var edge := PrismMesh.new()
		edge.size = Vector3(0.38, 0.17, 0.008)
		_part(root, edge, Color("#6B4A2B"), Vector3(0, 0.045, 0.017 * side), Vector3(0, 0, 180))
		var flap := PrismMesh.new()
		flap.size = Vector3(0.34, 0.145, 0.008)
		_part(root, flap, Color("#F0D3A0"), Vector3(0, 0.0555, 0.021 * side), Vector3(0, 0, 180))
		var seal := CylinderMesh.new()
		seal.top_radius = 0.03
		seal.bottom_radius = 0.03
		seal.height = 0.014
		_part(root, seal, Color("#4F7F3A"), Vector3(0, -0.02, 0.026 * side), Vector3(90, 0, 0))
	return root


func _part(root: Node3D, mesh: Mesh, color: Color, at := Vector3.ZERO, turn := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees = turn
	root.add_child(mi)


func _refresh() -> void:
	_envelope.visible = Mail.unread() > 0


func _process(delta: float) -> void:
	if not _envelope.visible:
		return
	_t += delta
	_envelope.position.y = 1.75 + sin(_t * 3.0) * 0.06
	_envelope.rotation.y = sin(_t * 1.3) * 0.5


func get_prompt(_player: Node3D) -> String:
	var n := Mail.unread()
	return tr("편지 읽기 (%d)") % n if n > 0 else tr("우체통")


func interact(_player: Node3D) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs:
		AudioDirector.play_sfx("sfx_mailbox", -2.0)
		dialogs.call("open_mail")
