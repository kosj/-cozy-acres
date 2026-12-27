extends Interactable
## 마을 게시판: 주민 부탁과 큰 주문(Requests)을 보고 물건을 건넨다. 부탁이 있으면 위에 빨간 압정 표시가 뜬다.

var _pin: MeshInstance3D


func _ready() -> void:
	super._ready()
	prompt = "게시판"
	radius = 1.1
	_pin = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	_pin.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Look.SEAL
	mat.emission_enabled = true
	mat.emission = Look.SEAL * 0.4
	_pin.material_override = mat
	_pin.position = Vector3(0, 2.25, 0)
	add_child(_pin)
	Requests.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if _pin.visible:
		_pin.position.y = 2.25 + sin(Time.get_ticks_msec() * 0.004) * 0.06


func _refresh() -> void:
	_pin.visible = not Requests.active.is_empty() or not Requests.big.is_empty()


func get_prompt(_player: Node3D) -> String:
	var n := Requests.active.size() + (0 if Requests.big.is_empty() else 1)
	return tr("게시판") if n == 0 else tr("게시판 (부탁 %d)") % n


func interact(_player: Node3D) -> void:
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs:
		dialogs.call("open_board")
