// Chodnik: płyty 1×1 m z wgłębionymi fugami, zabrudzenia; krawężnik z betonu.
// Po deszczu ciemnieje i błyszczy.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

global uniform float wetness;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 col;
	float h = 0.0;
	float near = 1.0 - smoothstep(12.0, 35.0, length(VERTEX));
	if (wnorm.y > 0.5) {
		vec2 t = wpos.xz;
		vec2 f = abs(fract(t) - 0.5);
		float joint = smoothstep(0.46, 0.49, max(f.x, f.y));
		float tile = hash12(floor(t)) * 0.06;
		float dirt = fbm(t * 0.3) * 0.12;
		float v = 0.58 + tile - dirt - joint * 0.12;
		col = vec3(v, v * 0.98, v * 0.95);
		// Fugi wgłębione, płyty lekko nierówne.
		h = (-joint * 0.008 + hash12(floor(t) + 0.5) * 0.003) * near;
	} else {
		float v = 0.62 - fbm(wpos.xz * 2.0) * 0.1;
		col = vec3(v);
	}
	NORMAL = bump_normal(VERTEX, NORMAL, h);
	ALBEDO = col * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.9, 0.3, wetness);
}
