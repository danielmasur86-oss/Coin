shader_type canvas_item;
// Lekka „kamera filmowa” na całym obrazie: winieta, delikatne rozszczepienie kolorów przy
// brzegach, ciepłe światła / chłodne cienie (split toning) i ziarno. Jeden tani przebieg.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float vignette = 0.32;
uniform float aberration = 0.0018;
uniform float grain = 0.025;
uniform float warmth = 0.5;      // 0..1, rano i wieczorem cieplej
uniform float night = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	float r2 = dot(d, d);
	vec2 off = d * aberration * r2 * 4.0;
	vec3 c;
	c.r = texture(screen, uv + off).r;
	c.g = texture(screen, uv).g;
	c.b = texture(screen, uv - off).b;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// Split toning: cienie lekko w stronę chłodnego turkusu, światła w stronę ciepłego bursztynu.
	vec3 shadow_t = mix(vec3(0.96, 1.0, 1.04), vec3(0.92, 0.98, 1.08), night);
	vec3 high_t = mix(vec3(1.0), vec3(1.05, 1.0, 0.92), warmth);
	c *= mix(shadow_t, high_t, smoothstep(0.1, 0.7, l));
	// Winieta.
	c *= 1.0 - vignette * smoothstep(0.08, 0.55, r2 * 1.6);
	// Ziarno (zmienia się w czasie).
	float n = hash(uv * vec2(1920.0, 1080.0) + fract(TIME * 7.13) * 100.0) - 0.5;
	c += n * grain * (1.0 - l * 0.6);
	COLOR = vec4(c, 1.0);
}
