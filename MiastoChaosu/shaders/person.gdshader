shader_type spatial;
render_mode cull_disabled;
// Realistyczna postać (siatka MakeHuman): skóra z ustami, powiekami i brwiami, oczy z tęczówką,
// rzęsy; ubranie na osobnej warstwie (rękawy, nogawki, pas spodni i buty wycinane parametrami
// z UV2), spódnica, krótkie włosy (powłoka na głowie) i długie włosy (zasłona z pasmami).

uniform int part = 0;            // 0 ciało, 1 ubranie, 2 spódnica, 3 włosy, 4 długie włosy
uniform vec3 skin : source_color = vec3(0.8, 0.6, 0.5);
uniform vec3 hair : source_color = vec3(0.15, 0.1, 0.07);
uniform vec3 eye_col : source_color = vec3(0.3, 0.2, 0.1);
uniform vec3 top_col : source_color = vec3(0.3, 0.3, 0.4);
uniform vec3 bottom_col : source_color = vec3(0.15, 0.18, 0.28);
uniform vec3 shoe_col : source_color = vec3(0.08, 0.07, 0.07);
uniform float sleeve = 0.3;      // 0..1: gdzie na ręce kończy się rękaw
uniform float leg_cut = 1.0;     // 0..1: gdzie na nodze kończy się nogawka
uniform float waist = 0.32;      // wysokość paska na tułowiu
uniform float collar = 1.5;     // dekolt (tułów powyżej – bez ubrania)
uniform float hair_cut = 0.0;    // linia włosów (wyżej = cofnięte czoło)
uniform float bald = 9.0;        // łysina na czubku (mniejsze = większa)
uniform float stripes = 0.0;     // paski na koszulce
uniform float lipstick = 0.0;
uniform float age = 0.0;         // 0..1: zmarszczki i bledsze usta
uniform float zombie = 0.0;      // 0..1: sina skóra, krew, brud, podarte ubranie
uniform float blood_seed = 0.0;  // przesunięcie plam krwi

varying vec3 lp;

vec3 blood_col(float wet) { return mix(vec3(0.16, 0.012, 0.01), vec3(0.36, 0.02, 0.02), wet); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 c = skin;
	float rough = 0.55;
	float spec = 0.35;
	if (part == 0) {
		float region = COLOR.a;
		if (region < 0.25) {
			// Skóra: lekkie zróżnicowanie, czerwieńsze usta, ciemniejsze powieki, brwi.
			float n = vnoise(UV * 900.0) * 0.5 + vnoise(UV * 220.0) * 0.5;
			c *= 0.94 + 0.1 * n;
			vec3 lip = mix(skin * vec3(0.78, 0.5, 0.5), vec3(0.55, 0.08, 0.12), lipstick);
			c = mix(c, lip, COLOR.r * (0.85 - 0.3 * age));
			c *= 1.0 - 0.18 * COLOR.g;
			float brow = smoothstep(0.25, 0.8, COLOR.b);
			brow *= 0.75 + 0.25 * vnoise(UV * vec2(2600.0, 600.0));
			c = mix(c, min(hair * 0.9, skin * 0.45), brow * 0.65);
			rough = mix(0.5, 0.3, COLOR.r);
			spec = 0.32;
			if (zombie > 0.0) {
				// Sina, ziemista skóra, ciemne oczodoły, żyły i zaschnięta krew.
				float l = dot(c, vec3(0.3, 0.55, 0.15));
				vec3 dead = vec3(0.5, 0.55, 0.45) * (0.55 + 0.6 * l) * (0.85 + 0.25 * vnoise(UV * 60.0 + blood_seed));
				c = mix(c, dead, 0.75 * zombie);
				c *= 1.0 - 0.55 * zombie * COLOR.g;
				float vein = smoothstep(0.47, 0.5, vnoise(UV * 300.0)) * smoothstep(0.53, 0.5, vnoise(UV * 300.0));
				c = mix(c, vec3(0.2, 0.22, 0.3), vein * 0.4 * zombie);
				float b = smoothstep(0.6, 0.72, vnoise(UV * 35.0 + blood_seed) * 0.7 + COLOR.r * 0.6);
				c = mix(c, blood_col(vnoise(UV * 200.0)), b * zombie);
				rough = mix(rough, 0.25, b * zombie);
			}
		} else if (region < 0.75) {
			// Oko: kierunek od środka gałki w COLOR.rgb (przód = +z).
			vec3 d = COLOR.rgb * 2.0 - 1.0;
			float f = d.z;
			c = vec3(0.86, 0.83, 0.79);
			float iris = smoothstep(0.84, 0.865, f);
			float ring = smoothstep(0.9, 0.95, f);
			vec3 ic = mix(eye_col, vec3(0.75, 0.72, 0.6), zombie) * (0.6 + 0.6 * ring);
			c = mix(c, vec3(0.7, 0.62, 0.4), 0.6 * zombie);
			c = mix(c, ic, iris);
			c = mix(c, vec3(0.01), smoothstep(0.965, 0.972, f));
			rough = 0.05;
			spec = 0.6;
		} else {
			c = vec3(0.02);
			rough = 0.8;
		}
	} else if (part == 1) {
		// Region z COLOR (one-hot, interpolowany): r ręka, g noga, b stopa, a głowa/dłoń.
		vec4 w = COLOR;
		float torso = 1.0 - w.r - w.g - w.b - w.a;
		float p = UV2.x;
		if (w.a > 0.5) discard;
		int code = 0;
		float best = torso;
		if (w.r > best) { code = 1; best = w.r; }
		if (w.g > best) { code = 2; best = w.g; }
		if (w.b > best) { code = 3; best = w.b; }
		if (code == 1) {
			if (p > sleeve && w.r > 0.98) discard;   // na styku z tułowiem p jest mieszane
			c = top_col;
		} else if (code == 2) {
			if (p > leg_cut && w.g > 0.98) discard;
			c = bottom_col;
		} else if (code == 3) {
			c = shoe_col;
			rough = 0.45;
		} else {
			if (p > collar) discard;
			c = p < waist ? bottom_col : top_col;
		}
		if (stripes > 0.5 && (code == 0 || code == 1) && !(code == 0 && p < waist)) {
			c *= 0.75 + 0.25 * step(0.5, fract(lp.z * 900.0));
		}
		if (zombie > 0.0) {
			// Brud, rozdarcia (ciemne) i plamy krwi.
			vec2 q = vec2(lp.x + lp.y, lp.z) * 260.0 + blood_seed;
			c *= 1.0 - 0.35 * zombie * vnoise(q * 0.5);
			float tear = smoothstep(0.7, 0.74, vnoise(q * 1.3));
			c = mix(c, vec3(0.03), tear * zombie);
			float b = smoothstep(0.55, 0.68, vnoise(q * 0.8 + 7.0));
			c = mix(c, blood_col(vnoise(q * 4.0)), b * zombie * 0.9);
		}
		// Tkanina: drobna faktura.
		c *= 0.92 + 0.08 * vnoise(vec2(lp.x, lp.z) * 4000.0);
		rough = code == 3 ? rough : 0.88;
		spec = 0.25;
	} else if (part == 2) {
		c = bottom_col * (0.92 + 0.08 * vnoise(vec2(lp.x, lp.z) * 3000.0));
		rough = 0.85;
		spec = 0.25;
	} else if (part == 3) {
		float edge = vnoise(UV * 1400.0) * 0.07;
		if (UV2.x < hair_cut + edge || UV2.x > bald - edge) discard;
		float s = vnoise(vec2(UV.x * 1600.0, UV.y * 160.0));
		c = hair * (0.7 + 0.5 * s);
		rough = 0.6;
		spec = 0.22;
	} else {
		float s = vnoise(vec2(UV.x * 140.0, UV.y * 8.0));
		if (UV.y > 0.86 - 0.18 * vnoise(vec2(UV.x * 30.0, 0.0))) discard;
		c = hair * (0.6 + 0.5 * s) * mix(1.0, 0.8, UV.y);
		rough = 0.65;
		spec = 0.2;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	// Delikatne „prześwitywanie” skóry pod światło.
	if (part == 0 && COLOR.a < 0.25) {
		BACKLIGHT = skin * vec3(0.35, 0.12, 0.08);
	}
}
