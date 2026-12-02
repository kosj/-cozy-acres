extends Control
## 첫 화면. 웹 브라우저는 사용자가 화면을 누르기 전에 소리를 막으므로,
## 여기서 한 번 입력을 받아 오디오를 풀고 게임 씬으로 넘어간다.

const GAME_SCENE := "res://scenes/farm.tscn"

@onready var _hint: Label = %Hint
@onready var _version: Label = %Version

var _starting := false


func _ready() -> void:
	_hint.text = "화면을 눌러 시작" if Platform.is_touch else "클릭하거나 아무 키나 눌러 시작"
	_version.text = "v%s" % ProjectSettings.get_setting("application/config/version")
	var pulse := create_tween().set_loops()
	pulse.tween_property(_hint, "modulate:a", 0.35, 0.9).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_hint, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


# 화면 전체를 덮는 Control이 클릭을 먼저 소비하므로 _unhandled_input 이 아니라 _input 에서 받는다.
func _input(event: InputEvent) -> void:
	var pressed: bool = (
		(event is InputEventMouseButton and event.pressed)
		or (event is InputEventScreenTouch and event.pressed)
		or (event is InputEventKey and event.pressed and not event.echo)
		or (event is InputEventJoypadButton and event.pressed)
	)
	if pressed:
		get_viewport().set_input_as_handled()
		_start()


func _start() -> void:
	if _starting:
		return
	_starting = true
	AudioDirector.unlock()
	_hint.text = "불러오는 중…"
	# 다음 프레임에 전환해야 "불러오는 중" 글자가 먼저 그려진다.
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME_SCENE)
