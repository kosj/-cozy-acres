// 건물: 원래 알베도·노멀에 밤 창문 불빛(window_tex × night_glow)과 겨울 지붕 눈(season_snow)을 더한다.
// 재질은 BuildingLook 이 glb 재질에서 텍스처를 옮겨 만든다.
shader_type spatial;
// shadows_disabled: 건물 겉면은 그림자를 받지 않는다(땅에는 그대로 드리운다).
// 만든 모델의 벽·지붕이 울퉁불퉁해서 해가 비스듬히 들면 제 그림자가 톱니 모양 얼룩으로 졌다(2026-12-08 농가 앞면).
render_mode cull_back, shadows_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D window_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float roughness = 0.85;
uniform float window_energy = 1.7;
uniform vec4 snow_color : source_color = vec4(0.86, 0.89, 0.93, 1.0);

global uniform float night_glow;
global uniform float season_snow;
// 주인공 가슴 높이(월드). 건물이 주인공을 가리면 그 둘레를 성기게 비워 보이게 한다. 주인공이 없으면 땅 밑 멀리.
global uniform vec3 see_through_at;

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

varying vec3 v_world;
varying vec3 v_wnormal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// 원근 카메라일 때만(해 그림자는 직교 투영이라 그대로 둔다). 주인공보다 카메라 쪽에 있는 면만 비운다.
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 pv = (VIEW_MATRIX * vec4(see_through_at, 1.0)).xyz;
		float pd = -pv.z;
		float fd = -VERTEX.z;
		if (pd > 0.0 && fd < pd - 0.8) {
			// 이 조각을 주인공 깊이로 옮겨 화면에서 주인공과 얼마나 떨어졌는지(미터) 잰다.
			float d = length(VERTEX.xy * (pd / fd) - pv.xy);
			float hole = (1.0 - smoothstep(1.2, 2.2, d)) * 0.88;
			ivec2 q = ivec2(FRAGCOORD.xy) % 4;
			if (hole > (BAYER[q.y * 4 + q.x] + 0.5) / 16.0) {
				discard;
			}
		}
	}
	vec3 c = texture(albedo_tex, UV).rgb;
	// 위를 보는 면(지붕·창턱·계단)에만 눈. 가장자리는 얼룩지게. 눈 없는 계절엔 노이즈를 건너뛴다.
	float snow = 0.0;
	if (season_snow > 0.001) {
		float up = smoothstep(0.42, 0.7, v_wnormal.y);
		float patchy = ca_noise(v_world.xz * 2.3) * 0.6 + ca_noise(v_world.xz * 7.0) * 0.4;
		snow = clamp(up * smoothstep(0.25, 0.55, season_snow + (patchy - 0.5) * 0.5) * season_snow, 0.0, 1.0);
		c = mix(c, snow_color.rgb, snow);
	}
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.3, snow);
	ROUGHNESS = roughness;
	// 창문 불빛은 밤에만(낮에는 텍스처를 읽지 않는다)
	if (night_glow > 0.001) {
		EMISSION = texture(window_tex, UV).rgb * night_glow * window_energy;
	}
}
