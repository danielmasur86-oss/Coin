// Kolory uniformów podawane w sRGB (bez konwersji).
// Skóra postaci (tekstura Kenney) z podmianą odcienia skóry, koloru włosów i barwy ubrań,
// żeby przechodnie z tych samych tekstur wyglądali różnie.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 skin_ref = vec3(0.96, 0.56, 0.43);    // kolor skóry w teksturze
uniform vec3 skin_new = vec3(0.96, 0.56, 0.43);    // docelowy odcień skóry
uniform vec3 hair_ref = vec3(0.13, 0.06, 0.06);
uniform vec3 hair_new = vec3(0.13, 0.06, 0.06);
uniform float cloth_hue = 0.0;                     // obrót barwy ubrań (0..1)
uniform float cloth_sat = 1.0;
uniform float cloth_val = 1.0;
uniform float recolor = 1.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec3 lin = texture(albedo_tex, UV).rgb;
	vec3 c = to_srgb(lin);       // porównania w sRGB (jak w pliku)
	vec3 outc = c;
	if (recolor > 0.5) {
		bool head = UV.x < 0.628 && UV.y < 0.478;
		vec3 hc = rgb2hsv(c);
		vec3 hr = rgb2hsv(skin_ref);
		float dh = abs(hc.x - hr.x);
		dh = min(dh, 1.0 - dh);
		float lr = lum(c) / lum(skin_ref);
		float skin = step(dh, 0.045) * step(hr.y * 0.6, hc.y) * step(hc.y, hr.y * 1.45)
			* step(head ? 0.78 : 0.45, lr) * step(lr, 1.3);
		if (skin > 0.5) {
			outc = skin_new * lr;
		} else if (head) {
			outc = hair_new * clamp(lum(c) / max(lum(hair_ref), 0.02), 0.0, 1.6);
		} else {
			vec3 h = rgb2hsv(c);
			h.x = fract(h.x + cloth_hue);
			h.y = clamp(h.y * cloth_sat, 0.0, 1.0);
			h.z = clamp(h.z * cloth_val, 0.0, 1.0);
			outc = hsv2rgb(h);
		}
	}
	ALBEDO = recolor > 0.5 ? to_linear(clamp(outc, 0.0, 1.0)) : lin;
	ROUGHNESS = 0.85;
}
