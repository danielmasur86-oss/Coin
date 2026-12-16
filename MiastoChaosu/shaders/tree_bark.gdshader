// Kora drzew: pionowe bruzdy z szumu (bez tekstur), ciemniejsza przy ziemi i po deszczu.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

global uniform float wetness;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec2 p = vec2(UV.x * 6.0, UV.y * 1.3);
	float furrow = fbm(vec2(p.x * 3.0, p.y * 0.6));
	float cracks = smoothstep(0.35, 0.6, vnoise(vec2(p.x * 9.0, p.y * 2.0)));
	vec3 col = mix(vec3(0.17, 0.13, 0.1), vec3(0.36, 0.31, 0.26), furrow) * (0.75 + 0.35 * cracks);
	col *= mix(0.7, 1.0, smoothstep(0.0, 1.2, lpos.y));
	ALBEDO = col * mix(1.0, 0.65, wetness);
	ROUGHNESS = mix(0.95, 0.5, wetness);
	NORMAL = bump_normal(VERTEX, NORMAL, (furrow + cracks * 0.4) * 0.025);
}
