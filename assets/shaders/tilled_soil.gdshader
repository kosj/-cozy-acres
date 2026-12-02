// 괭이로 간 흙. 고랑 줄무늬와 흙덩이 얼룩, 가장자리를 조금 어둡게 한다. wet 로 젖은 흙.
shader_type spatial;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec4 dry_color : source_color = vec4(0.56, 0.39, 0.26, 1.0);
uniform vec4 wet_color : source_color = vec4(0.33, 0.22, 0.15, 1.0);
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying vec3 v_local;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local = VERTEX;
}

void fragment() {
	vec3 base = mix(dry_color.rgb, wet_color.rgb, wet);
	float furrow = sin(v_world.z * 6.2831 * 3.0) * 0.5 + 0.5;
	float clod = ca_noise(v_world.xz * 9.0);
	float edge = smoothstep(0.36, 0.48, max(abs(v_local.x), abs(v_local.z)));
	vec3 c = base * (0.86 + furrow * 0.14) * (0.9 + clod * 0.2);
	c *= 1.0 - edge * 0.25;
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.55, wet);
	SPECULAR = mix(0.15, 0.4, wet);
}
