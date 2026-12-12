class_name ItemData
extends Resource
## 아이템 정의 하나. data/items/*.tres 로 만든다. 코드를 고치지 않고 아이템을 늘릴 수 있다.

## PLACEABLE: 밭에 놓는 물건(스프링클러). 놓으면 가방에서 빠지고, 곡괭이로 다시 줍는다.
enum Kind { TOOL, SEED, PRODUCE, MATERIAL, PLACEABLE }
enum Tool { NONE, HOE, WATERING_CAN, AXE, PICKAXE, ROD }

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
## 상점이 이 계절 이 날짜부터 판다(딸기처럼 봄 중순에 들어오는 씨앗).
@export var shop_from_day: int = 1
## 이 날짜까지만 판다. 딸기 씨앗은 13일 하루만 들어온다(기준 게임의 봄 축제와 같은 자리).
@export var shop_until_day: int = 28
@export var crop_id: StringName
## 아이콘이 생기기 전까지 핫바에 쓰는 색.
@export var color: Color = Color(0.8, 0.8, 0.8)
@export var icon: Texture2D


func is_stackable() -> bool:
	return kind != Kind.TOOL
