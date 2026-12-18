shader_type spatial;
// Nadwozie auta: lakier do przemalowania (z odbiciami nieba jak na lakierze bezbarwnym),
// przyciemniane szyby, chrom, czarny plastik, klosze reflektorów i świateł tylnych świecące
// nocą / przy hamowaniu, koguty radiowozu. proc = 1: nadwozie z car_gen.gd, gdzie UV.x to
// numer materiału; proc = 0: model Kenney z kolorami z palety.

global uniform float night;
global uniform float wetness;

uniform sampler2D colormap : source_color, filter_linear;
uniform vec3 paint : source_color = vec3(0.8, 0.1, 0.1);
uniform vec3 paint2 : source_color = vec3(0.9, 0.9, 0.9);
uniform float paint_luma = 0.5;
uniform float recolor = 1.0;
uniform float proc = 0.0;
uniform float head_on = 1.0;     // 0 = rozbite
uniform float tail_on = 1.0;
uniform float burnt = 0.0;      // spalony wrak (tryb zombie)
uniform float brake = 0.0;
uniform float siren_r = 0.0;
uniform float siren_b = 0.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float head = step(0.75, COLOR.g);
	float tail = step(0.75, COLOR.b);
	float sred = step(0.25, COLOR.g) * (1.0 - head);
	float sblue = step(0.25, COLOR.b) * (1.0 - tail);
	float glass = 1.0 - COLOR.a;
	vec3 c;
	float pm;
	float rough;
	float metal;
	float spec;
	if (proc > 0.5) {
		int m = int(UV.x + 0.5);
		pm = (m == 0 || m == 7) ? 1.0 : 0.0;
		vec3 base = (m == 7) ? paint2 : paint;
		c = base;
		rough = 0.16;
		metal = 0.25;
		spec = 0.7;
		if (m == 1) { c = vec3(0.025); rough = 0.6; metal = 0.0; spec = 0.4; }
		else if (m == 2) { c = vec3(0.7); rough = 0.12; metal = 1.0; }
		else if (m == 3) { c = vec3(0.42, 0.44, 0.47); rough = 0.04; metal = 0.85; }
		else if (m == 4) { c = vec3(0.45, 0.02, 0.02); rough = 0.08; metal = 0.2; }
		else if (m == 5) {
			// Kratka grilla.
			float g = step(0.5, fract(lpos.y * 22.0)) * step(0.4, fract(lpos.x * 14.0));
			c = mix(vec3(0.01), vec3(0.06), g);
			rough = 0.45; metal = 0.3;
		}
		else if (m == 6) { c = vec3(0.85); rough = 0.4; metal = 0.0; spec = 0.4; }
		// Delikatne przyciemnienie dołu nadwozia (brud, okluzja).
		float low = clamp((lpos.y + 0.1) / 0.55, 0.0, 1.0);
		c *= mix(0.55, 1.0, low);
		// Szczelina drzwi: pionowe linie na bokach.
		if (pm > 0.5 && abs(NORMAL.y) < 0.9) {
			float dz = min(abs(lpos.z - 0.92), abs(lpos.z + 0.18));
			c *= mix(0.25, 1.0, smoothstep(0.004, 0.012, dz) + step(0.97, abs(NORMAL.z)));
		}
	} else {
		c = texture(colormap, UV).rgb;
		pm = COLOR.r * recolor;
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 painted = paint * clamp(lum / max(paint_luma, 0.05), 0.55, 1.25);
		c = mix(c, painted, pm);
		rough = mix(0.62, 0.24, pm);
		metal = mix(0.0, 0.3, pm);
		spec = mix(0.5, 0.75, pm);
	}

	// Rozbite światła są ciemne.
	float broken = head * (1.0 - head_on) + tail * (1.0 - tail_on);
	c *= 1.0 - 0.85 * broken;
	c = mix(c, vec3(0.02, 0.026, 0.035), glass);

	ALBEDO = c;
	METALLIC = mix(metal, 0.7, glass);
	ROUGHNESS = mix(rough, 0.04, glass) * (1.0 - 0.35 * wetness);
	SPECULAR = mix(spec, 0.8, glass);
	if (proc > 0.5) {
		// Lakier bezbarwny: dodatkowa, ostra warstwa odbić.
		CLEARCOAT = pm;
		CLEARCOAT_ROUGHNESS = 0.05;
	}

	vec3 e = head * head_on * vec3(1.0, 0.95, 0.82) * mix(0.25, 5.5, night);
	e += tail * tail_on * vec3(1.0, 0.06, 0.04) * (mix(0.5, 2.2, night) + brake * 4.0);
	e += sred * vec3(1.0, 0.08, 0.06) * siren_r;
	e += sblue * vec3(0.15, 0.3, 1.0) * siren_b;
	EMISSION = e;
	if (burnt > 0.0) {
		// Spalony wrak: sadza, rdza, wybite szyby.
		vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float n = fract(sin(dot(floor(w.xz * 7.0 + w.y * 5.0), vec2(12.9, 78.2))) * 43758.5);
		vec3 soot = mix(vec3(0.03, 0.028, 0.026), vec3(0.22, 0.1, 0.05), n * 0.6);
		ALBEDO = mix(ALBEDO, soot, burnt * 0.9);
		ROUGHNESS = mix(ROUGHNESS, 0.95, burnt);
		METALLIC = mix(METALLIC, 0.2, burnt);
		CLEARCOAT = 0.0;
		EMISSION *= 1.0 - burnt;
	}
}
