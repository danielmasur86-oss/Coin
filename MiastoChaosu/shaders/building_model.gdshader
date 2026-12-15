// Budynki z modeli Kenney (City Kit Commercial, CC0).
// Kolory bierzemy z palety modelu, ale jasne ściany dostają zdjęciową fakturę
// (tynk / cegła / beton, ambientCG CC0) i kolor danej kamienicy; okna są szkłem
// odbijającym niebo, a nocą część z nich świeci (losowo, osobno dla każdego okna).
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

global uniform float night;
global uniform float wetness;

uniform sampler2D colormap : source_color, filter_linear;
uniform vec3 wall_tint : source_color = vec3(0.9, 0.88, 0.84);
uniform float tex_own_color = 0.0;     // 1 = kolor prosto ze zdjęcia (cegła)
uniform vec3 tex_avg = vec3(0.7);
uniform float tex_scale = 3.5;
uniform float lit_ratio = 0.3;
uniform sampler2D wall_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnorm;
varying float bseed;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 o = MODEL_MATRIX[3].xyz;
	bseed = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453) * 100.0;
}

void fragment() {
	vec3 c = texture(colormap, UV).rgb;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float blue = c.b - max(c.r, c.g);
	float glass = step(0.14, blue) * step(0.45, c.b);
	float side = 1.0 - step(0.6, abs(wnorm.y));
	// Jasna, nienasycona ściana elewacji.
	float wall = side * step(mx - mn, 0.13) * step(0.62, lum) * (1.0 - glass);

	float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 wuv = vec2(u, wpos.y) / tex_scale + bseed * 0.37;
	vec3 tex = texture(wall_color, wuv).rgb;
	vec3 tinted = wall_tint * clamp(tex / tex_avg, 0.0, 1.6) * min(lum / 0.92, 1.05);
	vec3 own = tex * 1.05;
	// Granatowe detale z palety (cokoły, gzymsy, ramy) – mniej nasycone, bardziej grafitowe.
	vec3 trim = mix(vec3(lum), c, 0.3) * 0.95;
	vec3 col = mix(trim, mix(tinted, own, tex_own_color), wall);
	// Pozostałe (ciemniejsze) części elewacji też dostają lekką fakturę betonu.
	col *= mix(vec3(1.0), clamp(tex / tex_avg, 0.7, 1.25), (1.0 - wall) * (1.0 - glass) * 0.35);

	float rough = mix(0.88, 0.75, wall);
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	if (glass > 0.5) {
		// Szyby: ciemne, gładkie, odbijają niebo. Nocą część okien świeci.
		vec3 cell = floor(vec3(wpos.x / 2.4, wpos.y / 3.0, wpos.z / 2.4));
		float hr = hash12(cell.xz * 1.37 + cell.y * 7.11 + bseed);
		float lit = step(hr, lit_ratio);
		col = mix(vec3(0.06, 0.08, 0.11), c * 0.45, 0.55);
		col += hash12(cell.xz + cell.y * 3.1 + bseed * 0.5) * 0.03;
		rough = 0.06;
		metal = 0.55;
		vec3 lamp = mix(vec3(1.0, 0.78, 0.48), vec3(0.85, 0.9, 1.0), step(0.75, hash12(cell.xz * 3.3 + cell.y)));
		glow = lamp * lit * (0.3 + 0.35 * hash12(cell.xz * 7.7 + cell.y * 1.9 + bseed));
	}
	if (side < 0.5) {
		// Dachy: papa / beton, po deszczu ciemniejsze.
		col *= 0.85 + 0.3 * fbm(wpos.xz * 0.5);
		rough = mix(0.95, 0.35, wetness);
	}
	// Przyciemnienie przy chodniku i zawilgocenie po deszczu.
	col *= mix(0.6, 1.0, smoothstep(0.0, 1.5, wpos.y));
	col *= 1.0 - wetness * 0.25 * (1.0 - smoothstep(0.0, 2.0, wpos.y)) * side;
	col *= mix(1.0, 0.82, wetness * (1.0 - glass));
	rough = mix(rough, rough * 0.6, wetness);

	float near = 1.0 - smoothstep(25.0, 70.0, length(VERTEX));
	if (wall > 0.5) {
		vec3 t = abs(wnorm.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		NORMAL = world_normal_map(texture(wall_normal, wuv).rgb, NORMAL, t, vec3(0.0, 1.0, 0.0), VIEW_MATRIX, mix(0.3, 1.1, near));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow * mix(0.05, 3.0, night);
}
