// Podłogi wnętrz: płytki (sklep), deski (mieszkanie), polerowany kamień (hol biurowca).
// Wzór jest liczony z pozycji w świecie, a faktura betonu (ambientCG, CC0) dodaje przybrudzenia.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform int mode = 0;            // 0 płytki, 1 deski, 2 kamień
uniform vec3 color_a : source_color = vec3(0.8);
uniform vec3 color_b : source_color = vec3(0.7);
uniform float tile = 0.6;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 dirt = clamp(texture(tex, p / 3.0).rgb / 0.36, 0.6, 1.4);
	vec3 col;
	float rough;
	if (mode == 0) {
		vec2 id = floor(p / tile);
		vec2 f = fract(p / tile);
		float grout = clamp(step(f.x, 0.025) + step(f.y, 0.025), 0.0, 1.0);
		col = mix(color_a, color_b, hash12(id) * 0.6) * mix(vec3(1.0), dirt, 0.25);
		col = mix(col, color_b * 0.45, grout);
		rough = mix(0.22, 0.9, grout);
	} else if (mode == 1) {
		float w = 0.19;
		float row = floor(p.y / w);
		float along = (p.x + hash12(vec2(row, 3.0)) * 5.0) / 1.7;
		vec2 pid = vec2(floor(along), row);
		float grain = fbm(vec2(p.x * 0.7, p.y * 22.0) + hash12(pid) * 17.0);
		col = mix(color_a, color_b, hash12(pid)) * (0.75 + 0.45 * grain);
		float seam = clamp(step(fract(p.y / w), 0.035) + step(fract(along), 0.004), 0.0, 1.0);
		col *= 1.0 - seam * 0.55;
		rough = mix(0.45, 0.8, seam);
	} else {
		vec2 id = floor(p / tile);
		vec2 f = fract(p / tile);
		float joint = clamp(step(f.x, 0.008) + step(f.y, 0.008), 0.0, 1.0);
		float vein = fbm(p * 0.9 + id * 3.7);
		vein = smoothstep(0.45, 0.75, vein) * 0.5 + fbm(p * 3.1 + id) * 0.25;
		col = mix(color_a, color_b, vein) * mix(vec3(1.0), dirt, 0.12);
		col = mix(col, color_b * 0.5, joint);
		rough = mix(0.08, 0.6, joint);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.6;
}
