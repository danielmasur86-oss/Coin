shader_type spatial;
// Nadwozie z modelu Kenney: kolory z palety, lakier do przemalowania, przyciemniane szyby,
// reflektory i światła tylne świecące nocą / przy hamowaniu, koguty radiowozu.

global uniform float night;
global uniform float wetness;

uniform sampler2D colormap : source_color, filter_linear;
uniform vec3 paint : source_color = vec3(0.8, 0.1, 0.1);
uniform float paint_luma = 0.5;
uniform float recolor = 1.0;
uniform float head_on = 1.0;     // 0 = rozbite
uniform float tail_on = 1.0;
uniform float brake = 0.0;
uniform float siren_r = 0.0;
uniform float siren_b = 0.0;

void fragment() {
	vec3 c = texture(colormap, UV).rgb;
	float pm = COLOR.r * recolor;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 painted = paint * clamp(lum / max(paint_luma, 0.05), 0.55, 1.25);
	c = mix(c, painted, pm);
	float head = step(0.75, COLOR.g);
	float tail = step(0.75, COLOR.b);
	float sred = step(0.25, COLOR.g) * (1.0 - head);
	float sblue = step(0.25, COLOR.b) * (1.0 - tail);
	float glass = 1.0 - COLOR.a;

	// Rozbite światła są ciemne.
	float broken = head * (1.0 - head_on) + tail * (1.0 - tail_on);
	c *= 1.0 - 0.85 * broken;
	c = mix(c, vec3(0.035, 0.045, 0.06), glass);

	ALBEDO = c;
	METALLIC = mix(0.0, 0.3, pm) + glass * 0.6;
	ROUGHNESS = mix(mix(0.62, 0.24, pm), 0.06, glass) * (1.0 - 0.35 * wetness);
	SPECULAR = mix(0.5, 0.75, max(pm, glass));

	vec3 e = head * head_on * vec3(1.0, 0.95, 0.82) * mix(0.6, 5.5, night);
	e += tail * tail_on * vec3(1.0, 0.06, 0.04) * (mix(0.5, 2.2, night) + brake * 4.0);
	e += sred * vec3(1.0, 0.08, 0.06) * siren_r;
	e += sblue * vec3(0.15, 0.3, 1.0) * siren_b;
	EMISSION = e;
}
