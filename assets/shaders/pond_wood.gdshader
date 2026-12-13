// 연못 잔교 나무(src/world/farm_pond.gd). 버텍스 색이 판자마다 조금씩 다른 나무색이고, 결 노이즈를 얹는다.
// 겨울에는 위를 보는 면에 눈이 쌓인다(season_snow).
shader_type spatial;

#include "res://assets/shaders/noise.gdshaderinc"

global uniform float season_snow;

varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// 판자는 잔교를 가로지른다(잔교가 남북으로 놓여 판자 결은 x 방향).
	float grain = ca_noise(vec2(v_world.x * 1.5, (v_world.z + v_world.y) * 20.0));
	vec3 c = COLOR.rgb * (0.88 + grain * 0.22);
	float up = smoothstep(0.6, 0.9, v_normal.y);
	float snow = season_snow * up * smoothstep(0.25, 0.6, ca_noise(v_world.xz * 3.0) + 0.3);
	ALBEDO = mix(c, vec3(0.93, 0.95, 0.98), snow);
	ROUGHNESS = mix(0.85, 0.6, snow);
	SPECULAR = 0.25;
}
