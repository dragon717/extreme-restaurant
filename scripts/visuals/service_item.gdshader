shader_type spatial;
render_mode unshaded, cull_disabled, alpha_to_coverage;
uniform sampler2D item : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 bounds = vec4(0.,0.,1.,1.);

void fragment() {
	vec4 art = texture(item, UV);
	vec2 texel = 1. / vec2(textureSize(item,0));
	vec2 lo = bounds.xy + texel * .5;
	vec2 hi = bounds.xy + bounds.zw - texel * .5;
	vec2 dx = dFdx(UV) * 1.5;
	vec2 dy = dFdy(UV) * 1.5;
	float rim = max(max(texture(item,clamp(UV+dx,lo,hi)).a,texture(item,clamp(UV-dx,lo,hi)).a),
		max(texture(item,clamp(UV+dy,lo,hi)).a,texture(item,clamp(UV-dy,lo,hi)).a));
	ALBEDO = mix(vec3(.074,.056,.041), art.rgb, smoothstep(.18,.58,art.a));
	ALPHA = max(art.a, rim * .85);
	ALPHA_SCISSOR_THRESHOLD = .24;
	ALPHA_ANTIALIASING_EDGE = .16;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(item,0));
}
