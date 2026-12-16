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
	if (glass > 0.5 && side > 0.5) {
		// Szyby z „pokojami” za nimi (interior mapping): promień z kamery wchodzi w pudełko
		// pokoju 3,6 × 3,2 × 4 m i trafia w tylną ścianę, boczną ścianę, podłogę albo sufit.
		vec3 n = normalize(wnorm);
		vec3 tng = abs(n.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 V = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 csz = vec3(3.6, 3.2, 4.0);
		vec2 lp = vec2(dot(wpos, tng), wpos.y - 0.2) / csz.xy;
		vec3 ld = vec3(dot(V, tng) / csz.x, V.y / csz.y, max(dot(V, -n), 0.05) / csz.z);
		vec2 f = fract(lp);
		vec2 cell2 = floor(lp);
		float tx = (ld.x > 0.0 ? 1.0 - f.x : -f.x) / (abs(ld.x) < 1e-4 ? 1e-4 * sign(ld.x + 1e-6) : ld.x);
		float ty = (ld.y > 0.0 ? 1.0 - f.y : -f.y) / (abs(ld.y) < 1e-4 ? 1e-4 * sign(ld.y + 1e-6) : ld.y);
		float tz = 1.0 / ld.z;
		float tm = min(min(tx, ty), tz);
		vec3 hit = vec3(f + ld.xy * tm, ld.z * tm);
		float rh = hash12(cell2 * 1.37 + vec2(bseed, dot(n.xz, vec2(3.1, 7.7))));
		vec3 wallc = mix(vec3(0.75, 0.7, 0.62), vec3(0.62, 0.7, 0.76), hash12(cell2 + 5.3)) * (0.75 + 0.3 * rh);
		vec3 room;
		if (tm == tz) {
			room = wallc * 0.9;
			// Meble/obrazy na tylnej ścianie: ciemniejsze prostokąty.
			float shelf = step(0.15, hit.x) * step(hit.x, 0.15 + 0.4 * rh) * step(hit.y, 0.55);
			room = mix(room, vec3(0.25, 0.18, 0.12), shelf * step(0.3, rh));
			float pic = step(0.6, hit.x) * step(hit.x, 0.8) * step(0.5, hit.y) * step(hit.y, 0.7);
			room = mix(room, vec3(0.3, 0.35, 0.45) * (0.5 + rh), pic);
		} else if (tm == tx) {
			room = wallc * 0.75;
		} else if (ld.y < 0.0) {
			room = mix(vec3(0.33, 0.24, 0.16), vec3(0.45, 0.42, 0.4), step(0.5, hash12(cell2 + 9.1)));
		} else {
			room = vec3(0.85);
		}
		// Głębia: im dalej od okna, tym ciemniej.
		room *= mix(1.0, 0.55, clamp(hit.z, 0.0, 1.0));
		// Rolety / zasłony w części okien.
		float blind = step(0.72, hash12(cell2 * 2.1 + bseed));
		float cover = mix(0.25, 0.85, hash12(cell2 + 1.9));
		float bl = blind * step(1.0 - cover, f.y);
		room = mix(room, vec3(0.85, 0.82, 0.75) * (0.85 + 0.15 * step(0.5, fract(f.y * 30.0))), bl);
		float hr = hash12(cell2 * 1.37 + bseed + 0.5);
		float lit = step(hr, lit_ratio);
		vec3 lamp = mix(vec3(1.0, 0.78, 0.5), vec3(0.85, 0.9, 1.0), step(0.75, hash12(cell2 * 3.3)));
		// Za dnia wnętrze widać przy świetle z zewnątrz, nocą tylko zapalone pokoje.
		float dayl = 1.0 - night;
		vec3 inside = room * (dayl * 0.28 + lit * night * 1.6 * lamp) + room * lit * 0.08 * lamp;
		col = vec3(0.0);
		glow = inside;
		rough = 0.04;
		metal = 0.0;
	} else if (glass > 0.5) {
		col = vec3(0.06, 0.08, 0.11);
		rough = 0.1;
		metal = 0.5;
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
	EMISSION = glow;
	SPECULAR = mix(0.5, 1.0, glass);
}
