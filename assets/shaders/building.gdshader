// 건물: 원래 알베도·노멀에 밤 창문 불빛(window_tex × night_glow)과 겨울 지붕 눈(season_snow)을 더한다.
// 재질은 BuildingLook 이 glb 재질에서 텍스처를 옮겨 만든다.
shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D window_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float roughness = 0.85;
uniform float window_energy = 1.7;
uniform vec4 snow_color : source_color = vec4(0.86, 0.89, 0.93, 1.0);

global uniform float night_glow;
global uniform float season_snow;

varying vec3 v_world;
varying vec3 v_wnormal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// 위를 보는 면(지붕·창턱·계단)에만 눈. 가장자리는 얼룩지게.
	float up = smoothstep(0.42, 0.7, v_wnormal.y);
	float patchy = ca_noise(v_world.xz * 2.3) * 0.6 + ca_noise(v_world.xz * 7.0) * 0.4;
	float snow = up * smoothstep(0.25, 0.55, season_snow + (patchy - 0.5) * 0.5) * season_snow;
	c = mix(c, snow_color.rgb, clamp(snow, 0.0, 1.0));
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.3, snow);
	ROUGHNESS = roughness;
	EMISSION = texture(window_tex, UV).rgb * night_glow * window_energy;
}
