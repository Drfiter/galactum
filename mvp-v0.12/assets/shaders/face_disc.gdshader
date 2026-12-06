shader_type spatial;
// Cara del tripulante: un disco que muestra la zona de la cara de su retrato,
// recortada en círculo y con aro del color de su traje.
render_mode unshaded, cull_back;

uniform sampler2D portrait : source_color, filter_linear_mipmap;
uniform vec2 center = vec2(0.512, 0.4375);
uniform float radius = 0.22;
uniform vec4 ring : source_color = vec4(0.4, 0.8, 1.0, 1.0);

void fragment() {
	vec2 d = UV - 0.5;
	float l = length(d) * 2.0;
	if (l > 1.0) {
		discard;
	}
	vec3 col = texture(portrait, center + d * 2.0 * radius).rgb;
	ALBEDO = mix(col, ring.rgb, step(0.86, l));
}
