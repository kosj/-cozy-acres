extends Node
## 저장과 불러오기.
## user:// 에 JSON으로 쓴다. 웹에서는 브라우저 저장소(IndexedDB)에 남고,
## 브라우저 데이터를 지우면 사라지므로 export_to_download()로 파일 백업을 제공한다.
##
## 저장 대상 시스템은 "saveable" 그룹에 들어가서 다음을 구현한다:
##   var save_key: String
##   func to_dict() -> Dictionary
##   func from_dict(d: Dictionary) -> void

const SAVE_VERSION := 1
const SLOT_PATH := "user://save_%d.json"
const SAVEABLE_GROUP := &"saveable"

## 불러온 데이터 중 아직 씬에 등장하지 않은 시스템 몫. 해당 시스템이 _ready에서 claim()으로 가져간다.
var _pending: Dictionary = {}


func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(SLOT_PATH % slot)


## 저장 파일의 날짜만 읽는다(첫 화면 "이어 하기" 표시용). 없거나 망가졌으면 빈 사전.
func peek_clock(slot: int = 0) -> Dictionary:
	if not has_save(slot):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SLOT_PATH % slot))
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data.get("systems", {}).get("clock", {})


## 저장 파일을 지운다(새 게임).
func delete_slot(slot: int = 0) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT_PATH % slot))
	_pending.clear()


func save(slot: int = 0) -> bool:
	var json := JSON.stringify(_collect(), "\t")
	var f := FileAccess.open(SLOT_PATH % slot, FileAccess.WRITE)
	if f == null:
		push_error("저장 실패: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(json)
	f.close()
	EventBus.game_saved.emit(slot)
	return true


func load_slot(slot: int = 0) -> bool:
	if not has_save(slot):
		return false
	var text := FileAccess.get_file_as_string(SLOT_PATH % slot)
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("저장 파일이 손상됐습니다: slot %d" % slot)
		return false
	data = _migrate(data)
	var systems: Dictionary = data.get("systems", {})
	GameClock.from_dict(systems.get("clock", {}))
	_pending = systems.duplicate()
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		_restore(node)
	EventBus.game_loaded.emit(slot)
	return true


## 씬에 늦게 들어온 시스템이 자기 몫의 저장 데이터를 가져갈 때 쓴다.
func claim(node: Node) -> void:
	_restore(node)


## 장소를 떠날 때 부른다. root 아래 저장 대상의 지금 상태를 맡아 두었다가,
## 다시 들어와서 claim() 하면 돌려준다. 맡아 둔 상태는 저장할 때도 함께 쓴다.
func stash(root: Node) -> void:
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		if not root.is_ancestor_of(node):
			continue
		var key: String = node.get("save_key")
		if not key.is_empty() and node.has_method("to_dict"):
			_pending[key] = node.call("to_dict")


## 새 게임: 맡아 둔 상태를 모두 버린다.
func clear_pending() -> void:
	_pending.clear()


## 웹: 저장 파일을 내려받게 한다. 데스크톱: 문서 폴더에 사본을 쓴다.
func export_to_download(slot: int = 0) -> void:
	if not has_save(slot):
		return
	var bytes := FileAccess.get_file_as_bytes(SLOT_PATH % slot)
	var file_name := "cozy-acres-save-%d.json" % slot
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, file_name, "application/json")
	else:
		var path := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join(file_name)
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_buffer(bytes)


func _collect() -> Dictionary:
	var systems := {"clock": GameClock.to_dict()}
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		var key: String = node.get("save_key")
		if key.is_empty() or not node.has_method("to_dict"):
			continue
		systems[key] = node.call("to_dict")
	# 지금 씬에 없는 장소(예: 마을에 있을 때의 밭)는 맡아 둔 상태로 저장한다.
	for key: String in _pending:
		if not systems.has(key):
			systems[key] = _pending[key]
	return {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(true),
		"systems": systems,
	}


func _restore(node: Node) -> void:
	var key: String = node.get("save_key")
	if key.is_empty() or not _pending.has(key) or not node.has_method("from_dict"):
		return
	node.call("from_dict", _pending[key])
	_pending.erase(key)


## 저장 형식이 바뀌면 여기서 옛 버전을 새 버전으로 올린다.
func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	if version > SAVE_VERSION:
		push_warning("더 새 버전에서 만든 저장 파일입니다: v%d" % version)
	return data
