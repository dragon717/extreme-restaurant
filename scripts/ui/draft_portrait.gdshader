shader_type canvas_item;
uniform vec2 panel_size = vec2(1.);
uniform bool figure_mode = false;
varying vec2 panel_uv;
void vertex() { panel_uv = VERTEX / max(vec2(1.),panel_size); }
void fragment() {
	vec4 paint = texture(TEXTURE,UV);
	float side = 1.-smoothstep(.83,1.,panel_uv.x);
	float foot = 1.-smoothstep(.52,1.,panel_uv.y);
	float shade = mix(1.,.55,smoothstep(.46,.86,panel_uv.y));
	COLOR = figure_mode ? paint*COLOR : vec4(paint.rgb*shade, paint.a*side*foot*COLOR.a);
}
