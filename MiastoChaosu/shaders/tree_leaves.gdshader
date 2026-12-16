// Korony proceduralnych drzew: karty z kępami liści (alpha scissor), kolor drzewa
// z instancji MultiMesh × okluzja z koloru wierzchołka, prześwitywanie liści pod słońce,
// kołysanie na wietrze, mokre liście po deszczu.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/noise.gdshaderinc"

global uniform float wetness;
global uniform float rain;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.0016;

varying vec3 wpos;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float h = max(VERTEX.y, 0.0);
	float t = TIME * (1.1 + rain * 0.8) + o.x * 0.21 + o.z * 0.17;
	float amp = sway * (1.0 + rain * 1.5) * h * h;
	// Drobne drżenie liści + kołysanie całej korony.
	float flutter = sin(TIME * 4.3 + VERTEX.x * 3.1 + VERTEX.z * 2.3 + o.x) * 0.03 * (1.0 + rain);
	VERTEX.x += sin(t) * amp + flutter;
	VERTEX.z += cos(t * 0.83) * amp * 0.7 + flutter * 0.6;
	VERTEX.y += flutter * 0.5;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(leaf_tex, UV);
	// Normalna korony bez odwracania dla tylnych ścian kart.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 col = tex.rgb * COLOR.rgb * 2.2 * (0.9 + 0.2 * fbm(wpos.xz * 0.4));
	ALBEDO = col * mix(1.0, 0.8, wetness);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = mix(0.8, 0.4, wetness);
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.55;
}
