// 작물·나무·잡초처럼 바람에 흔들리는 물체. glb의 StandardMaterial3D를 이 셰이더로 바꿔 쓴다(WindMaterial).
// 물체 원점(바닥)에서 높을수록 많이 흔들린다. 위치마다 위상을 달리해 줄 맞춘 느낌을 없앤다.
shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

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
// 1 이면 계절 색(가을 단풍·겨울 눈)을 받는다. 나무·잡초는 1, 작물은 0(SeasonLook).
uniform float seasonal = 0.0;
global uniform vec4 season_leaf;
global uniform float season_snow;

varying vec3 v_wnormal;
varying vec3 v_base;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_base = world;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	vec3 col = a.rgb;
	if (seasonal > 0.0) {
		// 초록 텍셀(잎)에만 계절 색을 먹인다. 나무마다 조금씩 다른 색(주황~빨강~노랑).
		float green = smoothstep(0.015, 0.1, col.g - max(col.r, col.b));
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		float h = ca_hash(floor(v_base.xz * 0.7) + 3.0);
		vec3 target = season_leaf.rgb * mix(vec3(1.0), vec3(1.05, 1.35, 1.2), h * 0.6) * lum * 1.9;
		col = mix(col, target, green * season_leaf.a * seasonal);
		float up = smoothstep(0.3, 0.75, v_wnormal.y);
		col = mix(col, vec3(0.9, 0.93, 0.97), up * season_snow * seasonal * 0.85);
	}
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.25;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
