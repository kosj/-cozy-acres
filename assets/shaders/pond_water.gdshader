// 연못. 가운데는 깊은 색, 가장자리는 얕은 색과 잔물결 거품. 원 중심과 반지름은 farm.gd 가 넣는다.
shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 deep_color : source_color = vec4(0.18, 0.40, 0.62, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.42, 0.72, 0.80, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 0.95, 1.0);
uniform vec3 center = vec3(0.0);
uniform float radius = 2.4;

global uniform float night_glow;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = v_world.xz - center.xz;
	float r = length(d) / radius;
	float ripple = ca_noise(v_world.xz * 2.2 + vec2(TIME * 0.35, TIME * 0.2))
			+ ca_noise(v_world.xz * 4.1 - vec2(TIME * 0.3, TIME * 0.45)) * 0.5;
	vec3 c = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.35, 0.95, r));
	c += (ripple - 0.75) * 0.08;
	float foam = smoothstep(0.86, 0.96, r + ripple * 0.05);
	c = mix(c, foam_color.rgb, foam * 0.8);
	// 밤에는 하늘 반사(낮 하늘로 남아 있다)를 줄여 물이 혼자 밝게 뜨지 않게 한다.
	ALBEDO = c * mix(1.0, 0.55, night_glow);
	ROUGHNESS = mix(0.08, 0.3, night_glow);
	SPECULAR = mix(0.7, 0.2, night_glow);
}
