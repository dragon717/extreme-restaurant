vec3 canyon_view_point(vec2 uv, float depth, mat4 inv_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2. - 1.;
#else
	vec3 ndc = vec3(uv * 2. - 1., depth);
#endif
	vec4 point = inv_projection * vec4(ndc, 1.);
	return point.xyz / point.w;
}
