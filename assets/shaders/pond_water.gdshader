// 연못. 가운데는 깊은 색, 가장자리는 얕은 색과 잔물결 거품. 원 중심과 반지름은 farm.gd 가 넣는다.
// 겨울(frozen = 1)에는 얼음이 덮이고 가장자리에 눈이 쌓인다. 얼음 구멍(hole, 월드 좌표) 하나만 물이 보인다(얼음낚시).
shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 deep_color : source_color = vec4(0.18, 0.40, 0.62, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.42, 0.72, 0.80, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 0.95, 1.0);
uniform vec3 center = vec3(0.0);
uniform float radius = 2.4;
uniform float frozen : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ice_color : source_color = vec4(0.78, 0.88, 0.93, 1.0);
uniform vec3 hole = vec3(0.0, -100.0, 0.0);
uniform float hole_r = 0.3;

global uniform float night_glow;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = v_world.xz - center.xz;
	float r = length(d) / radius;
	float ripple = ca_noise(v_world.xz * 2.2 + vec2(TIME * 0.35, TIME * 0.2))
			+ ca_noise(v_world.xz * 4.1 - vec2(TIME * 0.3, TIME * 0.45)) * 0.5;
	vec3 c = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.35, 0.95, r));
	c += (ripple - 0.75) * 0.08;
	float foam = smoothstep(0.86, 0.96, r + ripple * 0.05);
	c = mix(c, foam_color.rgb, foam * 0.8);
	// 겨울: 얼음(옅은 얼룩·가는 금·가장자리 눈)과 얼음 구멍
	float cloud = ca_noise(v_world.xz * 2.5) * 0.06;
	float crack = 1.0 - smoothstep(0.0, 0.025, abs(ca_noise(v_world.xz * 4.0 + 7.0) - 0.5));
	float snow = clamp(smoothstep(0.6, 0.95, ca_noise(v_world.xz * 1.3 + 3.0)) * 0.5 + smoothstep(0.72, 1.0, r) * 0.75, 0.0, 1.0);
	vec3 ice = mix(ice_color.rgb - cloud - crack * 0.12, vec3(0.95, 0.97, 0.99), snow);
	float hd = length(v_world.xz - hole.xz);
	float open = 1.0 - smoothstep(hole_r - 0.03, hole_r, hd);
	float rim = smoothstep(hole_r + 0.14, hole_r, hd) * (1.0 - open);
	ice = mix(ice, vec3(0.98, 0.99, 1.0), rim * 0.85);
	float ice_k = frozen * (1.0 - open);
	c = mix(c, deep_color.rgb * 0.75 + (ripple - 0.75) * 0.05, open * frozen);
	c = mix(c, ice, ice_k);
	// 밤에는 하늘 반사(낮 하늘로 남아 있다)를 줄여 물이 혼자 밝게 뜨지 않게 한다.
	ALBEDO = c * mix(1.0, 0.55, night_glow);
	ROUGHNESS = mix(mix(0.08, 0.3, night_glow), 0.45, ice_k);
	SPECULAR = mix(mix(0.7, 0.2, night_glow), 0.4, ice_k);
}
