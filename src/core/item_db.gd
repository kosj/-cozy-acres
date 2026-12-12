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


## 상점에서 파는 아이템, 가격 순. season 을 주면 그 계절에 심을 수 있는 씨앗만,
## day 를 주면 그 날짜부터 파는 것만.
func shop_items(season: int = -1, day: int = 99) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in items.values():
		if it.buy_price <= 0 or it.shop_from_day > day or (day <= 28 and it.shop_until_day < day):
			continue
		# 꽃다발은 누군가와 사귈 만큼 친해지면(결혼 후보가 7하트) 들어온다
		if it.kind == ItemData.Kind.GIFT and not Romance.bouquet_on_sale():
			continue
		if season >= 0 and it.kind == ItemData.Kind.SEED:
			var c := crop(it.crop_id)
			if c == null or not c.seasons.has(season):
				continue
		out.append(it)
	out.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.buy_price < b.buy_price)
	return out


## 가게에서 실제로 받는 값. 씨앗은 미라와 3하트가 되면 단골 할인 10%, 10하트면 20%(Relationships 혜택).
func shop_price(it: ItemData) -> int:
	if it.kind == ItemData.Kind.SEED:
		var off := Relationships.seed_discount()
		if off > 0.0:
			return maxi(1, roundi(it.buy_price * (1.0 - off)))
	return it.buy_price


## 오늘 잡화점이 파는 것. 겨울에 온실이 있으면 온실에 심을 씨앗(봄·여름·가을 씨앗, 하루만 파는 것은 빼고)을 판다.
func shop_stock(season: int, day: int) -> Array[ItemData]:
	var out := shop_items(season, day)
	if season == GameClock.Season.WINTER and Buildings.is_built(Buildings.GREENHOUSE):
		out.append_array(greenhouse_seeds())
		out.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.buy_price < b.buy_price)
	return out


func greenhouse_seeds() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for it: ItemData in items.values():
		if it.kind == ItemData.Kind.SEED and it.buy_price > 0 and it.shop_from_day <= 1 and crop(it.crop_id) != null:
			out.append(it)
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
