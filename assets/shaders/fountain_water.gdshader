// 분수 물그릇의 물낯. 가운데는 깊은 색, 벽 가까이는 얕은 색과 잔물결,
// 물줄기가 떨어지는 자리(impact_count 개, impact_r 반지름의 원 위)에서는 동그란 물결이 퍼진다.
// 겨울(frozen = 1)에는 물결이 멈추고 옅은 얼음색이 된다. 원 중심은 이 메시의 원점, 반지름은 radius.
shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 deep_color : source_color = vec4(0.20, 0.46, 0.62, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.46, 0.76, 0.82, 1.0);
uniform vec4 foam_color : source_color = vec4(0.93, 0.97, 0.97, 1.0);
uniform vec4 ice_color : source_color = vec4(0.80, 0.90, 0.95, 1.0);
uniform float radius = 1.44;
uniform float hole = 0.0;
uniform float impact_r = 0.95;
uniform int impact_count = 6;
uniform float impact_phase = -2.0;
uniform float frozen : hint_range(0.0, 1.0) = 0.0;

global uniform float night_glow;

varying vec2 v_local;
varying vec3 v_world;

void vertex() {
	v_local = VERTEX.xz;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(v_local);
	if (r > radius || r < hole) {
		discard;
	}
	float t = TIME * (1.0 - frozen);
	float ripple = ca_noise(v_world.xz * 3.0 + vec2(t * 0.45, t * 0.3))
			+ ca_noise(v_world.xz * 5.5 - vec2(t * 0.4, t * 0.55)) * 0.5;
	float k = r / radius;
	vec3 c = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.2, 0.95, k));
	c += (ripple - 0.75) * 0.09;
	// 물줄기가 떨어지는 자리마다 퍼지는 동그란 물결
	float rings = 0.0;
	for (int i = 0; i < 8; i++) {
		if (i >= impact_count) {
			break;
		}
		float a = radians(impact_phase + 360.0 * float(i) / float(impact_count));
		vec2 p = vec2(sin(a), cos(a)) * impact_r;
		float d = length(v_local - p);
		float wave = sin(d * 34.0 - t * 6.0 + float(i) * 1.7 + ripple * 1.5);
		rings += smoothstep(0.6, 1.0, wave) * smoothstep(0.38, 0.03, d) * 0.65;
	}
	// 벽에 닿는 가장자리 거품
	float edge = smoothstep(0.88, 0.98, k + ripple * 0.04);
	float foam = clamp(rings * 0.8 + edge * 0.7, 0.0, 1.0);
	c = mix(c, foam_color.rgb, foam);
	// 겨울: 얼음(옅은 얼룩과 가는 금)
	float cloud = ca_noise(v_world.xz * 2.5) * 0.06;
	float crack = 1.0 - smoothstep(0.0, 0.025, abs(ca_noise(v_world.xz * 4.0 + 7.0) - 0.5));
	c = mix(c, ice_color.rgb - cloud - crack * 0.1, frozen);
	ALBEDO = c * mix(1.0, 0.55, night_glow);
	ROUGHNESS = mix(mix(0.06, 0.3, night_glow), 0.35, frozen);
	SPECULAR = mix(mix(0.75, 0.2, night_glow), 0.5, frozen);
	ALPHA = mix(0.88, 0.97, max(foam, frozen));
}
