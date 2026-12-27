extends Node
## 창 크기 검사: 모든 창을 휴대폰 배치(글자를 키운 세로·가로)와 컴퓨터 배치로 열어 화면 밖으로 나가는 것이 없는지 본다.
##   godot --headless --path . res://tests/ui_fit_test.tscn [-- --only=board,shop] [--lang=en]
## - 창과 그 안의 글·단추가 화면 안에 있다(굴리는 목록 안의 것은 가로만 본다)
## - 단추와 글이 부모 창의 너비를 넘지 않는다
## - 첫 화면의 카드와 단추가 겹치지 않는다
## - 늘 보이는 화면 정보(버튼 줄·일력·핫바·할 일 쪽지·터치 단추)가 서로 겹치지 않는다

const Samples := preload("res://tests/ui_samples.gd")
## 이름: [창 크기, 글자 크기, 터치]
const SCREENS := {
	"세로 휴대폰": [Vector2i(390, 664), "large", true],
	"작은 세로 휴대폰": [Vector2i(360, 640), "large", true],
	"가로 휴대폰": [Vector2i(863, 360), "large", true],
	"컴퓨터": [Vector2i(1280, 720), "normal", false],
	"컴퓨터 큰 글자": [Vector2i(1280, 720), "large", false],
}
## 화면 가장자리에서 이만큼 나가는 것은 봐준다(그림자·기울인 쪽지)
const SLACK := 2.0
## 화면보다 큰 창은 줄여 그리지만(dialogs._fit_panel) 이보다 작아지면 키운 뜻이 없다.
const MIN_SCALE := 0.78

var _failures := 0
var _smallest := {}  # 화면 → 가장 많이 줄인 창과 그 배율
var _checks := 0


func _ready() -> void:
	var lang := "ko"
	var only := Array(Samples.NAMES) + ["hud", "shop", "title"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.trim_prefix("--lang=")
		if a.begins_with("--only="):
			only = Array(a.trim_prefix("--only=").split(","))
	Locale.set_language(lang, false)
	World.set("_needs_day_start", false)
	for screen: String in SCREENS:
		var spec: Array = SCREENS[screen]
		get_window().size = spec[0]
		Platform.is_touch = spec[2]
		Platform.set_text_size(spec[1], false)
		await get_tree().process_frame
		for what: String in only:
			await _look(screen, what)
	if only.has("shop"):
		await _turn_phone()
	for screen: String in _smallest:
		print("%s: 가장 많이 줄인 창 %s (%.2f배)" % [screen, _smallest[screen][1], _smallest[screen][0]])
	print("UI FIT %s: %d곳 확인, 실패 %d" % [lang, _checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _fail(what: String) -> void:
	print("FAIL " + what)
	_failures += 1


func _look(screen: String, what: String) -> void:
	if what == "title":
		await _look_title(screen)
		return
	World.reset_state()
	GameClock.running = true
	# 두 번째 해 게시판(큰 주문까지)이 가장 길다
	GameClock.year = 2 if what == "board" else 1
	var town := what == "crop"
	if town:
		GameClock.season = GameClock.Season.FALL
		GameClock.day = 22
		GameClock.minutes = 12 * 60
	var scene: Node = load("res://scenes/town.tscn" if town else "res://scenes/farm.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var dialogs := get_tree().get_first_node_in_group(&"dialogs") as Control
	if what == "shop":
		EventBus.open_shop.emit()
	elif what != "hud":
		Samples.open(what, dialogs, scene)
	for i in 6:
		await get_tree().process_frame
	var view := dialogs.get_viewport_rect()
	var where := "%s(%d×%d) %s" % [screen, view.size.x, view.size.y, what]
	if what == "hud" or what == "toast":
		_check_hud(where, scene)
	else:
		if not dialogs.call("is_open"):
			_fail("%s: 창이 열리지 않았다" % where)
		_check_tree(where, dialogs, view.grow(SLACK), false)
		for p in dialogs.get_children():
			if p is PanelContainer:
				var k := (p as Control).scale.x
				if k < float(_smallest.get(screen, [1.0])[0]):
					_smallest[screen] = [k, what]
				if k < MIN_SCALE:
					_fail("%s: 창을 너무 줄였다 (%.2f)" % [where, k])
	get_tree().paused = false
	scene.queue_free()
	await get_tree().process_frame


## 상점을 연 채 휴대폰을 세로 → 가로로 돌려도 창이 화면 안에 남는다.
func _turn_phone() -> void:
	Platform.is_touch = true
	Platform.set_text_size("large", false)
	get_window().size = Vector2i(390, 664)
	await get_tree().process_frame
	World.reset_state()
	GameClock.running = true
	var farm: Node = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await get_tree().process_frame
	var dialogs := get_tree().get_first_node_in_group(&"dialogs") as Control
	EventBus.open_shop.emit()
	for i in 4:
		await get_tree().process_frame
	get_window().size = Vector2i(863, 360)
	for i in 4:
		await get_tree().process_frame
	_check_tree("상점을 연 채 돌린 휴대폰", dialogs, dialogs.get_viewport_rect().grow(SLACK), false)
	get_tree().paused = false
	farm.queue_free()
	await get_tree().process_frame


## 첫 화면: 카드·라이선스 단추·버전이 화면 안에 있고 겹치지 않는다.
func _look_title(screen: String) -> void:
	var boot := load("res://scenes/boot.tscn").instantiate() as Control
	add_child(boot)
	for i in 4:
		await get_tree().process_frame
	var where := "%s title" % screen
	_check_tree(where, boot, boot.get_viewport_rect().grow(SLACK), false)
	var card := (boot.get("_card") as Control).get_global_rect()
	for key: String in ["_credits_button", "_version"]:
		if card.intersects((boot.get(key) as Control).get_global_rect()):
			_fail("%s: %s 이(가) 카드와 겹친다" % [where, key])
	boot.queue_free()
	await get_tree().process_frame


## 보이는 글·단추·창이 화면 안에 있는지. 굴리는 목록 안은 위아래로 잘려도 된다.
func _check_tree(where: String, n: Node, view: Rect2, in_scroll: bool) -> void:
	for c in n.get_children():
		var ctl := c as Control
		if ctl == null:
			_check_tree(where, c, view, in_scroll)
			continue
		if not ctl.is_visible_in_tree():
			continue
		if ctl is Label or ctl is BaseButton or ctl is PanelContainer or ctl is Range:
			_checks += 1
			var r := ctl.get_global_rect()
			var out := r.position.x < view.position.x or r.end.x > view.end.x
			if not in_scroll:
				out = out or r.position.y < view.position.y or r.end.y > view.end.y
			if out and r.size.x > 0.0 and r.size.y > 0.0:
				_fail("%s: %s 이(가) 화면 밖 %s" % [where, _name(ctl), r])
				continue  # 안쪽까지 되풀이해 적지 않는다
		var label := ctl as Label
		if label and label.clip_text and label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x > label.size.x + SLACK:
			_fail("%s: 글이 잘린다 '%s' (칸 %.0f)" % [where, label.text, label.size.x])
		var scroll := ctl as ScrollContainer
		if scroll:
			# 옆으로는 굴리지 않으므로 안의 내용이 창보다 넓으면 잘린다
			for inner in scroll.get_children():
				var ic := inner as Control
				if ic and not ic is ScrollBar and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and ic.get_combined_minimum_size().x > scroll.size.x + SLACK:
					_fail("%s: 굴리는 목록이 옆으로 잘린다 (%.0f > %.0f)" % [where, ic.get_combined_minimum_size().x, scroll.size.x])
			if scroll.size.y < 90.0:
				_fail("%s: 굴리는 목록이 너무 낮다 (%.0f)" % [where, scroll.size.y])
		_check_tree(where, ctl, view, in_scroll or scroll != null)


func _check_hud(where: String, scene: Node) -> void:
	var hud := scene.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return "_calendar" in c and "_hotbar" in c)[0] as Control
	var view := hud.get_viewport_rect().grow(SLACK)
	var parts := {}
	for key: String in ["_menu", "_bag", "_journal", "_pause", "_calendar", "_hotbar"]:
		parts[key] = (hud.get(key) as Control).get_global_rect()
	for c in hud.get_children():
		if c is Tutorial and (c as Control).is_visible_in_tree():
			parts["할 일 쪽지"] = (c as Control).get_global_rect()
	if (hud.get("_prompt") as Control).visible:
		parts["행동 안내"] = (hud.get("_prompt") as Control).get_global_rect()
	if (hud.get("_toast") as Control).call("is_showing"):
		parts["알림"] = (hud.get("_toast") as Control).get_global_rect()
	if Platform.is_touch:
		var touch := scene.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return "_button_fingers" in c)[0] as Control
		for b: Dictionary in touch.get("_buttons"):
			var r: float = 48.0
			parts["단추 %s" % b["label"]] = Rect2(b["center"] - Vector2(r, r), Vector2(r, r) * 2.0)
	var keys := parts.keys()
	for i in keys.size():
		_checks += 1
		if not view.encloses(parts[keys[i]]):
			_fail("%s: %s 이(가) 화면 밖 %s" % [where, keys[i], parts[keys[i]]])
		for j in range(i + 1, keys.size()):
			# 할 일 쪽지는 주민 버튼에 매달려 있어 끈이 조금 겹친다
			if (parts[keys[i]] as Rect2).grow(-6.0).intersects((parts[keys[j]] as Rect2).grow(-6.0)):
				_fail("%s: %s 와(과) %s 이(가) 겹친다 %s %s" % [where, keys[i], keys[j], parts[keys[i]], parts[keys[j]]])


func _name(c: Control) -> String:
	var t := ""
	if "text" in c:
		t = str(c.get("text")).substr(0, 24)
	return "%s '%s'" % [c.get_class(), t]
