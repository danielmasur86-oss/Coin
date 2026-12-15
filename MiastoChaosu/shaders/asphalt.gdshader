// Asfalt: ziarno z reliefem, łaty, koleiny; po deszczu ciemnieje i błyszczy,
// w zagłębieniach stoją kałuże z kręgami od kropli.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform float road_pitch = 52.0;
uniform float half_size = 156.0;
uniform float lane = 3.0;
global uniform float wetness;
global uniform float rain;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float grain = hash12(floor(p * 40.0)) * 0.06;
	float patches = smoothstep(0.55, 0.75, fbm(p * 0.06)) * 0.06;
	float stains = smoothstep(0.6, 0.8, fbm(p * 0.25 + 7.0)) * 0.05;
	vec2 rel = mod(p + half_size, road_pitch);
	vec2 dc = min(rel, road_pitch - rel);
	float tx = smoothstep(0.5, 0.0, abs(abs(dc.x - lane) - 0.85));
	float tz = smoothstep(0.5, 0.0, abs(abs(dc.y - lane) - 0.85));
	float tracks = max(tx * step(6.0, dc.y), tz * step(6.0, dc.x));
	float base = 0.21 + grain - patches - stains - tracks * 0.035;
	vec3 col = vec3(base, base, base * 1.05);

	// Kałuże w koleinach i zagłębieniach.
	float hole = fbm(p * 0.09 + 11.0) + tracks * 0.12;
	float puddle = smoothstep(0.6, 0.66, hole) * smoothstep(0.35, 0.95, wetness);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(15.0, 45.0, dist);
	// Relief ziarna (znika w kałużach i z daleka, żeby nie migotało).
	float h = (vnoise(p * 9.0) * 0.004 + vnoise(p * 31.0) * 0.002) * near * (1.0 - puddle);
	if (puddle > 0.01 && rain > 0.02) {
		h += rain_ripples(p * 1.3, TIME) * 0.0025 * puddle * rain * near;
	}
	NORMAL = bump_normal(VERTEX, NORMAL, h);

	float wet = max(wetness * 0.9, puddle);
	ALBEDO = col * mix(1.0, 0.6, wet);
	float rough = mix(0.92, 0.14, wetness);
	ROUGHNESS = mix(rough, 0.03, puddle);
	SPECULAR = mix(0.4, 0.6, wet);
}
