shader_type spatial;
// 바닥 길 안내 화살표(뒤가 파인 화살촉). 땅에 눕힌 사각형 위에 그린다. 지역 +Z(UV 아래쪽)가 가는 방향이다.
// 밝은 크림색 화살촉에 짙은 테두리를 둘러 풀밭·흙길·눈밭 어디서나 보이게 한다.
// 인스턴스 사용자 값 r = 투명도(멀어질수록·발밑에서 흐려진다).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 fill : source_color = vec4(1.0, 0.95, 0.74, 1.0);
uniform vec4 edge : source_color = vec4(0.15, 0.21, 0.17, 1.0);

varying float v_alpha;

void vertex() {
	v_alpha = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// 꼭짓점 넷(앞 끝, 오른쪽 뒤, 파인 곳, 왼쪽 뒤)으로 된 오목 다각형까지의 부호 있는 거리
	vec2 v[4] = vec2[4](vec2(0.0, 0.52), vec2(0.46, -0.4), vec2(0.0, -0.16), vec2(-0.46, -0.4));
	float d = dot(p - v[0], p - v[0]);
	float s = 1.0;
	for (int i = 0; i < 4; i++) {
		int j = (i + 3) % 4;
		vec2 e = v[j] - v[i];
		vec2 w = p - v[i];
		vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		d = min(d, dot(b, b));
		bool c1 = p.y >= v[i].y;
		bool c2 = p.y < v[j].y;
		bool c3 = e.x * w.y > e.y * w.x;
		if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) {
			s = -s;
		}
	}
	d = s * sqrt(d) - 0.03;
	float aa = fwidth(d) * 1.2;
	float inner = 1.0 - smoothstep(-aa, aa, d);
	float outer = 1.0 - smoothstep(0.09 - aa, 0.09 + aa, d);
	ALBEDO = mix(edge.rgb, fill.rgb, inner);
	ALPHA = outer * mix(0.8, 0.96, inner) * v_alpha;
}
