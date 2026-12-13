// 연못가 갈대와 부들(src/world/farm_pond.gd). 버텍스 색 rgb = 바탕색, 알파 = 위치(0 뿌리 ~ 1 끝), UV.x = 1 이면 부들 이삭.
// 풀밭처럼 끝으로 갈수록 바람에 흔들리고, 잎은 계절 풀색(season_grass)을 따라 여름엔 짙고 가을·겨울엔 마른다.
shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 head_color : source_color = vec4(0.42, 0.25, 0.13, 1.0);
uniform float sway = 0.1;
global uniform vec4 season_grass;
global uniform float season_snow;

varying float v_tip;
varying float v_head;
varying vec3 v_color;

void vertex() {
	v_tip = COLOR.a;
	v_head = UV.x;
	v_color = COLOR.rgb;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = ca_noise(wp.xz * 0.1 + vec2(TIME * 0.25, TIME * 0.1));
	float t = TIME * 1.3 + wp.x * 0.5 + wp.z * 0.35;
	float bend = (sin(t) * 0.5 + 0.5) * (0.5 + gust);
	VERTEX.xz += vec2(bend, bend * 0.4) * sway * v_tip * v_tip;
}

void fragment() {
	vec3 leaf = v_color * mix(0.75, 1.15, v_tip);
	float lum = dot(leaf, vec3(0.3, 0.55, 0.15));
	leaf = mix(leaf, season_grass.rgb * lum * 2.1, season_grass.a);
	vec3 c = mix(leaf, head_color.rgb * mix(0.8, 1.1, v_tip), v_head);
	c = mix(c, vec3(0.93, 0.95, 0.98), season_snow * smoothstep(0.55, 1.0, v_tip) * 0.55);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
