// Proceduralne kamienice (scripts/building_gen.gd). Rodzaj powierzchni w alfie koloru
// wierzchołka: 0 ściana (zdjęciowa faktura tynku/cegły/betonu), 1 kamień/sztukateria,
// 2 szyba z „pokojem” za nią, 3 farba/metal, 4 dach, 5 materiał markizy.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

global uniform float night;
global uniform float wetness;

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
	int ty = int(COLOR.a * 8.0);
	vec3 base = COLOR.rgb;
	float side = 1.0 - step(0.6, abs(wnorm.y));
	float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 wuv = abs(wnorm.y) > 0.6 ? wpos.xz / tex_scale : vec2(u, wpos.y) / tex_scale;
	wuv += bseed * 0.37;
	vec3 tex = texture(wall_color, wuv).rgb;
	vec3 col = base;
	float rough = 0.85;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	float spec = 0.5;
	bool use_nmap = false;

	if (ty == 0) {
		vec3 tinted = base * clamp(tex / tex_avg, 0.0, 1.6);
		col = mix(tinted, tex * 1.05 * mix(vec3(1.0), base / 0.8, 0.15), tex_own_color);
		// Lekkie zabrudzenia: zacieki pod gzymsami i ciemniejszy dół.
		float grime = fbm(vec2(u * 0.35, wpos.y * 0.12) + bseed);
		col *= 0.9 + 0.18 * grime;
		rough = 0.88;
		use_nmap = true;
	} else if (ty == 1) {
		float g = dot(tex / tex_avg, vec3(0.333));
		col = base * mix(1.0, clamp(g, 0.75, 1.2), 0.45);
		rough = 0.8;
	} else if (ty == 2) {
		// Szyba: rama i szprosy rysowane w shaderze, za szybą pokój (interior mapping).
		vec2 lp = UV;                     // metry od środka okna
		float hw = COLOR.r * 4.0;
		float hh = COLOR.g * 4.0;
		float kind = floor(UV2.y + 0.001);
		float sill = fract(UV2.y + 0.001) * 10.0;
		float seed = UV2.x + bseed;
		float fw = 0.065;
		float frame = 1.0 - step(abs(lp.x), hw - fw) * step(abs(lp.y), hh - fw);
		if (kind < 0.5) {
			frame = max(frame, 1.0 - step(0.03, abs(lp.x)));                  // słupek
			frame = max(frame, (1.0 - step(0.03, abs(lp.y - (hh - 0.5)))) * step(1.2, hh * 2.0));  // ślemię
		} else if (kind < 1.5) {
			frame = max(frame, (1.0 - step(0.04, abs(lp.y - (hh - 0.55)))));
			frame = max(frame, (1.0 - step(0.035, abs(lp.x))) * step(2.6, hw * 2.0));
		} else {
			frame = max(frame, (1.0 - step(0.05, abs(lp.y - (hh - 0.55)))));
		}
		vec3 fcol = mix(vec3(0.16, 0.16, 0.17), vec3(0.92, 0.92, 0.9), COLOR.b);
		if (frame > 0.5) {
			col = fcol;
			rough = 0.5;
		} else {
			vec3 n = normalize(wnorm);
			vec3 tng = normalize(cross(vec3(0.0, 1.0, 0.0), n));
			vec3 V = normalize(wpos - CAMERA_POSITION_WORLD);
			vec3 csz = vec3(max(3.4, hw * 2.0 + 1.4), 3.0, 4.0);
			vec2 f = vec2(lp.x / csz.x + 0.5, (lp.y + hh + sill) / csz.y);
			vec3 ld = vec3(dot(V, tng) / csz.x, V.y / csz.y, max(dot(V, -n), 0.05) / csz.z);
			float tx = (ld.x > 0.0 ? 1.0 - f.x : -f.x) / (abs(ld.x) < 1e-4 ? 1e-4 * sign(ld.x + 1e-6) : ld.x);
			float tyy = (ld.y > 0.0 ? 1.0 - f.y : -f.y) / (abs(ld.y) < 1e-4 ? 1e-4 * sign(ld.y + 1e-6) : ld.y);
			float tz = 1.0 / ld.z;
			float tm = min(min(tx, tyy), tz);
			vec3 hit = vec3(f + ld.xy * tm, ld.z * tm);
			vec2 cell = vec2(seed, seed * 1.7);
			float rh = hash12(cell * 1.37);
			vec3 wallc = mix(vec3(0.78, 0.72, 0.62), vec3(0.62, 0.7, 0.76), hash12(cell + 5.3)) * (0.75 + 0.3 * rh);
			vec3 room;
			if (tm == tz) {
				room = wallc * 0.9;
				if (kind > 0.5 && kind < 1.5) {
					// Sklep: regały z towarem.
					float sh = step(0.2, hit.y) * step(hit.y, 0.75) * step(0.5, fract(hit.y * 6.0));
					vec3 goods = mix(vec3(0.7, 0.3, 0.2), vec3(0.2, 0.4, 0.7), hash12(floor(hit.xy * vec2(14.0, 6.0)) + cell));
					room = mix(room, goods, sh * 0.8);
				} else {
					float shelf = step(0.15, hit.x) * step(hit.x, 0.15 + 0.4 * rh) * step(hit.y, 0.55);
					room = mix(room, vec3(0.25, 0.18, 0.12), shelf * step(0.3, rh));
					float pic = step(0.6, hit.x) * step(hit.x, 0.8) * step(0.5, hit.y) * step(hit.y, 0.7);
					room = mix(room, vec3(0.3, 0.35, 0.45) * (0.5 + rh), pic);
				}
			} else if (tm == tx) {
				room = wallc * 0.75;
			} else if (ld.y < 0.0) {
				room = mix(vec3(0.33, 0.24, 0.16), vec3(0.45, 0.42, 0.4), step(0.5, hash12(cell + 9.1)));
			} else {
				room = vec3(0.85);
			}
			room *= mix(1.0, 0.55, clamp(hit.z, 0.0, 1.0));
			// Firanki i rolety (nie w sklepach).
			if (kind < 0.5 || kind > 1.5) {
				vec2 gf = vec2(lp.x / (2.0 * hw) + 0.5, lp.y / (2.0 * hh) + 0.5);
				float blind = step(0.68, hash12(cell * 2.1));
				float cover = mix(0.2, 0.8, hash12(cell + 1.9));
				float bl = blind * step(1.0 - cover, gf.y);
				room = mix(room, vec3(0.85, 0.82, 0.75) * (0.85 + 0.15 * step(0.5, fract(gf.y * 30.0))), bl);
				float curtain = step(0.45, hash12(cell + 3.7)) * (1.0 - step(0.18, gf.x) * step(gf.x, 0.82));
				room = mix(room, vec3(0.9, 0.88, 0.82) * (0.8 + 0.2 * sin(gf.x * 60.0)), curtain * 0.85);
			}
			float lit = step(hash12(cell * 1.37 + 0.5), lit_ratio);
			if (kind > 0.5 && kind < 1.5) lit = 1.0;
			vec3 lamp = mix(vec3(1.0, 0.78, 0.5), vec3(0.85, 0.9, 1.0), step(0.75, hash12(cell * 3.3)));
			float dayl = 1.0 - night;
			float shop = step(0.5, kind) * step(kind, 1.5);
			glow = room * (dayl * mix(0.3, 0.55, shop) + lit * night * mix(1.6, 2.2, shop) * lamp) + room * lit * 0.08 * lamp;
			col = vec3(0.0);
			rough = 0.04;
			spec = 1.0;
		}
	} else if (ty == 3) {
		col = base;
		rough = 0.45;
		metal = step(dot(base, vec3(0.33)), 0.2) * 0.4;
	} else if (ty == 4) {
		col = base * (0.85 + 0.3 * fbm(wpos.xz * 0.5));
		if (abs(wnorm.y) < 0.97) {
			// Dachówki: rzędy wzdłuż spadku i przesunięte spoiny.
			float row = fract(wpos.y * 3.2);
			float rowi = floor(wpos.y * 3.2);
			float colj = fract(u * 3.0 + rowi * 0.5);
			col *= 0.72 + 0.28 * smoothstep(0.0, 0.25, row);
			col *= 0.85 + 0.15 * smoothstep(0.0, 0.08, colj) * smoothstep(1.0, 0.92, colj);
			col *= 0.9 + 0.2 * hash12(vec2(rowi, floor(u * 3.0 + rowi * 0.5)) + bseed);
		}
		rough = 0.9;
	} else {
		float stripe = step(0.5, fract(u * 2.2));
		col = base * mix(1.0, 1.25, stripe * step(0.4, dot(base, vec3(0.33))) );
		col = mix(col, vec3(0.92), stripe * 0.5);
		rough = 0.95;
	}

	if (ty != 2) {
		col *= mix(0.62, 1.0, smoothstep(0.0, 1.5, wpos.y));
		col *= 1.0 - wetness * 0.25 * (1.0 - smoothstep(0.0, 2.0, wpos.y)) * side;
		col *= mix(1.0, 0.82, wetness);
		if (side < 0.5) rough = mix(rough, 0.35, wetness);
	}
	rough = mix(rough, rough * 0.6, wetness);

	if (use_nmap) {
		float near = 1.0 - smoothstep(25.0, 70.0, length(VERTEX));
		vec3 t = abs(wnorm.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		NORMAL = world_normal_map(texture(wall_normal, wuv).rgb, NORMAL, t, vec3(0.0, 1.0, 0.0), VIEW_MATRIX, mix(0.3, 1.1, near));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
	SPECULAR = spec;
}
