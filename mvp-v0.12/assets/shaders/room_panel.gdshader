shader_type spatial;
// Paneles metálicos procedurales para paredes, suelos y persianas de las salas
// de la nave (sin texturas externas). tiles = paneles a lo largo de U y V.
render_mode cull_disabled;

uniform vec4 base : source_color = vec4(0.25, 0.3, 0.45, 1.0);
uniform vec2 tiles = vec2(4.0, 3.0);
uniform float seam = 0.035;
uniform float bolts = 1.0;
uniform float slats = 0.0;      // > 0: láminas horizontales (persiana)
uniform float metallic_v = 0.35;
uniform float roughness_v = 0.55;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_line = 0.0;  // franja luminosa a esta altura de V (0 = ninguna)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 t = UV * tiles;
	vec2 f = fract(t);
	vec2 cell = floor(t);
	float n = hash(cell) * 0.14 + hash(floor(UV * 90.0)) * 0.035;
	float e = max(max(step(f.x, seam), step(1.0 - seam, f.x)), max(step(f.y, seam), step(1.0 - seam, f.y)));
	vec3 c = base.rgb * (0.86 + n);
	c *= 1.0 - e * 0.5;
	if (slats > 0.0) {
		float s = fract(UV.y * slats);
		c *= 0.78 + 0.22 * smoothstep(0.0, 0.5, s) - 0.25 * step(0.9, s);
	}
	if (bolts > 0.5) {
		vec2 q = min(f, 1.0 - f);
		float b = step(length(q - vec2(0.08)), 0.03);
		c = mix(c, c * 1.6 + 0.05, b);
	}
	vec3 em = vec3(0.0);
	if (glow_line > 0.0) {
		float g = 1.0 - smoothstep(0.0, 0.012, abs(UV.y - glow_line));
		em = glow.rgb * g * 2.0;
	}
	ALBEDO = c;
	METALLIC = metallic_v;
	ROUGHNESS = clamp(roughness_v + n - 0.07, 0.05, 1.0);
	EMISSION = em;
}
