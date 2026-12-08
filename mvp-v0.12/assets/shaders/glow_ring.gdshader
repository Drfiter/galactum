shader_type spatial;
// Anillo luminoso en el suelo (selección, relación, destino).
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 color : source_color = vec4(0.25, 0.8, 1.0, 1.0);
uniform float dashes = 0.0;
uniform float speed = 0.6;
uniform float intensity = 1.0;
uniform float motion = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring = smoothstep(0.76, 0.82, r) * (1.0 - smoothstep(0.91, 0.98, r));
	float ring_inner = smoothstep(0.57, 0.60, r) * (1.0 - smoothstep(0.63, 0.66, r));
	float inner = (1.0 - smoothstep(0.0, 0.88, r)) * 0.08;
	float a = atan(p.y, p.x) / 6.2831 + 0.5;
	float phase = TIME * speed * motion;
	float d = dashes > 0.0 ? step(0.48, fract(a * dashes + phase)) : 1.0;
	float brackets = step(0.72, cos(a * 6.2831 * 4.0)) * ring_inner;
	float sweep = smoothstep(0.92, 1.0, cos((a + phase * 0.08) * 6.2831));
	float glow = ring * d * 1.45 + brackets * 1.25 + ring * sweep * 1.1 + inner;
	ALBEDO = color.rgb * glow * intensity;
	EMISSION = color.rgb * glow * 0.85 * intensity;
	ALPHA = clamp(glow * 1.25, 0.0, 1.0);
}
