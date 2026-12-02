// 덤불(Decor). 덩어리 메시에 잎 텍스처를 위·옆 세 방향에서 비춰 입힌다(UV 없이 이음매 안 보이게).
// 꼭짓점 색 알파 = 높이(0 바닥 ~ 1 꼭대기): 아래는 그늘지고 위는 햇빛 받은 연두로, 꼭대기가 바람에 흔들린다.
shader_type spatial;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 1.6;
uniform vec4 shade_color : source_color = vec4(0.22, 0.33, 0.16, 1.0);
uniform vec4 sun_tint : source_color = vec4(0.94, 0.96, 0.8, 1.0);
uniform float sway = 0.035;
uniform float speed = 1.1;
global uniform vec4 season_leaf;
global uniform float season_snow;

varying vec3 v_world;
varying vec3 v_wnormal;
varying float v_h;
varying float v_var;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_h = COLOR.a;
	float t = TIME * speed + base.x * 0.7 + base.z * 0.5;
	VERTEX.xz += vec2(sin(t), cos(t * 0.8)) * sway * v_h * v_h;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_var = ca_hash(floor(base.xz * 3.0));
}

void fragment() {
	vec3 w = pow(abs(v_wnormal), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = v_world * tex_scale;
	vec3 c = texture(leaves, p.zy).rgb * w.x + texture(leaves, p.xz).rgb * w.y + texture(leaves, p.xy).rgb * w.z;
	// 덤불마다 색을 조금 다르게(노란기 ~ 푸른기)
	c *= mix(vec3(1.04, 1.0, 0.78), vec3(0.78, 0.92, 0.9), v_var);
	float ao = smoothstep(0.0, 0.75, v_h);
	c = mix(c * shade_color.rgb * 2.2, c * sun_tint.rgb, ao);
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, season_leaf.rgb * mix(vec3(1.0), vec3(1.05, 1.3, 1.2), v_var * 0.6) * lum * 1.9, season_leaf.a);
	c = mix(c, vec3(0.9, 0.93, 0.97), smoothstep(0.3, 0.75, v_wnormal.y) * season_snow * 0.85);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	// 부드럽게 빛이 통과하는 잎 느낌
	BACKLIGHT = vec3(0.12, 0.16, 0.06);
}
