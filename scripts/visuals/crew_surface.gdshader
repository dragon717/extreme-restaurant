shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
#include "res://scripts/visuals/crew_surface.gdshaderinc"
uniform bool mirrored = false;
#include "res://scripts/visuals/portrait_depth.gdshaderinc"
void vertex() {
	POSITION = upright_clip(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, INV_VIEW_MATRIX);
}
void fragment() {
	vec4 shaded=outlined_paint(UV)*COLOR;
	ALBEDO=shaded.rgb;
	ALPHA=shaded.a;
	ALPHA_SCISSOR_THRESHOLD=.31;
	ALPHA_ANTIALIASING_EDGE=.20;
	ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(paint,0));
	NORMAL_MAP=portrait_normal(UV,mirrored);
	NORMAL_MAP_DEPTH=.92;
	float trim=metal_trim(shaded.rgb);
	ROUGHNESS=mix(.87,.47,trim);
	METALLIC=trim*.42;
	SPECULAR=.27;
}
