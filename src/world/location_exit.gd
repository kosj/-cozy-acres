class_name LocationExit
extends Area3D
## 다른 장소로 가는 출입구. 플레이어가 들어서면 World.travel() 을 부른다.

@export var to: StringName = &"town"
## 도착한 장소의 Spawns/<이름> 표식에 선다.
@export var spawn: StringName = &"from_farm"
@export var size := Vector3(4.0, 2.0, 1.0)


func _ready() -> void:
	monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	add_child(shape)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		World.travel(to, spawn)
