// Elewacje budynków: cegła, tynk, beton z płytami albo szkło (wieżowce).
// Okna z ramami, parapetami i nadprożami, część oświetlona od środka,
// gzymsy między piętrami, witryny sklepów na parterze, przyciemnienie przy ziemi.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.6, 0.6, 0.6);
uniform vec3 trim_color : source_color = vec3(0.85, 0.83, 0.8);
uniform float lit_ratio = 0.3;
uniform float seed = 0.0;
uniform int style = 0;            // 0 tynk, 1 cegła, 2 beton, 3 szkło
uniform float floor_h = 3.3;
uniform float win_w = 3.0;
global uniform float night;
global uniform float wetness;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = base_color;
	float rough = 0.85;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	float h = 0.0;
	float near = 1.0 - smoothstep(25.0, 70.0, length(VERTEX));
	if (abs(wnorm.y) < 0.5) {
		float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
		float y = wpos.y - 0.2;
		float shop_h = 4.2;
		bool ground = y < shop_h;
		vec2 cell = vec2(u / win_w, (y - shop_h) / floor_h);
		vec2 f = fract(cell);
		vec2 id = floor(cell);

		// Faktura ściany.
		if (style == 1) {
			vec2 b = vec2(u / 0.25, y / 0.075);
			b.x += step(1.0, mod(floor(b.y), 2.0)) * 0.5;
			vec2 bf = fract(b);
			// Z daleka cegły się zlewają (bez migotania / mory).
			float fw = max(fwidth(b.x), fwidth(b.y));
			float detail = 1.0 - smoothstep(0.25, 0.6, fw);
			float mortar = clamp(step(bf.x, 0.06) + step(bf.y, 0.12), 0.0, 1.0);
			col *= mix(1.0, 0.85 + hash12(floor(b) + seed) * 0.3, detail);
			col = mix(col, vec3(0.72, 0.7, 0.66), mortar * detail + 0.12 * (1.0 - detail));
			float soft_mortar = smoothstep(0.1, 0.0, bf.x) + smoothstep(0.18, 0.0, bf.y);
			h -= clamp(soft_mortar, 0.0, 1.0) * 0.008 * detail;
		} else if (style == 2) {
			vec2 pnl = fract(vec2(u / 3.0, y / 1.65));
			float seam = step(pnl.x, 0.012) + step(pnl.y, 0.02);
			col *= 0.92 + fbm(vec2(u, y) * 0.8) * 0.16;
			col *= 1.0 - clamp(seam, 0.0, 1.0) * 0.25;
		} else {
			col *= 0.94 + fbm(vec2(u, y) * 0.6 + seed) * 0.12;
		}

		if (style == 3 && !ground) {
			// Ściana kurtynowa: całe szkło z cienkimi szprosami.
			float mull = step(f.x, 0.04) + step(0.96, f.x) + step(f.y, 0.06);
			vec3 glass = mix(vec3(0.16, 0.24, 0.32), vec3(0.32, 0.42, 0.52), hash12(id + seed) * 0.6);
			col = mix(glass, trim_color * 0.6, clamp(mull, 0.0, 1.0));
			rough = mix(0.05, 0.4, clamp(mull, 0.0, 1.0));
			metal = 0.6;
			float hr = hash12(id * 1.3 + seed);
			glow = vec3(1.0, 0.85, 0.6) * step(hr, lit_ratio * 0.6) * 0.25 * (1.0 - clamp(mull, 0.0, 1.0));
		} else if (!ground) {
			// Okno w murze: rama, wnęka, parapet.
			float wx0 = 0.22, wx1 = 0.78, wy0 = 0.28, wy1 = 0.86;
			float inwin = step(wx0, f.x) * step(f.x, wx1) * step(wy0, f.y) * step(f.y, wy1);
			float frame = inwin * (1.0 - step(wx0 + 0.03, f.x) * step(f.x, wx1 - 0.03) * step(wy0 + 0.04, f.y) * step(f.y, wy1 - 0.04));
			float mid = inwin * step(abs(f.x - 0.5), 0.012);
			float sill = step(wx0 - 0.03, f.x) * step(f.x, wx1 + 0.03) * step(wy0 - 0.06, f.y) * step(f.y, wy0);
			float lintel_shadow = inwin * smoothstep(wy1 - 0.12, wy1, f.y);
			float hr = hash12(id + vec2(seed, seed * 1.7));
			float lit = step(hr, lit_ratio);
			vec3 inside = mix(vec3(0.05, 0.06, 0.08), vec3(0.12, 0.14, 0.17), hash12(id * 2.7 + seed));
			// Zasłony / żaluzje w części okien.
			float blinds = step(0.7, hash12(id * 5.1 + seed)) * step(0.5, fract(f.y * 18.0)) * 0.05;
			vec3 wcol = inside + blinds;
			col = mix(col, wcol, inwin);
			h += (-inwin * 0.08 + frame * 0.06 + sill * 0.05);
			col = mix(col, trim_color, max(frame, mid));
			col = mix(col, trim_color * 0.9, sill);
			col *= 1.0 - lintel_shadow * 0.5;
			rough = mix(rough, 0.06, inwin * (1.0 - frame));
			metal = mix(0.0, 0.3, inwin * (1.0 - frame));
			vec3 lamp = mix(vec3(1.0, 0.78, 0.48), vec3(0.85, 0.9, 1.0), step(0.75, hash12(id * 3.3)));
			glow = lamp * lit * inwin * (1.0 - max(frame, mid)) * (0.25 + 0.3 * hash12(id * 7.7)) * (1.0 - lintel_shadow * 0.6);
			// Gzyms między piętrami.
			float ledge = step(fract(cell.y), 0.05);
			col = mix(col, trim_color * 0.95, ledge * (style == 1 ? 1.0 : 0.6));
			h += ledge * 0.04;
		} else {
			// Parter: witryny sklepów z ramą i markizą.
			float sx = fract(u / 6.0);
			float shopwin = step(0.08, sx) * step(sx, 0.92) * step(0.25, y) * step(y, 3.2);
			float door = step(0.42, sx) * step(sx, 0.58) * step(y, 3.2);
			float awning = step(3.35, y) * step(y, 3.85);
			float sid = hash12(vec2(floor(u / 6.0), seed));
			vec3 aw = sid < 0.33 ? vec3(0.55, 0.12, 0.1) : (sid < 0.66 ? vec3(0.1, 0.3, 0.2) : vec3(0.15, 0.2, 0.4));
			vec3 shop_inside = mix(vec3(0.05, 0.05, 0.055), vec3(0.11, 0.1, 0.09), hash12(vec2(floor(u / 6.0), 3.0)));
			// Wnętrze sklepu: półki/regały jako jaśniejsze poziome pasy w głębi.
			shop_inside += step(0.7, fract(y * 1.6)) * step(0.5, y) * 0.04;
			col = mix(col, vec3(0.12, 0.12, 0.13), step(3.2, y) * step(y, 3.35));
			col = mix(col, shop_inside, shopwin);
			col = mix(col, vec3(0.07), door * shopwin);
			col = mix(col, aw * (0.85 + 0.15 * step(0.5, fract(u * 1.5))), awning * step(0.5, sid + 0.2));
			rough = mix(rough, 0.05, shopwin);
			glow = vec3(1.0, 0.86, 0.65) * shopwin * (1.0 - door) * (0.06 + 0.1 * sid) * smoothstep(0.25, 2.8, y);
			// Szyld nad witryną.
			float sign_band = step(2.95, y) * step(y, 3.2) * step(0.2, sx) * step(sx, 0.8);
			col = mix(col, aw * 1.6 + 0.1, sign_band);
			glow += aw * sign_band * 0.6;
		}
		// Przyciemnienie przy chodniku (okluzja) i lekkie zabrudzenie u dołu.
		col *= mix(0.55, 1.0, smoothstep(0.0, 1.2, y));
		// Zawilgocenie przy ziemi po deszczu.
		col *= 1.0 - wetness * 0.25 * (1.0 - smoothstep(0.0, 2.0, y));
		col *= 0.95 + 0.05 * smoothstep(0.0, 12.0, y);
	} else {
		// Dach: papa / żwir.
		col = vec3(0.26, 0.26, 0.27) * (0.85 + 0.3 * fbm(wpos.xz * 0.5)) * mix(1.0, 0.7, wetness);
		rough = mix(0.95, 0.35, wetness);
	}
	NORMAL = bump_normal(VERTEX, NORMAL, h * near);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	// W nocy oświetlone okna i witryny świecą mocniej.
	EMISSION = glow * mix(0.7, 3.2, night);
}
