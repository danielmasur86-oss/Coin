// Niebo: gradient zależny od pory dnia, tarcza słońca z poświatą, chmury z szumu
// (rzutowane na płaszczyznę wysoko nad miastem, oświetlone od strony słońca),
// gwiazdy nocą i zachmurzenie przy deszczu. Bez tekstur – działa w przeglądarce.
shader_type sky;
#include "res://shaders/noise.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.22, 0.42, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.76, 0.88);
uniform vec3 ground_color : source_color = vec3(0.12, 0.11, 0.1);
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.6, 0.68);
uniform float coverage = 0.45;      // 0 = bezchmurnie, 1 = całkiem zachmurzone
uniform float stars = 0.0;
uniform vec2 cloud_offset = vec2(0.0);
uniform float sun_disc = 1.0;

float clouds(vec2 p) {
	// Szum z zawirowaniem: kłębiaste cumulusy.
	vec2 q = vec2(fbm(p + vec2(0.0, 1.7)), fbm(p + vec2(5.2, 1.3)));
	float n = fbm(p * 1.2 + q * 1.6);
	n += 0.35 * vnoise(p * 6.0 + q * 3.0) - 0.15;
	return n;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.5));
	// Pod horyzontem: zamglona ziemia.
	col = mix(col, mix(horizon_color * 0.85, ground_color, clamp(-h * 3.0, 0.0, 1.0)), step(h, 0.0));

	vec3 sun_dir = vec3(0.0, 1.0, 0.0);
	vec3 sun_col = vec3(0.0);
	if (LIGHT0_ENABLED) {
		sun_dir = LIGHT0_DIRECTION;
		sun_col = LIGHT0_COLOR * LIGHT0_ENERGY;
		float sd = max(dot(d, sun_dir), 0.0);
		col += sun_col * (pow(sd, 6.0) * 0.18 + pow(sd, 60.0) * 0.35) * (1.0 - coverage * 0.6);
		col += sun_col * smoothstep(0.99955, 0.9998, sd) * 18.0 * sun_disc * (1.0 - smoothstep(0.55, 0.85, coverage));
	}

	if (h > 0.0) {
		// Chmury na płaszczyźnie ~1,5 km nad ziemią.
		vec2 uv = d.xz / (h + 0.06) * 0.55 + cloud_offset;
		float n = clouds(uv);
		float thr = mix(0.72, 0.28, coverage);
		float dens = smoothstep(thr, thr + 0.22, n);
		// Oświetlenie: próbka przesunięta w stronę słońca daje jaśniejsze brzegi.
		float n2 = clouds(uv + sun_dir.xz * 0.12);
		float shade = clamp(0.55 + (n - n2) * 2.5, 0.0, 1.0);
		float sd = max(dot(d, sun_dir), 0.0);
		vec3 cc = mix(cloud_shade, cloud_lit, shade);
		cc += sun_col * pow(sd, 10.0) * 0.4 * (1.0 - dens);
		float fade = smoothstep(0.0, 0.18, h);
		col = mix(col, cc, dens * fade * 0.95);
		// Gwiazdy (zasłaniane przez chmury).
		if (stars > 0.01) {
			vec2 sp = d.xz / (h + 0.4) * 300.0;
			float st = step(0.9965, hash12(floor(sp)));
			float tw = 0.6 + 0.4 * hash12(floor(sp) + 3.7);
			col += vec3(0.9, 0.93, 1.0) * st * tw * stars * (1.0 - dens) * smoothstep(0.05, 0.3, h);
		}
	}
	COLOR = col;
}
