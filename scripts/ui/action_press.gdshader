shader_type canvas_item;
uniform vec4 gleam_tint : source_color;
uniform float progress = 0.;
void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float band = 1. - smoothstep(.015,.23,abs(UV.x + .12*(1.-UV.y) - mix(-.28,1.4,progress)));
	float rim = smoothstep(.48,.96,abs(UV.y*2.-1.));
	COLOR = vec4(gleam_tint.rgb,art.a * band * (.10+.45*rim) * (1.-smoothstep(.8,1.,progress)));
}
