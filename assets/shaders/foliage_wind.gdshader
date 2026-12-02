// 작물·나무·잡초처럼 바람에 흔들리는 물체. glb의 StandardMaterial3D를 이 셰이더로 바꿔 쓴다(WindMaterial).
// 물체 원점(바닥)에서 높을수록 많이 흔들린다. 위치마다 위상을 달리해 줄 맞춘 느낌을 없앤다.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform bool use_normal = false;
uniform vec4 tint : source_color = vec4(1.0);
// 꼭대기에서 최대로 움직이는 거리(m, 물체 자기 좌표 기준)
uniform float sway = 0.03;
// 이 높이에서 최대로 흔들린다(m)
uniform float sway_height = 0.4;
uniform float speed = 1.4;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	h *= h;
	float t = TIME * speed + world.x * 0.73 + world.z * 0.51;
	vec2 offs = vec2(sin(t), sin(t * 0.83 + 1.7) * 0.6) * sway * h;
	// 작은 떨림(잎사귀 끝)
	offs += vec2(sin(t * 3.1 + VERTEX.x * 9.0), cos(t * 2.7 + VERTEX.z * 9.0)) * sway * 0.25 * h;
	VERTEX.xz += offs;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV) * tint;
	ALBEDO = a.rgb;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.25;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
