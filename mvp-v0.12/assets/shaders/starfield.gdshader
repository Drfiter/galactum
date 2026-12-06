shader_type spatial;
// Fondo de estrellas y nebulosa para la vista lateral de la nave (procedural).
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 deep : source_color = vec4(0.012, 0.02, 0.06, 1.0);
uniform vec4 neb : source_color = vec4(0.16, 0.08, 0.32, 1.0);
uniform float speed = 0.004;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 uv = UV + vec2(TIME * speed, 0.0);
	float n = noise(uv * 3.0) * 0.6 + noise(uv * 7.0) * 0.4;
	vec3 c = mix(deep.rgb, neb.rgb, smoothstep(0.45, 0.95, n) * 0.6);
	for (int k = 0; k < 2; k++) {
		vec2 g = (uv + float(k) * 0.37) * (90.0 + float(k) * 70.0);
		vec2 id = floor(g);
		float h = hash(id);
		vec2 p = fract(g) - vec2(hash(id + 1.3), hash(id + 7.1));
		float star = step(0.93, h) * (1.0 - smoothstep(0.0, 0.06, length(p)));
		c += vec3(0.8, 0.88, 1.0) * star * (0.6 + 0.4 * sin(TIME * 2.0 + h * 50.0));
	}
	ALBEDO = c;
}
