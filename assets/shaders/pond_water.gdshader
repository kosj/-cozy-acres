// 농장 연못(낚시터, src/world/farm_pond.gd). 가운데는 깊은 색, 가장자리는 얕은 색과 잔물결 거품, 그 바깥은 젖은 흙 물가.
// 모양은 원에 물결 세 개를 더한 극좌표 꼴 r(θ) = radius·(1 + Σ wave_a·cos(wave_k·(θ − wave_p))) 이고
// FarmPond.radius_at() 과 같은 식이다(물 칸·부딪힘·풀 비우기가 모두 이 모양을 따른다).
// 물가 흙 띠(bank)는 바깥 끝을 노이즈로 들쭉날쭉하게 잘라(discard) 풀밭과 만난다.
// 겨울(frozen = 1)에는 얼음이 덮이고 가장자리에 눈이 쌓인다. 얼음 구멍(hole, 월드 좌표) 하나만 물이 보인다(얼음낚시).
shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 deep_color : source_color = vec4(0.16, 0.37, 0.60, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.42, 0.72, 0.80, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 0.95, 1.0);
uniform vec3 center = vec3(0.0);
uniform float radius = 2.4;
uniform vec3 wave_k = vec3(2.0, 3.0, 4.0);
uniform vec3 wave_a = vec3(0.0);
uniform vec3 wave_p = vec3(0.0);
// 물가 흙 띠 너비(m). 0이면 물만 그린다.
uniform float bank = 0.0;
uniform vec4 mud_color : source_color = vec4(0.33, 0.27, 0.19, 1.0);
uniform vec4 bank_color : source_color = vec4(0.55, 0.48, 0.34, 1.0);
uniform float frozen : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ice_color : source_color = vec4(0.78, 0.88, 0.93, 1.0);
uniform vec3 hole = vec3(0.0, -100.0, 0.0);
uniform float hole_r = 0.3;

global uniform float night_glow;
global uniform float season_snow;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float edge_r(float a) {
	vec3 w = cos(wave_k * (vec3(a) - wave_p));
	return radius * (1.0 + dot(wave_a, w));
}

void fragment() {
	vec2 d = v_world.xz - center.xz;
	float len = length(d);
	float er = edge_r(atan(d.y, d.x));
	float out_d = len - er;  // 물가에서 바깥쪽으로 잰 거리(m). 물 안은 음수
	float r = len / er;
	// 물가 흙 띠의 바깥 끝(들쭉날쭉). 노이즈는 띠 바깥쪽 절반에서만 잰다.
	float bank_n = -1.0;
	if (out_d > bank * 0.55) {
		bank_n = ca_noise(v_world.xz * 1.6 + 11.0);
		if (out_d > bank * (0.55 + bank_n * 0.7)) {
			discard;
		}
	}
	float is_bank = smoothstep(-0.02, 0.02, out_d);
	// 물(물가 흙이 다 덮는 곳은 건너뛴다)
	vec3 c = vec3(0.0);
	float rough = 0.0;
	float spec = 0.0;
	if (is_bank < 1.0) {
		float ripple = ca_noise(v_world.xz * 2.2 + vec2(TIME * 0.35, TIME * 0.2))
				+ ca_noise(v_world.xz * 4.1 - vec2(TIME * 0.3, TIME * 0.45)) * 0.5;
		// 깊은 곳 얼룩(물풀·그늘)이 있어 넓은 물이 단색으로 보이지 않게 한다(가장자리 쪽은 없음)
		c = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.3, 0.97, r));
		if (r < 0.9) {
			float weed = smoothstep(0.55, 0.85, ca_noise(v_world.xz * 0.7 + 5.0)) * (1.0 - smoothstep(0.6, 0.9, r));
			c = mix(c, deep_color.rgb * vec3(0.8, 0.95, 0.85), weed * 0.35);
		}
		c += (ripple - 0.75) * 0.08;
		float foam = smoothstep(-0.34, -0.06, out_d + ripple * 0.06);
		c = mix(c, foam_color.rgb, foam * 0.8);
		float ice_k = 0.0;
		// 겨울: 얼음(옅은 얼룩·가는 금·가장자리 눈)과 얼음 구멍. 얼지 않은 계절엔 통째로 건너뛴다.
		if (frozen > 0.0) {
			float cloud = ca_noise(v_world.xz * 2.5) * 0.06;
			float crack = 1.0 - smoothstep(0.0, 0.025, abs(ca_noise(v_world.xz * 4.0 + 7.0) - 0.5));
			float snow = clamp(smoothstep(0.6, 0.95, ca_noise(v_world.xz * 1.3 + 3.0)) * 0.5 + smoothstep(-0.7, 0.0, out_d) * 0.75, 0.0, 1.0);
			vec3 ice = mix(ice_color.rgb - cloud - crack * 0.12, vec3(0.95, 0.97, 0.99), snow);
			float hd = length(v_world.xz - hole.xz);
			float open = 1.0 - smoothstep(hole_r - 0.03, hole_r, hd);
			float rim = smoothstep(hole_r + 0.14, hole_r, hd) * (1.0 - open);
			ice = mix(ice, vec3(0.98, 0.99, 1.0), rim * 0.85);
			ice_k = frozen * (1.0 - open);
			c = mix(c, deep_color.rgb * 0.75 + (ripple - 0.75) * 0.05, open * frozen);
			c = mix(c, ice, ice_k);
		}
		// 밤에는 하늘 반사(낮 하늘로 남아 있다)를 줄여 물이 혼자 밝게 뜨지 않게 한다.
		c *= mix(1.0, 0.55, night_glow);
		rough = mix(mix(0.08, 0.3, night_glow), 0.45, ice_k);
		spec = mix(mix(0.7, 0.2, night_glow), 0.4, ice_k);
	}
	// 물가 흙: 물에 닿은 곳은 젖어 어둡고 바깥으로 갈수록 마른다. 자갈 점과 겨울 눈.
	vec3 soil = vec3(0.0);
	float soil_rough = 0.9;
	if (is_bank > 0.0) {
		if (bank_n < 0.0) {
			bank_n = ca_noise(v_world.xz * 1.6 + 11.0);
		}
		float wet = smoothstep(0.0, max(bank * 0.8, 0.01), out_d);
		soil = mix(mud_color.rgb, bank_color.rgb, wet);
		float grit = ca_noise(v_world.xz * 9.0);
		soil *= 0.9 + grit * 0.2;
		soil = mix(soil, bank_color.rgb * 1.25, smoothstep(0.82, 0.9, ca_noise(v_world.xz * 6.0 + 2.0)) * 0.6);
		float bank_snow = season_snow * clamp(0.55 + bank_n * 0.6, 0.0, 1.0);
		soil = mix(soil, vec3(0.93, 0.95, 0.97), bank_snow);
		soil_rough = mix(0.9, 0.55, (1.0 - wet) * (1.0 - bank_snow));
	}
	ALBEDO = mix(c, soil, is_bank);
	ROUGHNESS = mix(rough, soil_rough, is_bank);
	SPECULAR = mix(spec, 0.2, is_bank);
}
