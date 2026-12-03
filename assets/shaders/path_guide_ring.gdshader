shader_type spatial;
// 길 안내 도착 표시: 땅 위 동그라미 하나와, 밖으로 천천히 퍼지는 물결.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 fill : source_color = vec4(1.0, 0.95, 0.74, 1.0);
uniform vec4 edge : source_color = vec4(0.15, 0.21, 0.17, 1.0);
uniform float alpha = 1.0;

void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float aa = fwidth(r) * 1.2;
	// 테두리가 있는 고리
	float inner = smoothstep(0.5 - aa, 0.5 + aa, r) * (1.0 - smoothstep(0.6 - aa, 0.6 + aa, r));
	float outer = smoothstep(0.44 - aa, 0.44 + aa, r) * (1.0 - smoothstep(0.66 - aa, 0.66 + aa, r));
	// 퍼지는 물결(1.4초마다)
	float t = fract(TIME * 0.7);
	float wr = mix(0.62, 0.98, t);
	float wave = (1.0 - smoothstep(0.0, 0.035 + aa, abs(r - wr))) * (1.0 - t);
	ALBEDO = mix(edge.rgb, fill.rgb, max(inner, wave));
	ALPHA = max(outer * mix(0.75, 1.0, inner), wave * 0.85) * alpha;
}
