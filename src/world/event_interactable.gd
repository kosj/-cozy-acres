extends Interactable
## 시그널 하나만 보내는 단순한 상호작용 물체(상점 진열대, 집 문 등).
## action 에 따라 EventBus 의 시그널을 보낸다.

enum Action { SHOP, SLEEP }

@export var action: Action = Action.SHOP


func interact(_player: Node3D) -> void:
	match action:
		Action.SHOP:
			EventBus.open_shop.emit()
		Action.SLEEP:
			AudioDirector.play_sfx("sfx_door_open", -4.0, 0.0)
			EventBus.request_sleep.emit()
