extends Location
## 농장. 밭, 집(잠자기), 출하 상자, 연못이 있고 남쪽 길로 마을에 간다.
## 하루가 끝날 때 World 가 settle_shipping() 과 advance_night() 를 부른다.

## 농장 둘레 나무. 위치마다 크기와 방향을 조금씩 달리하고 바람에 흔들리게 한다.
const TREE := preload("res://assets/models/trees/tree_oak.glb")
const SIGNPOST := preload("res://assets/models/props/prop_signpost.glb")
## 표지판 글씨: 손으로 쓴 간판 느낌(UI 손글씨와 같은 글꼴).
const FONT := preload("res://assets/fonts/Gaegu-Bold.ttf")
const TREE_SPOTS := [
	Vector3(-12, 0, 2), Vector3(-13, 0, -6), Vector3(19, 0, -3), Vector3(18, 0, 14),
	Vector3(4, 0, 16), Vector3(-10, 0, 14), Vector3(21, 0, 6), Vector3(-15, 0, 9),
	Vector3(12, 0, 20), Vector3(15, 0, 23), Vector3(4, 0, 23), Vector3(-4, 0, 19),
]

@onready var _player: Player = $Player
@onready var _grid: FarmGrid = $FarmGrid
@onready var _bin: Node = $Props/ShippingBin
@onready var _cursor: MeshInstance3D = $TileCursor
var _reach_cursors: Array[MeshInstance3D] = []


func _build() -> void:
	_player.grid = _grid
	_register_pond()
	_place_fences()
	_spawn_trees()
	_place_town_sign()
	_place_chest()
	_place_greenhouse()
	_place_snowman()
	_place_mailbox()
	_place_cauldron()
	_place_doghouse()
	_place_markers()
	_register_decor_blocks()
	_dress()
	var cursor_mat := _cursor.mesh.surface_get_material(0) as StandardMaterial3D
	cursor_mat.albedo_texture = cursor_texture()
	cursor_mat.albedo_color = Color(1.0, 0.97, 0.85, 0.95)
	for i in 4:
		var ghost := _cursor.duplicate() as MeshInstance3D
		ghost.transparency = 0.55
		ghost.visible = false
		add_child(ghost)
		_reach_cursors.append(ghost)
	_player.target_changed.connect(_on_target_changed)
	Inventory.changed.connect(_refresh_cursor)
	PlayerState.tools_changed.connect(_refresh_cursor)
	_player.facing_cell_changed.connect(_refresh_cursor.unbind(1))
	_on_target_changed(_player.target_cell)
	EventBus.request_sleep.connect(_on_request_sleep)
	_build_decor()
	Decorations.changed.connect(_build_decor)
	_spawn_pet()
	_spawn_spouse()
	Romance.changed.connect(_spawn_spouse)
	Pet.changed.connect(_spawn_pet)
	EventBus.day_started.connect(_on_day_started_help)
	Romance.apply_farm_help(_grid)
	Quality.benchmark()


func _refresh_cursor() -> void:
	_on_target_changed(_player.target_cell)


## 겨눈 칸 표시를 보일지: 밭·온실 안, 꾸미기 물건을 들었을 때, 물뿌리개·낚싯대로 물을 겨눌 때.
## 길이나 마당처럼 할 일이 없는 칸에는 띄우지 않는다(누르면 될 것처럼 보이지 않게).
func _cursor_matters(cell: Vector2i, item: ItemData) -> bool:
	if _grid.in_area(cell):
		return true
	if item == null:
		return false
	if item.kind == ItemData.Kind.DECOR:
		return true
	return _grid.is_water(cell) and item.tool in [ItemData.Tool.WATERING_CAN, ItemData.Tool.ROD]


## 칸 표시 그림: 둥근 모서리 테두리는 또렷하게, 안은 아주 옅게(흙과 작물 색이 그대로 보이게).
static var _cursor_tex: ImageTexture


static func cursor_texture() -> ImageTexture:
	if _cursor_tex:
		return _cursor_tex
	const N := 64
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / N * 2.0 - Vector2.ONE
			# 둥근 네모까지의 거리(안쪽 음수)
			var q := p.abs() - Vector2(0.70, 0.70)
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 0.22
			var line := 1.0 - smoothstep(0.045, 0.075, absf(d + 0.06))
			var fill := 0.16 * (1.0 - smoothstep(-0.06, -0.02, d))
			# 테두리 네 변 가운데는 비워 모서리 괄호처럼 보이게
			var corner := smoothstep(0.22, 0.34, minf(absf(p.x), absf(p.y)))
			img.set_pixel(x, y, Color(1, 1, 1, maxf(line * lerpf(0.35, 1.0, corner), fill)))
	img.generate_mipmaps()
	_cursor_tex = ImageTexture.create_from_image(img)
	return _cursor_tex


func _on_target_changed(cell: Vector2i) -> void:
	_cursor.position = Player.cell_center(cell) + Vector3(0.0, 0.06, 0.0)
	# 손본 괭이·물뿌리개를 들고 있으면 함께 닿는 칸도 흐리게 보여 준다.
	var item := Inventory.selected_item()
	_cursor.visible = _cursor_matters(cell, item)
	var cells: Array[Vector2i] = []
	if item and item.kind == ItemData.Kind.TOOL and item.tool in [ItemData.Tool.HOE, ItemData.Tool.WATERING_CAN]:
		cells = _player.reach_cells(cell, PlayerState.reach(item.id)).slice(1)
	elif item and item.kind == ItemData.Kind.PLACEABLE:
		# 스프링클러를 들고 있으면 물이 닿을 둘레 네 칸을 보여 준다.
		for d in FarmGrid.SPRINKLER_REACH:
			cells.append(cell + d)
	var decor := item != null and item.kind == ItemData.Kind.DECOR
	if decor:
		# 꾸미기 물건을 들고 있으면 차지할 칸을 보여 준다.
		cells = Decorations.cells_of(cell, item.id, 0).slice(1)
	for i in _reach_cursors.size():
		var ghost: MeshInstance3D = _reach_cursors[i]
		ghost.visible = i < cells.size() and (decor or _grid.in_area(cells[i]))
		if ghost.visible:
			ghost.position = Player.cell_center(cells[i]) + Vector3(0.0, 0.06, 0.0)


# ---------------------------------------------------------------- 하루 흐름

## 집 문에서 "잠자기"를 고르면 이 시그널이 온다.
func _on_request_sleep() -> void:
	if World.auto_continue:
		GameClock.end_day(false)
		return
	EventBus.toast.emit("")  # 남은 알림 지우기
	var dialog := get_tree().get_first_node_in_group(&"dialogs")
	if dialog and dialog.has_method("confirm"):
		var ok: bool = await dialog.confirm(tr("오늘은 이만 잘까요?"), tr("잠자기"), tr("더 있기"))
		if ok:
			AudioDirector.play_sfx("sfx_bed_sleep", -2.0, 0.0)
			GameClock.end_day(false)
	else:
		GameClock.end_day(false)


## 출하 상자를 비우고 판매 내역을 돌려준다. 돈은 World 가 더한다.
func settle_shipping() -> Dictionary:
	return _bin.settle()


## 밤사이: 작물이 자라고(계절이 바뀌었으면 시들고), 비 오는 아침이면 밭이 다 젖는다.
func advance_night(raining: bool) -> void:
	_grid.advance_day()
	if raining:
		_grid.water_all()


# ---------------------------------------------------------------- 월드 만들기

## 연못(낚시터, farm_pond.gd)의 물 칸: 물을 뜨고 낚싯대를 던질 수 있다.
func _register_pond() -> void:
	for cell in FarmPond.water_cells():
		_grid.water_cells[cell] = true


## 집 앞 왼쪽 모서리에 보관 상자(storage_chest.gd).
const CHEST_POS := Vector3(-8.1, 0.0, -3.7)


func _place_chest() -> void:
	var chest := StaticBody3D.new()
	chest.name = "StorageChest"
	chest.set_script(preload("res://src/world/storage_chest.gd"))
	chest.set("radius", 0.8)
	chest.position = CHEST_POS
	chest.rotation.y = deg_to_rad(12.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.95, 0.8, 0.65)
	shape.shape = box
	shape.position.y = 0.4
	chest.add_child(shape)
	$Props.add_child(chest)


## 집 동쪽, 밭 북쪽의 온실(낡은 터 → 바우가 다시 세운다, greenhouse.gd).
func _place_greenhouse() -> void:
	var gh := Greenhouse.new()
	gh.setup(_grid)
	add_child(gh)


## 집 길가 우체통(mailbox.gd), 집 서쪽 아궁이와 가마솥(cauldron.gd), 집 동쪽 개집.
const MAILBOX_POS := Vector3(0.9, 0.0, -4.5)
const CAULDRON_POS := Vector3(-9.9, 0.0, -5.6)
const DOGHOUSE_POS := Vector3(-0.5, 0.0, -7.0)
const DOGHOUSE_MODEL := "res://assets/models/props/prop_doghouse.glb"
## 배우자가 농장에서 서 있는 자리: 이름 → [위치, 바라보는 방향(도)]
const FARM_MARKERS := {
	&"FarmPorch": [Vector3(-3.9, 0, -3.5), 15.0],
	&"FarmDoor": [Vector3(-5.4, 0, -4.3), 0.0],
	&"FarmGate": [Vector3(7.0, 0, 18.6), 180.0],
	&"FarmYard": [Vector3(-1.9, 0, -1.4), -20.0],
}


func _place_mailbox() -> void:
	var box := StaticBody3D.new()
	box.name = "Mailbox"
	box.set_script(preload("res://src/world/mailbox.gd"))
	box.position = MAILBOX_POS
	box.rotation.y = deg_to_rad(-10.0)
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.45, 1.2, 0.45)
	shape.shape = b
	shape.position.y = 0.6
	box.add_child(shape)
	$Props.add_child(box)


func _place_cauldron() -> void:
	var c := StaticBody3D.new()
	c.name = "Cauldron"
	c.set_script(preload("res://src/world/cauldron.gd"))
	c.position = CAULDRON_POS
	c.rotation.y = deg_to_rad(20.0)
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.1, 1.0, 1.1)
	shape.shape = b
	shape.position.y = 0.5
	c.add_child(shape)
	$Props.add_child(c)


## 개집은 강아지가 오는 날부터 보인다.
var _doghouse: Node3D


func _place_doghouse() -> void:
	var scene: PackedScene = ResKeep.load_kept(DOGHOUSE_MODEL) if ResourceLoader.exists(DOGHOUSE_MODEL) else null
	_doghouse = spawn_prop($Props, scene, DOGHOUSE_POS, -15.0, Vector3(1.0, 1.0, 0.9))
	_doghouse.name = "Doghouse"
	if scene == null:
		_doghouse.add_child(MeshInstance3D.new())
	_doghouse.visible = Pet.adopted
	(_doghouse.get_child(0) as CollisionShape3D).disabled = not Pet.adopted


func _place_markers() -> void:
	var markers := Node3D.new()
	markers.name = "Markers"
	add_child(markers)
	for id: StringName in FARM_MARKERS:
		var m := Marker3D.new()
		m.name = String(id)
		m.position = FARM_MARKERS[id][0]
		m.rotation_degrees.y = FARM_MARKERS[id][1]
		markers.add_child(m)


## 꾸미기 물건을 놓지 못하는 칸: 집과 문 앞, 상자·출하 상자·우체통·가마솥·개집·눈사람 자리, 마을 가는 길.
func _register_decor_blocks() -> void:
	var b := Decorations.blocked
	b.clear()
	var rects := [Rect2i(-9, -12, 9, 9), Rect2i(-7, -4, 4, 3), Rect2i(-9, -5, 2, 2), Rect2i(-2, -4, 2, 2),
		Rect2i(0, -5, 2, 2), Rect2i(-11, -7, 2, 3), Rect2i(-2, -8, 3, 3), Rect2i(-8, -2, 2, 3),
		Rect2i(5, 15, 5, 7), Rect2i(-1, -4, 5, 2)]
	for r: Rect2i in rects:
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y):
				b[Vector2i(x, z)] = true
	# 잔교 들머리, 그리고 벤치와 그 앞 물가 길(꾸미기로 막으면 벤치와 연못 사이가 막다른 곳이 된다)
	var dock_foot := FarmPond.dock_start() - FarmPond.dock_dir() * 0.8
	for x in range(-1, 2):
		for z in range(-1, 2):
			b[Vector2i(floori(dock_foot.x) + x, floori(dock_foot.z) + z)] = true
	var bench := FarmPond.bench_position()
	for x in range(-3, 4):
		for z in range(-3, 4):
			var cell := Vector2i(floori(bench.x) + x, floori(bench.z) + z)
			if Player.cell_center(cell).distance_to(bench) < 2.4:
				b[cell] = true
	# 나무 둘레(줄기와 잎 그늘 아래는 놓아도 가려 보이지 않는다)
	for t: Vector3 in TREE_SPOTS:
		var c := Vector2i(floori(t.x), floori(t.z))
		for x in range(-2, 2):
			for z in range(-2, 2):
				b[c + Vector2i(x, z)] = true


# ---------------------------------------------------------------- 꾸미기·강아지·배우자

func _on_day_started_help(_d: int) -> void:
	Romance.apply_farm_help(_grid)


var _decor_root: Node3D


func _build_decor() -> void:
	Decorations.settle(_grid, false)
	if _decor_root:
		_decor_root.queue_free()
	_decor_root = Node3D.new()
	_decor_root.name = "Decorations"
	$Props.add_child(_decor_root)
	for a: Vector2i in Decorations.placed:
		var e: Dictionary = Decorations.placed[a]
		var piece := DecorPiece.new()
		piece.setup(a, e["id"], int(e["rot"]), _grid)
		_decor_root.add_child(piece)


var _pet: Node3D


func _spawn_pet() -> void:
	if _doghouse:
		_doghouse.visible = Pet.adopted
		(_doghouse.get_child(0) as CollisionShape3D).disabled = not Pet.adopted
	if not Pet.adopted or _pet != null:
		return
	_pet = PetDog.new()
	_pet.home = DOGHOUSE_POS + Vector3(0.1, 0, 0.9)
	_pet.player = _player
	add_child(_pet)


var _spouse: Npc


func _spawn_spouse() -> void:
	if not Romance.is_married() or _spouse != null:
		return
	# 웹: 주민 모델은 마을 묶음에 있다. 아직 못 받았으면 받은 뒤에 세운다.
	if not ContentPacks.is_ready(&"town"):
		if not ContentPacks.pack_ready.is_connected(_on_pack_ready):
			ContentPacks.pack_ready.connect(_on_pack_ready)
		return
	var base := Relationships.npc(Romance.spouse)
	if base == null:
		return
	var data := base.duplicate() as NpcData
	data.home = &"FarmDoor"
	data.shop_marker = &""
	data.service = &""
	data.schedule = Romance.farm_steps(base, false)
	data.rain_schedule = Romance.farm_steps(base, true)
	_spouse = Npc.new()
	_spouse.data = data
	_spouse.markers = $Markers
	_spouse.at_farm = true
	add_child(_spouse)


func _on_pack_ready(id: StringName) -> void:
	if id == &"town" and is_inside_tree():
		_spawn_spouse()


## 집 앞 서쪽 마당의 눈더미 → 눈사람(겨울, snowman.gd).
const SNOWMAN_POS := Vector3(-7.2, 0.0, -0.8)


func _place_snowman() -> void:
	var s := StaticBody3D.new()
	s.name = "Snowman"
	s.set_script(preload("res://src/world/snowman.gd"))
	s.position = SNOWMAN_POS
	s.rotation.y = deg_to_rad(25.0)
	$Props.add_child(s)


## 밭 북쪽과 서쪽에 울타리를 치고, 집과 연못 쪽으로 드나들 틈을 남긴다.
func _place_fences() -> void:
	var fence: PackedScene = ResKeep.load_kept("res://assets/models/props/prop_fence_wood_a.glb")
	var area := _grid.area
	for x in range(area.position.x, area.end.x):
		if x in [2, 3]:
			continue  # 집에서 내려오는 입구
		_spawn_fence(fence, Vector3(x + 0.5, 0.0, area.position.y - 0.1), 0.0)
	for z in range(area.position.y, area.end.y):
		if z in [6, 7]:
			continue  # 연못 쪽 입구
		_spawn_fence(fence, Vector3(area.position.x - 0.1, 0.0, z + 0.5), 90.0)


func _spawn_fence(scene: PackedScene, pos: Vector3, yaw_deg: float) -> void:
	spawn_prop($Props, scene, pos, yaw_deg, Vector3(1.0, 0.9, 0.2))


## 남쪽 길가 표지판: 마을로 가는 길임을 알린다.
func _place_town_sign() -> void:
	spawn_prop($Props, SIGNPOST, Vector3(7.0, 0.0, 19.0), 0.0, Vector3(0.4, 1.8, 0.4))
	var label := Label3D.new()
	label.text = tr("마을 가는 길")
	label.font = FONT
	label.font_size = 64
	label.pixel_size = 0.4 / 64.0
	label.position = Vector3(7.0, 2.05, 19.25)
	label.modulate = Color(0.98, 0.94, 0.84)
	label.outline_modulate = Color(0.28, 0.18, 0.12)
	label.outline_size = 14
	label.shaded = true
	label.rotation_degrees.x = -35.0
	$Props.add_child(label)


func _spawn_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for p: Vector3 in TREE_SPOTS:
		spawn_tree($Props, TREE, p, rng)


## 꽃·덤불·숲 가장자리·작은 돌. 밭(괭이질하는 곳), 연못, 길, 나무 기둥은 비운다.
func _dress() -> void:
	var d := Decor.new()
	d.name = "Decor"
	d.setup(self)
	var field := Rect2(Vector2(_grid.area.position), Vector2(_grid.area.size)).grow(0.9)
	d.avoid_rects = [field, Rect2(-2.0, -3.8, 1.6, 1.6), Rect2(6.5, 18.5, 1.0, 1.0), Greenhouse.outline().grow(0.6),
		Rect2(SNOWMAN_POS.x - 0.8, SNOWMAN_POS.z - 0.8, 1.6, 1.6)]
	d.avoid_fn = FarmPond.keeps_clear
	# 우체통·가마솥·개집과 배우자가 서는 자리는 비워 둔다
	for p: Vector3 in [MAILBOX_POS, CAULDRON_POS, DOGHOUSE_POS]:
		d.avoid_circles.append(Vector3(p.x, p.z, 1.1))
	for id: StringName in FARM_MARKERS:
		var m: Vector3 = FARM_MARKERS[id][0]
		d.avoid_rects.append(Rect2(m.x - 0.6, m.z - 0.6, 1.2, 1.2))
	for t: Vector3 in TREE_SPOTS:
		d.avoid_circles.append(Vector3(t.x, t.z, 0.9))

	# 집 앞 화단: 문 양옆 덤불과 꽃
	d.bush_line(Vector2(-8.0, -4.9), Vector2(-7.0, -4.9), 1.0, 21, 0.1, Vector2(0.75, 0.9))
	d.bush_line(Vector2(-3.7, -4.9), Vector2(-2.4, -4.9), 1.3, 22, 0.1, Vector2(0.7, 0.85))
	d.flowers(Vector2(-8.6, -3.4), 1.0, 14, 31, [Decor.Kind.DAISY, Decor.Kind.COSMOS])
	d.flowers(Vector2(-3.4, -3.9), 0.7, 8, 32, [Decor.Kind.COSMOS, Decor.Kind.BUTTERCUP])
	# 연못가: 제비꽃과 데이지, 물가 돌. 물가 흙 띠 바로 바깥에 둔다(FarmPond.keeps_clear 가 물·잔교·벤치를 비운다).
	for f: Array in [[155.0, 14, 41, [Decor.Kind.VIOLET, Decor.Kind.DAISY]], [345.0, 10, 42, [Decor.Kind.VIOLET, Decor.Kind.DAISY]],
			[125.0, 10, 43, [Decor.Kind.VIOLET]], [245.0, 12, 46, [Decor.Kind.DAISY, Decor.Kind.BUTTERCUP]]]:
		var at := FarmPond.edge_point(deg_to_rad(float(f[0])), FarmPond.BANK + 1.3)
		d.flowers(Vector2(at.x, at.z), 1.0, f[1], f[2], f[3])
	for r: Array in [[70.0, 3, 44], [300.0, 2, 45], [190.0, 2, 47], [110.0, 2, 48]]:
		var at := FarmPond.edge_point(deg_to_rad(float(r[0])), FarmPond.BANK + 0.55)
		d.rocks(Vector2(at.x, at.z), 0.4, r[1], r[2])
	# 밭 동쪽 풀밭과 마을 가는 길가
	d.flowers(Vector2(19.0, 3.0), 1.6, 18, 51)
	d.flowers(Vector2(18.4, 9.6), 1.2, 12, 52)
	d.flowers(Vector2(6.3, 15.0), 0.9, 10, 53, [Decor.Kind.BUTTERCUP, Decor.Kind.DAISY])
	d.flowers(Vector2(10.8, 17.2), 1.1, 12, 54)
	d.flowers(Vector2(6.0, 22.4), 0.9, 9, 55, [Decor.Kind.COSMOS, Decor.Kind.DAISY])
	d.flowers(Vector2(10.9, 25.2), 1.0, 10, 56, [Decor.Kind.BUTTERCUP])
	d.rocks(Vector2(6.9, 13.4), 0.6, 2, 57)
	d.rocks(Vector2(10.4, 21.0), 0.5, 2, 58)
	# 넓은 들판 군데군데
	for c: Vector3 in [Vector3(-14, -2, 2.0), Vector3(-12, 18, 2.0), Vector3(20, 18, 2.0), Vector3(14, -10, 1.8),
			Vector3(-14, 24, 1.5), Vector3(0, 24, 1.6), Vector3(22, -10, 1.4), Vector3(-16, -11, 1.4), Vector3(-1, 16, 1.3)]:
		d.flowers(Vector2(c.x, c.y), c.z, int(c.z * 11.0), int(c.x * 31.0 + c.y * 7.0))
	# 맵 가장자리: 안쪽 덤불 띠(보이지 않는 벽을 가려 준다)와 바깥 숲
	var b := bounds
	d.bush_line(Vector2(b.position.x + 0.7, b.position.y + 2.0), Vector2(b.position.x + 0.7, b.end.y - 1.0), 2.2, 61)
	d.bush_line(Vector2(b.end.x - 0.7, b.position.y + 2.0), Vector2(b.end.x - 0.7, b.end.y - 1.0), 2.2, 62)
	d.bush_line(Vector2(b.position.x + 2.0, b.position.y + 0.7), Vector2(b.end.x - 2.0, b.position.y + 0.7), 2.4, 63)
	d.bush_line(Vector2(b.position.x + 2.0, b.end.y - 0.7), Vector2(6.0, b.end.y - 0.7), 2.4, 64)
	d.bush_line(Vector2(11.0, b.end.y - 0.7), Vector2(b.end.x - 2.0, b.end.y - 0.7), 2.4, 65)
	d.tree_ring(b, 7.5, 3.7, 71, [Rect2(5.5, b.end.y - 1.0, 6.0, 20.0)])
	d.build()
	add_child(d)
