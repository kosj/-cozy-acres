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


func _make_envelope() -> Node3D:
	var root := Node3D.new()
	root.position.y = 1.75
	var paper := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.36, 0.24, 0.03)
	paper.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#F4E6C8")
	m.roughness = 0.9
	paper.material_override = m
	root.add_child(paper)
	var seal := MeshInstance3D.new()
	var s := CylinderMesh.new()
	s.top_radius = 0.045
	s.bottom_radius = 0.045
	s.height = 0.02
	seal.mesh = s
	seal.rotation_degrees.x = 90.0
	seal.position.z = 0.025
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("#B83A2B")
	seal.material_override = sm
	root.add_child(seal)
	return root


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
