shader_type spatial;
// 강아지(한 덩어리 메시)를 뼈대 없이 움직인다: 다리 걷기(대각선 짝), 꼬리 흔들기, 고개 끄덕이기.
// 영역 경계는 부드럽게 섞어 찢어지지 않게 한다. 기준 높이·길이는 pet_dog.gd 가 메시 크기로 정해 준다.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool has_normal = false;
uniform float walk_phase = 0.0;
uniform float walk_amount = 0.0;
uniform float wag = 0.0;
uniform float nod = 0.0;
uniform float leg_top = 0.17;
uniform float stride = 0.07;
uniform float tail_z = -0.12;
uniform float tail_y = 0.28;
uniform float head_z = 0.07;
uniform float head_y = 0.27;

vec2 rot(vec2 p, float a) {
	return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
}

void vertex() {
	vec3 v = VERTEX;
	if (v.y < leg_top && walk_amount > 0.001) {
		float side = v.x > 0.0 ? 1.0 : -1.0;
		float front = v.z > 0.0 ? 1.0 : -1.0;
		float ph = walk_phase + (side * front > 0.0 ? 0.0 : PI);
		float k = (leg_top - v.y) / leg_top;
		v.z += sin(ph) * stride * k * walk_amount;
		v.y += max(0.0, cos(ph)) * stride * 0.35 * k * walk_amount;
	}
	float tw = clamp((tail_z - v.z) / 0.12, 0.0, 1.0) * smoothstep(tail_y - 0.05, tail_y + 0.05, v.y);
	if (tw > 0.0) {
		vec2 p = rot(vec2(v.x, v.z - tail_z), wag * tw);
		v.x = p.x;
		v.z = p.y + tail_z;
	}
	float hw = clamp((v.y - head_y) / 0.1, 0.0, 1.0) * smoothstep(head_z - 0.04, head_z + 0.05, v.z);
	if (hw > 0.0) {
		vec2 p = rot(vec2(v.y - head_y, v.z - head_z), nod * hw);
		v.y = p.x + head_y;
		v.z = p.y + head_z;
	}
	VERTEX = v;
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = 0.85;
	METALLIC = 0.0;
}
