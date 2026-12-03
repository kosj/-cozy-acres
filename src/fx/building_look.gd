class_name BuildingLook
## 건물 glb 의 재질을 building.gdshader 로 바꿔 밤 창문 불빛과 겨울 지붕 눈을 넣는다.
## 창문 불빛 그림은 glb 옆 <이름>_windows.png (tools/textures/window_mask.py 가 만든다).
## 밝기와 눈은 전역 셰이더 값(night_glow: DayLighting, season_snow: SeasonLook)이 정한다.

const SHADER := preload("res://assets/shaders/building.gdshader")

## 원래 재질 → 바꾼 재질. 같은 건물이 여러 채여도 재질 하나를 같이 쓴다.
static var _cache := {}


## 장소 아래에서 건물 glb 를 찾아 모두 바꾼다.
static func apply_all(root: Node) -> void:
	for n in root.find_children("*", "Node3D", true, false):
		if n.scene_file_path.contains("/models/buildings/"):
			apply(n as Node3D, n.scene_file_path)


static func apply(building: Node3D, model_path: String) -> void:
	var windows_path := model_path.get_basename() + "_windows.png"
	var windows: Texture2D = load(windows_path) if ResourceLoader.exists(windows_path) else null
	for mi: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var base := mi.get_active_material(s) as BaseMaterial3D
			if base == null:
				continue
			var key := base.get_instance_id()
			var mat: ShaderMaterial = _cache.get(key)
			if mat == null:
				mat = ShaderMaterial.new()
				mat.shader = SHADER
				mat.set_shader_parameter("albedo_tex", base.albedo_texture)
				mat.set_shader_parameter("normal_tex", base.normal_texture if base.normal_enabled else null)
				mat.set_shader_parameter("window_tex", windows)
				mat.set_shader_parameter("roughness", base.roughness)
				_cache[key] = mat
			mi.set_surface_override_material(s, mat)
