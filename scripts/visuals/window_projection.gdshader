shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float strength = 0.;
uniform float travel = 0.;
uniform float stretch = 1.;
uniform bool enhanced_lighting = false;
void vertex(){
	VERTEX.x += travel*(UV.y-.5)*1.3;
	VERTEX.z *= stretch;
}
void fragment(){
	vec2 p=UV;
	vec2 pane=fract(p*vec2(3.,4.));
	vec2 edge=min(pane,1.-pane);
	float lead=smoothstep(.025,.14,min(edge.x,edge.y));
	float soft=smoothstep(0.,.13,p.x)*smoothstep(0.,.13,1.-p.x)*smoothstep(0.,.13,p.y)*smoothstep(0.,.20,1.-p.y);
	float diamond=smoothstep(.38,.48,abs(pane.x-.5)+abs(pane.y-.5));
	vec3 amber=vec3(.99,.67,.26),teal=vec3(.42,.78,.78),rose=vec3(.79,.46,.53);
	vec3 glass=mix(mix(amber,teal,step(.5,fract(floor(p.x*3.)*.5+floor(p.y*4.)*.25))),rose,.38*diamond);
	ALBEDO=mix(vec3(.19,.16,.18),glass,lead);
	ALPHA=soft*strength*mix(.50,.76,lead);
	if (enhanced_lighting) {
		float halo = smoothstep(0., .24, p.x) * smoothstep(0., .24, 1.-p.x)
			* smoothstep(0., .24, p.y) * smoothstep(0., .28, 1.-p.y);
		ALBEDO = mix(amber * .49, glass * 1.24, lead);
		ALPHA = clamp(strength * (soft * mix(.31, .96, lead) + .17 * halo), 0., .88);
	}
}
