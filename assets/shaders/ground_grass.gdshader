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

// 걸어 다니는 범위 (x, z, 너비, 깊이). 그 바깥은 숲 바닥처럼 어둡고 푸르게 바뀐다.
uniform vec4 walk_rect = vec4(-1000.0, -1000.0, 2000.0, 2000.0);
uniform vec4 forest_color : source_color = vec4(0.25, 0.36, 0.17, 1.0);
// 풀밭 군데군데 아주 작은 흰·노란 꽃점(멀리서 보면 들판이 반짝인다). 0이면 없다.
uniform float speck_amount : hint_range(0.0, 2.0) = 1.0;

// 가까이에서 보이는 풀밭 결(무더기 얼룩·풀잎 자국·클로버). 낮은 화질에서는 0(location.gd).
uniform float detail : hint_range(0.0, 1.0) = 1.0;

// 계절(SeasonLook): 풀색과 눈
global uniform vec4 season_grass;
global uniform float season_snow;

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
	// 아주 넓은 밝기 얼룩(구름 그림자처럼 천천히 바뀌는 들판)
	c *= 0.92 + ca_noise(p * 0.022 + 5.0) * 0.16;
	// 아주 잔 얼룩
	c *= 0.94 + ca_noise(p * 2.2) * 0.12;
	float rough = 1.0;

	if (detail > 0.0) {
		// 풀 무더기: 얼룩의 가장자리를 잔 노이즈로 뜯어서, 흐릿한 바탕이 아니라 붓으로 찍은 것처럼 보이게 한다
		float fine = ca_noise(p * vec2(10.0, 7.0));
		float big = ca_noise(p * 0.55 + 23.0) + (fine - 0.5) * 0.34;
		float deep = smoothstep(0.62, 0.67, big);
		c = mix(c, color_a.rgb * 0.9, deep * 0.42 * detail);
		c = mix(c, color_b.rgb * 1.07, (1.0 - smoothstep(0.27, 0.32, big)) * 0.4 * detail);
		// 풀잎 자국: 25cm 칸마다 드물게 짧은 획 둘(카메라가 늘 남쪽에서 보므로 세로획이 선 풀처럼 보인다)
		vec2 bg = p * 4.0;
		vec2 bc = floor(bg);
		float bh = ca_hash(bc + 31.7);
		if (bh > 0.52) {
			vec2 bp = fract(bg) - 0.5 - (vec2(ca_hash(bc + 4.9), ca_hash(bc + 6.1)) - 0.5) * 0.45;
			float up = clamp(0.5 - bp.y / 0.5, 0.0, 1.0);  // 0 뿌리 ~ 1 끝
			float lean = (bh - 0.76) * 0.5 * up;
			float w = 0.055 * (1.0 - up * 0.75);
			float s1 = 1.0 - smoothstep(w, w + 0.035, abs(bp.x - lean));
			float s2 = 1.0 - smoothstep(w, w + 0.035, abs(bp.x + 0.13 + lean * 1.4));
			float in_y = step(abs(bp.y), 0.25);
			c *= 1.0 + max(s1, s2 * step(up, 0.75)) * in_y * mix(-0.14, 0.13, up) * detail;
		}
		// 클로버: 짙은 무더기 안에만, 잎 세 장씩
		if (deep > 0.5) {
			vec2 kg = p * 5.5;
			vec2 kc = floor(kg);
			float kh = ca_hash(kc + 13.3);
			if (kh > 0.45) {
				vec2 kp = fract(kg) - 0.5 - (vec2(ca_hash(kc + 7.7), ca_hash(kc + 1.9)) - 0.5) * 0.4;
				float leaf = min(min(length(kp - vec2(0.0, -0.12)), length(kp - vec2(0.11, 0.07))), length(kp - vec2(-0.11, 0.07)));
				float lit = 1.0 - smoothstep(0.085, 0.12, leaf);
				c = mix(c, mix(color_a.rgb, color_b.rgb, kh) * vec3(0.88, 1.08, 0.92), lit * 0.75 * detail);
			}
		}
	}

	// 꽃점: 20cm 칸마다 드물게 하나. 들판 노이즈가 높은 곳에 몰린다.
	if (speck_amount > 0.0) {
		vec2 g = p * 5.0;
		vec2 cell = floor(g);
		float h = ca_hash(cell + 3.7);
		float meadow = smoothstep(0.5, 0.8, ca_noise(p * 0.09 + 41.0));
		if (h > 1.0 - 0.07 * meadow * speck_amount) {
			vec2 jit = vec2(ca_hash(cell + 1.1), ca_hash(cell + 2.3)) - 0.5;
			float d = length(fract(g) - 0.5 - jit * 0.5);
			float dot_m = 1.0 - smoothstep(0.1, 0.19, d);
			float tone = ca_hash(cell + 9.1);
			vec3 col = tone > 0.55 ? vec3(0.96, 0.94, 0.86) : (tone > 0.2 ? vec3(0.95, 0.8, 0.3) : vec3(0.72, 0.6, 0.86));
			c = mix(c, col, dot_m * 0.9);
		}
	}

	// 숲 바닥: 범위 밖으로 갈수록 어두운 풀색으로. 경계는 노이즈로 흔든다.
	vec2 lo = p - walk_rect.xy;
	vec2 hi = walk_rect.xy + walk_rect.zw - p;
	float inside = min(min(lo.x, lo.y), min(hi.x, hi.y));
	// (노이즈가 흔드는 폭이 ±1.5 라 inside 가 3 이상이면 숲 몫은 늘 0 → 노이즈 둘을 건너뛴다)
	if (inside < 3.0) {
		float forest = smoothstep(1.5, -4.0, inside + (ca_noise(p * 0.35) - 0.5) * 3.0);
		c = mix(c, forest_color.rgb * (0.82 + ca_noise(p * 1.3 + 3.0) * 0.36), forest * 0.85);
	}
	// 계절 풀색: 밝기는 두고 색만 바꾼다
	float g_lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, season_grass.rgb * g_lum * 2.1, season_grass.a);
	// 눈: 군데군데 덜 쌓인 곳이 있게
	// 눈 덮인 곳과 맨땅의 경계를 또렷하게(흐릿한 얼룩이 되지 않게). season_snow 가 클수록 맨땅이 줄어든다.
	// 눈이 없는 계절(season_snow = 0)에는 눈 노이즈 셋을 아예 건너뛴다(모든 픽셀이 같은 쪽으로 가는 분기라 싸다).
	float snow_m = 0.0;
	vec3 snow_c = vec3(0.0);
	if (season_snow > 0.01) {
		float snow_n = ca_noise(p * 0.33 + 17.0) * 0.7 + ca_noise(p * 1.9) * 0.3;
		snow_m = smoothstep(0.62 - season_snow * 0.5, 0.67 - season_snow * 0.5, snow_n);
		snow_c = vec3(0.8, 0.84, 0.9) * (0.94 + ca_noise(p * 2.7) * 0.08);
		c = mix(c, snow_c, snow_m);
	}

	float edge_n = (path_count > 0 || plaza_count > 0) ? ca_noise(p * 1.7) - 0.5 : 0.0;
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
			// 둥근 자갈: 칸마다 드물게 하나, 자리와 크기를 흔들어 줄 맞춘 네모로 보이지 않게 한다
			vec2 pg = p * 6.0;
			vec2 pc = floor(pg);
			float ph = ca_hash(pc + 5.3);
			if (ph > 0.6) {
				vec2 pj = (vec2(ca_hash(pc + 2.9), ca_hash(pc + 8.7)) - 0.5) * 0.5;
				float pr = 0.12 + ca_hash(pc + 11.1) * 0.16;
				vec2 pd = (fract(pg) - 0.5 - pj) * vec2(1.0, 1.25);
				float pl = length(pd);
				// 아래쪽 가장자리를 조금 어둡게 해서 살짝 솟은 돌처럼
				dirt *= 1.0 - (1.0 - smoothstep(pr, pr + 0.1, length(pd - vec2(0.02, 0.05)))) * 0.14;
				dirt = mix(dirt, dirt_a.rgb * (1.04 + ph * 0.18), (1.0 - smoothstep(pr - 0.05, pr, pl)) * 0.75);
			}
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
	// 길·광장 위에는 눈이 얇게
	c = mix(c, snow_c, snow_m * 0.35);
	c *= 1.0 - wetness * 0.28;
	ALBEDO = c;
	ROUGHNESS = mix(rough, 0.35, wetness * 0.7);
	SPECULAR = mix(0.15, 0.45, wetness);
}
