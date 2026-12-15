// Korony drzew z modeli Kenney (Nature Kit, CC0): kolor z instancji MultiMesh
// (każde drzewo trochę inne), delikatne kołysanie na wietrze, mokre liście po deszczu.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

global uniform float wetness;
global uniform float rain;

uniform float sway = 0.02;

varying vec3 wpos;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float h = max(VERTEX.y, 0.0);
	float t = TIME * (1.1 + rain * 0.8) + o.x * 0.21 + o.z * 0.17;
	float amp = sway * (1.0 + rain * 1.5) * h * h;
	VERTEX.x += sin(t) * amp;
	VERTEX.z += cos(t * 0.83) * amp * 0.7;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = COLOR.rgb * (0.85 + 0.3 * fbm(wpos.xz * 1.3 + wpos.y));
	ALBEDO = col * mix(1.0, 0.8, wetness);
	ROUGHNESS = mix(0.85, 0.45, wetness);
}
