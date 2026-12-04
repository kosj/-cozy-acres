// 분수 물줄기: 위 물그릇 가장자리에서 아래 물그릇으로 떨어지는 가는 관.
// 결(줄무늬)이 아래로 흘러가고, 아래로 갈수록 바깥으로 살짝 휘며 끝이 흩어진다.
// 메시는 세로 관(CylinderMesh, 원점이 가운데). 바깥 방향은 이 노드의 +Z.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 water_color : source_color = vec4(0.62, 0.86, 0.95, 1.0);
uniform vec4 streak_color : source_color = vec4(0.97, 1.0, 1.0, 1.0);
uniform float height = 1.06;
uniform float bend = 0.14;
uniform float speed = 1.6;

global uniform float night_glow;

varying float v_h;

void vertex() {
	// h: 위 0 → 아래 1
	v_h = clamp(0.5 - VERTEX.y / height, 0.0, 1.0);
	VERTEX.z += bend * v_h * v_h;
}

void fragment() {
	float n = ca_noise(vec2(UV.x * 7.0, UV.y * 5.0 - TIME * speed * 2.6));
	float n2 = ca_noise(vec2(UV.x * 13.0 + 3.0, UV.y * 9.0 - TIME * speed * 3.4));
	float streak = smoothstep(0.55, 0.85, n * 0.7 + n2 * 0.5);
	// 가장자리(옆에서 보이는 테두리)는 밝고 진하게, 가운데는 비치게
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	vec3 c = mix(water_color.rgb, streak_color.rgb, streak * 0.8 + rim * 0.35);
	// 빛을 받지 않는(unshaded) 물줄기: 그늘진 쪽이 회색 막대처럼 보이지 않게. 밤에는 낮춘다.
	ALBEDO = c * mix(vec3(0.92), vec3(0.34, 0.42, 0.6), night_glow);
	// 위는 그릇 가장자리에서 나오고, 아래 끝은 물낯에 닿으며 흩어진다
	float fade = smoothstep(0.0, 0.06, v_h) * (1.0 - smoothstep(0.86, 1.0, v_h));
	ALPHA = clamp((0.34 + streak * 0.5 + rim * 0.3) * fade, 0.0, 0.95);
}
