// Wspólne funkcje szumu (bez tekstur – działa także w przeglądarce).
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// Wypukłości bez tekstur normalnych: zaburza normalną na podstawie pochodnych
// ekranowych wysokości h (w metrach). vtx i n w przestrzeni widoku.
vec3 bump_normal(vec3 vtx, vec3 n, float h) {
	vec3 dpdx = dFdx(vtx);
	vec3 dpdy = dFdy(vtx);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - grad);
}

// Fala kręgów od kropli deszczu na kałużach (wysokość).
float rain_ripples(vec2 p, float t) {
	vec2 cell = floor(p);
	float h = 0.0;
	for (int i = 0; i < 2; i++) {
		for (int j = 0; j < 2; j++) {
			vec2 c = cell + vec2(float(i), float(j)) - 0.5;
			float r = hash12(c);
			vec2 center = c + vec2(hash12(c + 7.1), hash12(c + 3.3));
			float ph = fract(t * 0.9 + r);
			float d = length(p - center);
			float ring = sin((d - ph * 0.9) * 40.0) * smoothstep(0.12, 0.0, abs(d - ph * 0.9));
			h += ring * (1.0 - ph);
		}
	}
	return h;
}

// Mapa normalnych ze zdjęcia nałożona w zadanym układzie świata (t – wzdłuż U, b – wzdłuż V),
// bez polegania na stycznych siatki. n – bieżąca normalna w przestrzeni widoku.
vec3 world_normal_map(vec3 tex, vec3 n, vec3 t_world, vec3 b_world, mat4 view, float strength) {
	vec3 m = tex * 2.0 - 1.0;
	m.xy *= strength;
	vec3 t = normalize((view * vec4(t_world, 0.0)).xyz);
	vec3 b = normalize((view * vec4(b_world, 0.0)).xyz);
	t = normalize(t - n * dot(n, t));
	b = normalize(b - n * dot(n, b));
	return normalize(t * m.x + b * m.y + n * m.z);
}
