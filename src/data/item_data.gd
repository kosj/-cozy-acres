class_name ItemData
extends Resource
## 아이템 정의 하나. data/items/*.tres 로 만든다. 코드를 고치지 않고 아이템을 늘릴 수 있다.

enum Kind { TOOL, SEED, PRODUCE, MATERIAL }
enum Tool { NONE, HOE, WATERING_CAN, AXE, PICKAXE }

@export var id: StringName
@export var display_name: String
@export var kind: Kind = Kind.MATERIAL
@export var tool: Tool = Tool.NONE
## 출하 상자에 넣었을 때 받는 값. 0이면 출하할 수 없다.
@export var sell_price: int = 0
## 상점 가격. 0이면 팔지 않는다.
@export var buy_price: int = 0
@export var stack_max: int = 99
## 씨앗이면 심었을 때 자랄 작물 id.
@export var crop_id: StringName
## 아이콘이 생기기 전까지 핫바에 쓰는 색.
@export var color: Color = Color(0.8, 0.8, 0.8)
@export var icon: Texture2D


func is_stackable() -> bool:
	return kind != Kind.TOOL
