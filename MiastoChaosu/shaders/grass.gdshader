// Trawa w parkach: plamy różnych odcieni zieleni.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = fbm(wpos.xz * 0.15);
	float g = hash12(floor(wpos.xz * 30.0)) * 0.05;
	vec3 a = vec3(0.17, 0.34, 0.12);
	vec3 b = vec3(0.3, 0.42, 0.16);
	ALBEDO = mix(a, b, n) + g;
	ROUGHNESS = 0.95;
}
