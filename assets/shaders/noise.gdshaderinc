// 텍스처 없이 쓰는 값 노이즈. 모바일 GPU의 낮은 정밀도에서도 깨지지 않도록 sin 대신 곱셈 해시를 쓴다.
float ca_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ca_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(ca_hash(i), ca_hash(i + vec2(1.0, 0.0)), u.x),
			mix(ca_hash(i + vec2(0.0, 1.0)), ca_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
