// Asfalt: zdjęciowa tekstura (ambientCG, CC0) z mapą normalnych i szorstkości,
// łaty, koleiny; po deszczu ciemnieje i błyszczy, w zagłębieniach stoją kałuże.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform float road_pitch = 52.0;
uniform float half_size = 156.0;
uniform float lane = 3.0;
uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
global uniform float rain;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	// Dwie skale tekstury przeplecione szumem – bez widocznego powtarzania kafla.
	vec2 uv1 = p / 4.5;
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / 7.3 + 0.37;
	float mixer = smoothstep(0.35, 0.65, fbm(p * 0.05));
	vec3 photo = mix(texture(tex_color, uv1).rgb, texture(tex_color, uv2).rgb, mixer);
	vec3 nmap = mix(texture(tex_normal, uv1).rgb, texture(tex_normal, uv2).rgb, mixer);
	float prough = mix(texture(tex_rough, uv1).r, texture(tex_rough, uv2).r, mixer);

	float patches = smoothstep(0.55, 0.75, fbm(p * 0.06)) * 0.22;
	float stains = smoothstep(0.6, 0.8, fbm(p * 0.25 + 7.0)) * 0.18;
	vec2 rel = mod(p + half_size, road_pitch);
	vec2 dc = min(rel, road_pitch - rel);
	float tx = smoothstep(0.5, 0.0, abs(abs(dc.x - lane) - 0.85));
	float tz = smoothstep(0.5, 0.0, abs(abs(dc.y - lane) - 0.85));
	float tracks = max(tx * step(6.0, dc.y), tz * step(6.0, dc.x));
	vec3 col = photo * (0.78 / 0.277 * 0.27) * (1.0 - patches - stains - tracks * 0.12);

	// Kałuże w koleinach i zagłębieniach.
	float hole = fbm(p * 0.09 + 11.0) + tracks * 0.12;
	float puddle = smoothstep(0.6, 0.66, hole) * smoothstep(0.35, 0.95, wetness);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(15.0, 45.0, dist);
	float h = 0.0;
	if (puddle > 0.01 && rain > 0.02) {
		h += rain_ripples(p * 1.3, TIME) * 0.0025 * puddle * rain * near;
	}
	NORMAL = bump_normal(VERTEX, NORMAL, h);
	NORMAL = world_normal_map(nmap, NORMAL, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), VIEW_MATRIX, (1.0 - puddle) * mix(0.35, 1.0, near));

	float wet = max(wetness * 0.9, puddle);
	ALBEDO = col * mix(1.0, 0.6, wet);
	float rough = mix(clamp(prough * 1.25, 0.6, 1.0), 0.14, wetness);
	ROUGHNESS = mix(rough, 0.03, puddle);
	SPECULAR = mix(0.4, 0.6, wet);
}
