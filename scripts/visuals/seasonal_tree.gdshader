shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D bark_and_needles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 season_weights = vec3(0.);
uniform vec3 dusk_tint : source_color = vec3(1.);

void fragment() {
	vec4 art = texture(bark_and_needles, UV);
	vec3 color = art.rgb;
	float brightness = dot(color, vec3(.25,.63,.12));
	float crown = 1. - smoothstep(.72,.87,UV.y);
	float pigment = smoothstep(.92,1.08, (color.g + .014) / (color.r + .012));
	float needles = crown * mix(.22,1.,pigment);
	vec3 spring = color * vec3(1.02,1.14,.77);
	vec3 summer = color * vec3(.90,.98,.94);
	vec3 autumn = vec3(1.24,.69,.27) * (brightness*.92 + .09);
	color = mix(mix(spring,summer,season_weights.x), autumn, needles * season_weights.y * .90);

	if (season_weights.z > .001) {
		// The original highlights pick out the tops of individual boughs.
		// Snow builds there while shadows, trunk and the gaps retain their shape.
		float dusting = smoothstep(.18,.42,brightness) * needles;
		vec3 snow = mix(vec3(.53,.68,.77),vec3(.88,.94,.98),smoothstep(.23,.62,brightness));
		color = mix(art.rgb * vec3(.84,.97,1.03),snow,dusting * .90 * season_weights.z);
	}
	ALBEDO = color * dusk_tint;
	ALPHA = art.a;
	ALPHA_SCISSOR_THRESHOLD = .48;
	ALPHA_ANTIALIASING_EDGE = .28;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(bark_and_needles,0));
}
