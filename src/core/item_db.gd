extends Node
## data/items, data/crops 폴더의 .tres 를 모두 읽어 id로 찾게 해 준다.

const ITEM_DIR := "res://data/items"
const CROP_DIR := "res://data/crops"

var items: Dictionary = {}  # StringName -> ItemData
var crops: Dictionary = {}  # StringName -> CropData


func _ready() -> void:
	for res in _load_dir(ITEM_DIR):
		if res is ItemData:
			items[res.id] = res
	for res in _load_dir(CROP_DIR):
		if res is CropData:
			crops[res.id] = res


func item(id: StringName) -> ItemData:
	return items.get(id)


func crop(id: StringName) -> CropData:
	return crops.get(id)


## 상점에서 파는 아이템, 가격 순.
func shop_items() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in items.values():
		if it.buy_price > 0:
			out.append(it)
	out.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.buy_price < b.buy_price)
	return out


func _load_dir(path: String) -> Array[Resource]:
	var out: Array[Resource] = []
	# ResourceLoader.list_directory 는 내보낸 빌드의 .remap 도 원래 이름으로 돌려준다.
	for f in ResourceLoader.list_directory(path):
		var file_name := f.trim_suffix(".remap")
		if file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var res := load(path.path_join(file_name))
			if res:
				out.append(res)
	return out
