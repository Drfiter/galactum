shader_type spatial;
// Paneles metálicos de paredes, suelos, casco y persianas de la nave.
// Usa texturas PBR reales (assets/textures/pbr, CC0 de ambientCG): color,
// normales y rugosidad, teñidas con `base`. Sin textura, vuelve a los paneles
// procedurales de antes. tiles = paneles a lo largo de U y V.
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

uniform bool use_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_mul = 0.5;    // repeticiones de la textura por panel
uniform float tint_gain = 1.0;  // brillo relativo al color base
uniform float normal_depth = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 t = UV * tiles;
	vec2 f = fract(t);
	vec2 cell = floor(t);
	vec3 c;
	float r;
	if (use_tex) {
		vec2 tuv = t * tex_mul;
		vec3 tex = texture(albedo_tex, tuv).rgb;
		// Color medio de la textura (último mipmap): el tinte conserva el detalle
		// pero el brillo medio queda en `base`, sin depender del espacio de color.
		vec3 avg = max(textureLod(albedo_tex, vec2(0.5), 12.0).rgb, vec3(0.02));
		// Leve variación por panel para que la repetición no se note.
		float v = 0.94 + hash(cell) * 0.12;
		c = base.rgb * (tex / avg) * tint_gain * v;
		r = clamp(texture(rough_tex, tuv).r * (roughness_v / 0.55), 0.06, 1.0);
		NORMAL_MAP = texture(normal_tex, tuv).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	} else {
		float n = hash(cell) * 0.14 + hash(floor(UV * 90.0)) * 0.035;
		float e = max(max(step(f.x, seam), step(1.0 - seam, f.x)), max(step(f.y, seam), step(1.0 - seam, f.y)));
		c = base.rgb * (0.86 + n);
		c *= 1.0 - e * 0.5;
		if (bolts > 0.5) {
			vec2 q = min(f, 1.0 - f);
			float b = step(length(q - vec2(0.08)), 0.03);
			c = mix(c, c * 1.6 + 0.05, b);
		}
		r = clamp(roughness_v + n - 0.07, 0.05, 1.0);
	}
	if (slats > 0.0) {
		float s = fract(UV.y * slats);
		c *= 0.78 + 0.22 * smoothstep(0.0, 0.5, s) - 0.25 * step(0.9, s);
	}
	vec3 em = vec3(0.0);
	if (glow_line > 0.0) {
		float g = 1.0 - smoothstep(0.0, 0.012, abs(UV.y - glow_line));
		em = glow.rgb * g * 2.0;
	}
	ALBEDO = clamp(c, 0.0, 1.0);
	METALLIC = metallic_v;
	ROUGHNESS = r;
	EMISSION = em;
}
