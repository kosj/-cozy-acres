// 들꽃 카드(Decor). 아틀라스 한 칸을 붙인 사각형 한 장을 늘 카메라 쪽으로 돌려 세운다(세로축 빌보드).
// 위에서 비스듬히 내려다보는 카메라라 카드 윗부분을 카메라 반대쪽으로 조금 젖혀서(시선과 더 수직이 되게) 꽃이 납작해 보이지 않게 한다.
// 꽃마다(인스턴스 위치) 좌우 뒤집기, 흔들림 위상, 밝기를 조금씩 다르게 한다. 알파는 잘라서(scissor) 정렬 없이 그린다.
shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
// 카드 높이(m, 메시 기준). 흔들림 비율 계산에 쓴다.
uniform float card_height = 0.85;
// 카메라 반대쪽으로 젖히는 정도(0 = 똑바로)
uniform float lean = 0.45;
uniform float sway = 0.06;
uniform float speed = 1.5;
uniform float alpha_cut = 0.5;
// 아틀라스 칸 수(가로). 인스턴스 custom data 의 r = 칸 / cells
uniform float cells = 4.0;

// 계절이 지나면 들꽃이 줄어든다(SeasonLook)
global uniform float season_flowers;

varying float v_shade;
varying float v_cell;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float flip = ca_hash(floor(base.xz * 11.0) + 0.5) > 0.5 ? -1.0 : 1.0;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z));
	vec3 back = vec3(-right.z, 0.0, right.x);
	// 카메라 쪽(back)이 맞는지 확인: 카메라 앞 방향과 반대여야 한다.
	if (dot(back, INV_VIEW_MATRIX[2].xyz) < 0.0) {
		back = -back;
	}
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) - back * lean);
	float h = clamp(VERTEX.y / card_height, 0.0, 1.0);
	float gust = ca_noise(base.xz * 0.08 + vec2(TIME * 0.25, TIME * 0.1));
	float t = TIME * speed + base.x * 0.9 + base.z * 0.6;
	vec3 offs = right * sin(t) * sway * h * h * (0.6 + gust);
	vec3 world_off = right * VERTEX.x * sx * flip + up * VERTEX.y * sy + offs;
	VERTEX = inverse(mat3(MODEL_MATRIX)) * world_off;
	if (ca_hash(floor(base.xz * 13.0) + 7.0) > season_flowers) {
		VERTEX = vec3(0.0);
	}
	v_shade = 0.88 + ca_hash(floor(base.xz * 7.0)) * 0.2;
	v_cell = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec4 c = texture(atlas, vec2(v_cell + UV.x / cells, UV.y));
	if (c.a < alpha_cut) {
		discard;
	}
	// 줄기 아래쪽은 풀숲 그늘에 잠겨 살짝 어둡다.
	float ground = smoothstep(1.0, 0.65, UV.y);
	ALBEDO = c.rgb * v_shade * mix(0.68, 1.0, ground);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
