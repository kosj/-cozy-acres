class_name Interactable
extends Node3D
## 플레이어가 다가가 "행동"을 누르면 반응하는 물체의 공통 부분.
## 출하 상자, 상점, 집 문 등이 이 스크립트를 이어받아 interact()를 채운다.
## StaticBody3D 같은 Node3D 계열 노드에 붙일 수 있다.

const GROUP := &"interactable"

## 화면과 터치 버튼에 보일 짧은 이름(한국어 원문, 보일 때 tr로 옮긴다).
@export var prompt: String = "살펴보기"
## 물체 중심에서 이 거리 + 플레이어 손 닿는 거리 안이면 상호작용할 수 있다(m).
@export var radius: float = 0.7


func _ready() -> void:
	add_to_group(GROUP)


func interact(_player: Node3D) -> void:
	pass


## 화면 안내와 터치 버튼에 보일 이름. 상황에 따라 바꿀 때 덮어쓴다.
func get_prompt(_player: Node3D) -> String:
	return tr(prompt)


## 지금 상호작용할 수 있는지. 가방 상태 등에 따라 막을 때 덮어쓴다.
func can_interact(_player: Node3D) -> bool:
	return true
