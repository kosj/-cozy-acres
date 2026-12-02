// 넓은 땅. 월드 좌표 노이즈로 두 가지 풀색과 마른 풀 자리를 섞어 평평한 단색 느낌을 없앤다.
shader_type spatial;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 color_a : source_color = vec4(0.40, 0.56, 0.25, 1.0);
uniform vec4 color_b : source_color = vec4(0.50, 0.63, 0.30, 1.0);
uniform vec4 color_dry : source_color = vec4(0.64, 0.66, 0.36, 1.0);
uniform float scale = 0.15;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float n = ca_noise(p * scale) * 0.6 + ca_noise(p * scale * 3.3 + 7.0) * 0.4;
	float dry = ca_noise(p * 0.045 + 17.0);
	vec3 c = mix(color_a.rgb, color_b.rgb, smoothstep(0.32, 0.72, n));
	c = mix(c, color_dry.rgb, smoothstep(0.62, 0.86, dry) * 0.55);
	// 아주 잔 얼룩
	c *= 0.94 + ca_noise(p * 2.2) * 0.12;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
