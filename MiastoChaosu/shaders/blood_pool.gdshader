shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Kałuża krwi: nieregularny kształt z szumu, mokry połysk, ciemniejsze brzegi.
instance uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = vnoise(p * 3.0 + seed) * 0.35 + vnoise(p * 9.0 + seed * 2.0) * 0.12;
	float shape = 0.62 + n - r;
	// Krople wokół
	float drops = step(0.86, vnoise(p * 14.0 + seed * 3.0)) * step(r, 0.95);
	float a = max(smoothstep(0.0, 0.05, shape), drops);
	if (a < 0.02) discard;
	float edge = smoothstep(0.0, 0.25, shape);
	ALBEDO = mix(vec3(0.16, 0.008, 0.006), vec3(0.045, 0.002, 0.002), edge);
	ROUGHNESS = 0.18;
	SPECULAR = 0.25;
	METALLIC = 0.0;
	ALPHA = a * 0.95;
}
