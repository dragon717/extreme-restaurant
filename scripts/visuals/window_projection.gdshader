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
	vec2 grid=p*vec2(3.,4.);
	vec2 footprint=max(fwidth(grid),vec2(.001));
	vec2 pane=fract(grid);
	vec2 edge=min(pane,1.-pane);
	vec2 bars=smoothstep(vec2(.025)-footprint*.5,vec2(.14)+footprint*.5,edge);
	float lead=bars.x*bars.y;
	float soft=smoothstep(0.,.13,p.x)*smoothstep(0.,.13,1.-p.x)*smoothstep(0.,.13,p.y)*smoothstep(0.,.20,1.-p.y);
	float diamond_dist=abs(pane.x-.5)+abs(pane.y-.5);
	float diamond_aa=.5*(footprint.x+footprint.y);
	float diamond=smoothstep(.38-diamond_aa,.48+diamond_aa,diamond_dist);
	vec3 amber=vec3(.99,.67,.26),teal=vec3(.42,.78,.78),rose=vec3(.79,.46,.53);
	vec3 glass=mix(mix(amber,teal,step(.5,fract(floor(grid.x)*.5+floor(grid.y)*.25))),rose,.38*diamond);
	glass=mix(glass,(amber+teal)*.5,smoothstep(.18,1.,max(footprint.x,footprint.y)));
	ALBEDO=mix(vec3(.19,.16,.18),glass,lead);
	ALPHA=soft*strength*mix(.50,.76,lead);
	if (enhanced_lighting) {
		float halo = smoothstep(0., .24, p.x) * smoothstep(0., .24, 1.-p.x)
			* smoothstep(0., .24, p.y) * smoothstep(0., .28, 1.-p.y);
		ALBEDO = mix(amber * .49, glass * 1.24, lead);
		ALPHA = clamp(strength * (soft * mix(.31, .96, lead) + .17 * halo), 0., .88);
	}
}
