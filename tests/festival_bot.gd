extends Node
## 축제 놀이(FestivalGame)를 대신 하는 봇. 축제 검사(festival_test)와 화면 캡처(screenshot --play)가 쓴다.
## skill 1 = 제때 누른다, 0 = 아무것도 누르지 않는다.

var game: FestivalGame
var skill := 1.0
var _next_wish := 1.0
var _holding := false


func _init(g: FestivalGame, how_good: float = 1.0) -> void:
	game = g
	skill = how_good
	process_priority = -10  # 놀이보다 먼저 누른다


func _process(_delta: float) -> void:
	if not is_instance_valid(game) or skill <= 0.0:
		_let_go()
		return
	match game.festival:
		&"flower":
			for n: int in FestivalGame.DANCE_NOTES:
				if not game._judged.has(n) and absf(game._t - game._note_time(n)) < 0.03:
					game.press()
		&"melon":
			if not game._tick.is_valid():
				_let_go()
			elif not _holding and game._grace <= 0.0:
				Input.action_press(&"use_tool")
				_holding = true
			elif game._holding and game._fill >= FestivalGame.SWEET.x + 0.05:
				_let_go()
		&"harvest":
			var z: Vector2 = game._zone
			if game._tick.is_valid() and absf(game._marker - (z.x + z.y) * 0.5) < 0.03:
				game.press()
		&"stars":
			if game._t >= _next_wish and game._tick.is_valid():
				_next_wish = game._t + 0.55
				game.press()


func _let_go() -> void:
	if _holding:
		Input.action_release(&"use_tool")
		_holding = false


func _exit_tree() -> void:
	_let_go()
