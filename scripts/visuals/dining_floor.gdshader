shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dark_fibre : source_color = vec4(.48,.445,.38,1.);
uniform vec4 pale_fibre : source_color = vec4(.86,.82,.72,1.);
void fragment() {
	vec3 paint = texture(grain, UV).rgb;
	float tone = dot(paint, vec3(.30,.59,.11));
	if (!OUTPUT_IS_SRGB) tone = pow(max(tone, .001), .4545);
	float ring = smoothstep(.10,.68,tone);
	ALBEDO = mix(dark_fibre.rgb, pale_fibre.rgb, ring) * COLOR.r;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = .38;
	ROUGHNESS = mix(.84,.71,ring);
	SPECULAR = .27;
}
