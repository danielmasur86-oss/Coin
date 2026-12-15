// Budynek z proceduralnymi oknami (część okien świeci wieczorem).
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.6, 0.6, 0.6);
uniform float lit_ratio = 0.35;
uniform float seed = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = base_color;
	float rough = 0.85;
	float glow = 0.0;
	if (abs(wnorm.y) < 0.5) {
		float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
		vec2 cell = vec2(u / 3.0, (wpos.y - 0.2) / 3.4);
		vec2 f = fract(cell);
		vec2 id = floor(cell);
		float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.28, f.y) * step(f.y, 0.82) * step(1.0, id.y);
		float h = hash(id + vec2(seed, seed * 1.7) + floor(wpos.xz * 0.05));
		vec3 glass = vec3(0.07, 0.09, 0.13);
		col = mix(col, glass, win);
		rough = mix(rough, 0.08, win);
		glow = win * step(h, lit_ratio) * (0.7 + 0.6 * hash(id * 3.1));
		// parter: witryny sklepów
		float shop = step(id.y, 0.5) * step(0.12, f.x) * step(f.x, 0.88) * step(0.15, f.y) * step(f.y, 0.85);
		col = mix(col, vec3(0.1, 0.12, 0.14), shop);
		glow += shop * 0.6;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	EMISSION = vec3(1.0, 0.78, 0.45) * glow * 0.45;
}
