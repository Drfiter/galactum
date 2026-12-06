shader_type spatial;
// Casco 3D de la Astronave en la vista lateral, cortado como una maqueta:
// se descarta todo lo que queda por delante del plano z = cut_z (mundo), para
// que las cubiertas se vean dentro de la nave. Usa las texturas PBR del .glb
// (color, normal, ORM y emisión). Las caras interiores se pintan como estructura
// oscura, así el corte se lee como un casco hueco.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_mul : source_color = vec4(1.0);
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform float emission_energy = 2.5;
uniform float cut_z = 0.0;
uniform vec3 inner_color : source_color = vec3(0.045, 0.05, 0.06);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.z > cut_z) {
		discard;
	}
	if (FRONT_FACING) {
		ALBEDO = texture(albedo_tex, UV).rgb * albedo_mul.rgb;
		if (has_normal) {
			NORMAL_MAP = texture(normal_tex, UV).rgb;
		}
		if (has_orm) {
			vec3 orm = texture(orm_tex, UV).rgb;
			AO = orm.r;
			AO_LIGHT_AFFECT = 0.4;
			ROUGHNESS = orm.g;
			METALLIC = orm.b;
		} else {
			ROUGHNESS = 0.5;
			METALLIC = 0.4;
		}
		EMISSION = texture(emission_tex, UV).rgb * emission_energy;
	} else {
		ALBEDO = inner_color;
		ROUGHNESS = 0.75;
		METALLIC = 0.3;
	}
}
