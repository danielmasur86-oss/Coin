// Chodnik: płyty 1×1 m z wgłębionymi fugami na zdjęciowej fakturze betonu (ambientCG, CC0);
// krawężnik z betonu. Po deszczu ciemnieje i błyszczy.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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
	vec2 uv;
	vec3 tw;
	vec3 bw;
	if (wnorm.y > 0.5) {
		vec2 t = wpos.xz;
		uv = t / 2.5;
		tw = vec3(1.0, 0.0, 0.0);
		bw = vec3(0.0, 0.0, 1.0);
		vec2 f = abs(fract(t) - 0.5);
		float joint = smoothstep(0.46, 0.49, max(f.x, f.y));
		float tile = hash12(floor(t)) * 0.1 - 0.05;
		float dirt = fbm(t * 0.3) * 0.12;
		vec3 photo = texture(tex_color, uv).rgb / 0.354;
		col = photo * vec3(0.5, 0.49, 0.475) * (1.0 + tile - dirt - joint * 0.2);
		// Fugi wgłębione, płyty lekko nierówne.
		h = (-joint * 0.008 + hash12(floor(t) + 0.5) * 0.003) * near;
	} else {
		bool xside = abs(wnorm.x) > 0.5;
		uv = vec2(xside ? wpos.z : wpos.x, wpos.y) / 2.0;
		tw = xside ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		bw = vec3(0.0, 1.0, 0.0);
		col = texture(tex_color, uv).rgb / 0.354 * 0.52;
	}
	NORMAL = bump_normal(VERTEX, NORMAL, h);
	NORMAL = world_normal_map(texture(tex_normal, uv).rgb, NORMAL, tw, bw, VIEW_MATRIX, mix(0.4, 1.0, near));
	ALBEDO = col * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.9, 0.3, wetness);
}
