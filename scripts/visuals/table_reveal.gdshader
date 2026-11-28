shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, cull_back;

uniform sampler2D grain : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	if (depth <= FRAGCOORD.z + .00002) discard;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth), 1.0);
	float height = (INV_VIEW_MATRIX * vec4(hit.xyz / hit.w, 1.0)).y;
	// Only high architectural occluders reveal the hidden piece. The ordinary
	// depth test still orders chairs, diners, tabletops and the service staff.
	if (height < 2.15) discard;
	float slope = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float edge = 1.0 - smoothstep(.08, .55, slope);
	vec3 finish = texture(grain,UV).rgb * pigment.rgb;
	ALBEDO = mix(finish * (.60+.40*slope), vec3(.96,.82,.51), edge*.48);
	ALPHA = .83 + .12 * edge;
}
