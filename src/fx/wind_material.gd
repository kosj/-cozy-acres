class_name WindMaterial
extends RefCounted
## glb로 들어온 작물·나무·잡초의 StandardMaterial3D를 바람 셰이더(foliage_wind)로 바꿔 끼운다.
## 같은 원본 재질과 설정이면 만든 셰이더 재질을 다시 써서 드로우콜과 메모리를 아낀다.

const SHADER := preload("res://assets/shaders/foliage_wind.gdshader")

static var _cache: Dictionary = {}


## root 아래 모든 MeshInstance3D에 적용한다. sway = 꼭대기 흔들림(m), height = 그 높이(m).
static func apply(root: Node, sway: float, height: float, speed: float = 1.4) -> void:
	for mi: MeshInstance3D in _meshes(root):
		var mesh := mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src := mi.get_active_material(s)
			if src is StandardMaterial3D:
				mi.set_surface_override_material(s, _shader_for(src, sway, height, speed))


static func _shader_for(src: StandardMaterial3D, sway: float, height: float, speed: float) -> ShaderMaterial:
	var key := "%d:%.3f:%.3f:%.2f" % [src.get_instance_id(), sway, height, speed]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("tint", src.albedo_color)
	if src.normal_enabled and src.normal_texture:
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("use_normal", true)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("sway_height", height)
	m.set_shader_parameter("speed", speed)
	m.set_shader_parameter("roughness_value", src.roughness)
	_cache[key] = m
	return m


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root)
	for c in root.find_children("*", "MeshInstance3D", true, false):
		out.append(c)
	return out
