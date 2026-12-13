extends Node
## 농장 마당 꾸미기. 꾸미기 물건(ItemData.Kind.DECOR)을 들고 빈 마당 칸에 쓰면 놓이고,
## 놓인 물건에 다가가 행동하면 돌리거나 가방으로 되찾는다. 밭·연못·건물 자리·길 입구에는 놓지 못한다.
## 칸 하나 = 1 m (밭 칸과 같은 격자). 여러 칸을 차지하는 물건은 왼쪽 위 칸(앵커)에 기록한다.
## 저장 대상(농장 씬 밖 autoload 라서 장소를 옮겨도 남는다). 모습은 farm.gd 가 만든다(world/decor_piece.gd).

signal changed

## 마당 경계(칸). 이 밖은 숲이라 놓을 수 없다.
const YARD := Rect2i(-14, -9, 34, 30)

var save_key := "decorations"
## 앵커 칸 -> {"id": StringName, "rot": 0~3}
var placed: Dictionary = {}
## farm.gd 가 알려 주는, 놓을 수 없는 칸(건물·상자·우체통·가마솥·개집 둘레, 길 입구)
var blocked: Dictionary = {}


func _ready() -> void:
	add_to_group(&"saveable")


## 물건이 차지하는 칸들
func cells_of(anchor: Vector2i, id: StringName, rot: int) -> Array[Vector2i]:
	var it := ItemDB.item(id)
	var fp := it.footprint if it else Vector2i.ONE
	if rot % 2 == 1:
		fp = Vector2i(fp.y, fp.x)
	var out: Array[Vector2i] = []
	for x in fp.x:
		for z in fp.y:
			out.append(anchor + Vector2i(x, z))
	return out


## 칸을 차지한 물건의 앵커(없으면 null)
func anchor_at(cell: Vector2i) -> Variant:
	for a: Vector2i in placed:
		if cell in cells_of(a, placed[a]["id"], placed[a]["rot"]):
			return a
	return null


func can_place(anchor: Vector2i, id: StringName, rot: int, grid: FarmGrid) -> bool:
	for c in cells_of(anchor, id, rot):
		if not YARD.has_point(c) or blocked.has(c) or anchor_at(c) != null:
			return false
		if grid and (grid.in_area(c) or grid.in_greenhouse(c) or grid.is_water(c) or grid.debris_at(c) != &""):
			return false
	return true


func place(anchor: Vector2i, id: StringName, rot: int, grid: FarmGrid) -> bool:
	if not can_place(anchor, id, rot, grid):
		return false
	placed[anchor] = {"id": id, "rot": rot % 4}
	changed.emit()
	return true


## 물 칸이나 막힌 칸에 걸린 물건(연못이 넓어지기 전 저장 등)을 가까운 빈 칸으로 옮긴다.
## 옮길 데가 없으면 가방으로, 가방도 가득하면 그대로 둔다. 옮긴 수.
func settle(grid: FarmGrid, emit := true) -> int:
	var moved := 0
	for a: Vector2i in placed.keys():
		var e: Dictionary = placed[a]
		var bad := false
		for c in cells_of(a, e["id"], int(e["rot"])):
			if blocked.has(c) or (grid and grid.is_water(c)):
				bad = true
		if not bad:
			continue
		placed.erase(a)
		var spot: Variant = null
		for r in range(1, 8):
			for dx in range(-r, r + 1):
				for dz in range(-r, r + 1):
					if spot == null and maxi(absi(dx), absi(dz)) == r and can_place(a + Vector2i(dx, dz), e["id"], int(e["rot"]), grid):
						spot = a + Vector2i(dx, dz)
		if spot != null:
			placed[spot] = e
		elif Inventory.can_add(e["id"], 1):
			Inventory.add_item(e["id"], 1)
		else:
			placed[a] = e
			continue
		moved += 1
	if moved > 0 and emit:
		changed.emit()
	return moved


## 되찾는다(가방이 가득하면 못 한다). 되찾은 물건 id(못 했으면 &"").
func take(anchor: Vector2i) -> StringName:
	if not placed.has(anchor):
		return &""
	var id: StringName = placed[anchor]["id"]
	if not Inventory.can_add(id, 1):
		return &""
	placed.erase(anchor)
	Inventory.add_item(id, 1)
	changed.emit()
	return id


## 돌린다(90°). 돌린 자리에 걸리면 그대로 둔다. 돌렸으면 true.
func rotate(anchor: Vector2i, grid: FarmGrid) -> bool:
	if not placed.has(anchor):
		return false
	var e: Dictionary = placed[anchor]
	var rot := (int(e["rot"]) + 1) % 4
	placed.erase(anchor)
	if can_place(anchor, e["id"], rot, grid):
		placed[anchor] = {"id": e["id"], "rot": rot}
		changed.emit()
		return true
	placed[anchor] = e
	return false


func count() -> int:
	return placed.size()


func kinds() -> int:
	var k := {}
	for a: Vector2i in placed:
		k[placed[a]["id"]] = true
	return k.size()


func reset() -> void:
	placed.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var out := []
	for a: Vector2i in placed:
		out.append({"x": a.x, "z": a.y, "id": String(placed[a]["id"]), "rot": int(placed[a]["rot"])})
	return {"placed": out}


func from_dict(d: Dictionary) -> void:
	reset()
	for e: Dictionary in d.get("placed", []):
		placed[Vector2i(int(e["x"]), int(e["z"]))] = {"id": StringName(e["id"]), "rot": int(e.get("rot", 0))}
	changed.emit()
