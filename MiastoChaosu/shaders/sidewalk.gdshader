// Chodnik: płyty 1×1 m z fugami, zabrudzenia; krawężnik (boki) z betonu.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 col;
	if (wnorm.y > 0.5) {
		vec2 t = wpos.xz;
		vec2 f = abs(fract(t) - 0.5);
		float joint = smoothstep(0.47, 0.49, max(f.x, f.y));
		float tile = hash12(floor(t)) * 0.06;
		float dirt = fbm(t * 0.3) * 0.12;
		float v = 0.58 + tile - dirt - joint * 0.12;
		col = vec3(v, v * 0.98, v * 0.95);
	} else {
		float v = 0.62 - fbm(wpos.xz * 2.0) * 0.1;
		col = vec3(v);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
