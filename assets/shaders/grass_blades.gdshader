// 풀밭 MultiMesh 용. 버텍스 색 알파 = 풀잎 위치(0 뿌리 ~ 1 끝). 끝으로 갈수록 밝고 많이 흔들린다.
shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 root_color : source_color = vec4(0.36, 0.52, 0.22, 1.0);
uniform vec4 tip_color : source_color = vec4(0.60, 0.74, 0.34, 1.0);
uniform vec4 dry_color : source_color = vec4(0.74, 0.74, 0.40, 1.0);
// 강아지풀 이삭(버텍스 색 r = 0 인 곳)
uniform vec4 head_color : source_color = vec4(0.80, 0.78, 0.46, 1.0);
uniform float sway = 0.08;
uniform float speed = 1.6;
global uniform vec4 season_grass;
global uniform float season_snow;

varying float v_tip;
varying float v_head;
varying vec3 v_world;

void vertex() {
	v_tip = COLOR.a;
	v_head = 1.0 - COLOR.r;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_world = base;
	float gust = ca_noise(base.xz * 0.08 + vec2(TIME * 0.25, TIME * 0.1));
	float t = TIME * speed + base.x * 0.6 + base.z * 0.4;
	float bend = (sin(t) * 0.5 + 0.5) * (0.5 + gust);
	VERTEX.xz += vec2(bend, bend * 0.4) * sway * v_tip * v_tip;
	// 겨울에는 풀이 눈에 묻혀 거의 안 보인다
	VERTEX.y *= 1.0 - season_snow * 0.85;
	// 강아지풀 이삭은 겨울에 진다(한 점으로 오므려 그리지 않는다)
	VERTEX *= 1.0 - v_head * step(0.3, season_snow);
}

void fragment() {
	float patch = ca_noise(v_world.xz * 0.06 + 31.0);
	vec3 tip = mix(tip_color.rgb, dry_color.rgb, smoothstep(0.6, 0.85, patch) * 0.7);
	vec3 g = mix(root_color.rgb, tip, v_tip);
	g = mix(g, head_color.rgb * (0.82 + v_tip * 0.22), v_head);
	float g_lum = dot(g, vec3(0.3, 0.55, 0.15));
	ALBEDO = mix(g, season_grass.rgb * g_lum * 2.1, season_grass.a * (1.0 - v_head * 0.5));
	// 풀잎 앞뒷면 모두 하늘을 보는 노멀을 써서 땅과 같은 빛을 받게 한다(뒷면이 까맣게 되는 것 방지).
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
