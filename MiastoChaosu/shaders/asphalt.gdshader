// Asfalt: ziarno, łaty, ciemniejsze pasy od opon i lekka wilgoć (połysk).
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform float road_pitch = 52.0;
uniform float half_size = 156.0;
uniform float lane = 3.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float grain = hash12(floor(p * 40.0)) * 0.06;
	float patches = smoothstep(0.55, 0.75, fbm(p * 0.06)) * 0.06;
	float stains = smoothstep(0.6, 0.8, fbm(p * 0.25 + 7.0)) * 0.05;
	// Odległość do osi najbliższej ulicy w obu kierunkach.
	vec2 rel = mod(p + half_size, road_pitch);
	vec2 dc = min(rel, road_pitch - rel);
	// Koleiny: ciemniejsze pasy w miejscach, gdzie jeżdżą koła.
	float tx = smoothstep(0.5, 0.0, abs(abs(dc.x - lane) - 0.85));
	float tz = smoothstep(0.5, 0.0, abs(abs(dc.y - lane) - 0.85));
	float tracks = max(tx * step(6.0, dc.y), tz * step(6.0, dc.x)) * 0.035;
	float base = 0.19 + grain - patches - stains - tracks;
	ALBEDO = vec3(base, base, base * 1.05);
	float wet = smoothstep(0.62, 0.72, fbm(p * 0.04 + 3.0));
	ROUGHNESS = mix(0.92, 0.35, wet);
	SPECULAR = 0.4;
}
