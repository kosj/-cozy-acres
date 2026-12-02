extends Node
## 빌드 옆에 넣을 저작권 표시 파일(THIRD-PARTY-NOTICES.txt)을 쓴다. 게임 안 라이선스 화면과 같은 내용이다.
##   godot --headless --path . res://tools/write_notices.tscn -- --out=build/web/THIRD-PARTY-NOTICES.txt

func _ready() -> void:
	var out := "THIRD-PARTY-NOTICES.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	Locale.set_language("en", false)
	var text := "Cozy Acres — credits and licenses\n\n" + Credits.build_text()
	text = RegEx.create_from_string("\\[/?b\\]").sub(text, "", true)
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		push_error("쓸 수 없음: %s" % out)
		get_tree().quit(1)
		return
	f.store_string(text + "\n")
	f.close()
	print("wrote ", out, " (", text.length(), " chars)")
	get_tree().quit()
