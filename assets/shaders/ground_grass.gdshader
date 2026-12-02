// 넓은 땅. 월드 좌표 노이즈로 두 가지 풀색과 마른 풀 자리를 섞어 평평한 단색 느낌을 없앤다.
// 흙길(선분)과 돌 포장 광장(원)도 여기서 같이 그려서 따로 메시를 깔지 않는다. 가장자리는 노이즈로 들쭉날쭉하게 한다.
shader_type spatial;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 color_a : source_color = vec4(0.40, 0.56, 0.25, 1.0);
uniform vec4 color_b : source_color = vec4(0.50, 0.63, 0.30, 1.0);
uniform vec4 color_dry : source_color = vec4(0.64, 0.66, 0.36, 1.0);
uniform float scale = 0.15;

// 흙길: 선분 (ax, az, bx, bz)
uniform int path_count = 0;
uniform vec4 path_segs[12];
uniform float path_width = 1.7;
uniform vec4 dirt_a : source_color = vec4(0.62, 0.49, 0.34, 1.0);
uniform vec4 dirt_b : source_color = vec4(0.54, 0.41, 0.28, 1.0);

// 돌 포장: 원 (x, z, 반지름, 0)
uniform int plaza_count = 0;
uniform vec4 plazas[4];
uniform vec4 stone_a : source_color = vec4(0.70, 0.67, 0.61, 1.0);
uniform vec4 stone_b : source_color = vec4(0.60, 0.58, 0.55, 1.0);
uniform vec4 mortar : source_color = vec4(0.42, 0.40, 0.36, 1.0);
uniform float stone_size = 0.55;

// 비 오는 날 땅을 조금 어둡고 윤기 나게 한다.
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	return length(p - (a + ab * t));
}

// 들쭉날쭉한 돌: 격자마다 한 점을 흔들어 두고 가장 가까운 두 점까지 거리 차로 줄눈을 만든다.
vec3 cobble(vec2 p) {
	vec2 g = p / stone_size;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = vec2(ca_hash(cell + o), ca_hash(cell + o + 19.7));
			vec2 r = o + 0.15 + h * 0.7 - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = h.x;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float gap = sqrt(d2) - sqrt(d1);
	vec3 s = mix(stone_a.rgb, stone_b.rgb, id);
	s *= 0.9 + ca_noise(p * 7.0) * 0.16;
	return mix(mortar.rgb, s, smoothstep(0.05, 0.16, gap));
}

void fragment() {
	vec2 p = v_world.xz;
	float n = ca_noise(p * scale) * 0.6 + ca_noise(p * scale * 3.3 + 7.0) * 0.4;
	float dry = ca_noise(p * 0.045 + 17.0);
	vec3 c = mix(color_a.rgb, color_b.rgb, smoothstep(0.32, 0.72, n));
	c = mix(c, color_dry.rgb, smoothstep(0.62, 0.86, dry) * 0.55);
	// 아주 잔 얼룩
	c *= 0.94 + ca_noise(p * 2.2) * 0.12;
	float rough = 1.0;

	float edge_n = ca_noise(p * 1.7) - 0.5;
	if (path_count > 0) {
		float d = 100.0;
		for (int i = 0; i < 12; i++) {
			if (i >= path_count) break;
			d = min(d, seg_dist(p, path_segs[i].xy, path_segs[i].zw));
		}
		float half_w = path_width * 0.5 + edge_n * 0.45;
		float m = 1.0 - smoothstep(half_w - 0.18, half_w + 0.06, d);
		if (m > 0.0) {
			vec3 dirt = mix(dirt_a.rgb, dirt_b.rgb, ca_noise(p * 3.1));
			// 작은 자갈
			float pebble = step(0.86, ca_hash(floor(p * 9.0)));
			dirt = mix(dirt, dirt_a.rgb * 1.18, pebble * 0.6);
			// 길 가운데가 더 다져져 밝다
			dirt *= 0.92 + (1.0 - d / max(half_w, 0.1)) * 0.1;
			c = mix(c, dirt, m);
			rough = mix(rough, 0.95, m);
		}
	}
	if (plaza_count > 0) {
		for (int i = 0; i < 4; i++) {
			if (i >= plaza_count) break;
			float d = length(p - plazas[i].xy);
			float r = plazas[i].z + edge_n * 0.3;
			float m = 1.0 - smoothstep(r - 0.1, r + 0.05, d);
			if (m > 0.0) {
				c = mix(c, cobble(p), m);
				rough = mix(rough, 0.8, m);
			}
		}
	}
	c *= 1.0 - wetness * 0.28;
	ALBEDO = c;
	ROUGHNESS = mix(rough, 0.35, wetness * 0.7);
	SPECULAR = mix(0.15, 0.45, wetness);
}
