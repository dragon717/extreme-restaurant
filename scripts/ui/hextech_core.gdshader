shader_type canvas_item;
render_mode unshaded;
uniform float lid_phase : hint_range(0.,3.) = 0.;
uniform float charged : hint_range(0.,1.) = 0.;
uniform vec4 core_color : source_color = vec4(.48,.88,1.,1.);
uniform bool prismatic = false;
vec4 cell(sampler2D sheet,float frame,vec2 uv){
	vec2 tile = clamp(uv,vec2(.002),vec2(.998));
	return texture(sheet,vec2((tile.x+frame)*.25,tile.y));
}
void fragment(){
	float phase=clamp(lid_phase,0.,3.);
	float frame=floor(phase);
	vec4 art=mix(cell(TEXTURE,frame,UV),cell(TEXTURE,min(3.,frame+1.),UV),smoothstep(.12,.86,fract(phase)));
	float crystal=smoothstep(.025,.25,min(art.g,art.b)-art.r);
	vec3 hue=core_color.rgb;
	if(prismatic) hue=.69+.31*cos(6.28318*(UV.x+UV.y*.46+vec3(0.,.33,.66)+TIME*.32));
	float energy=max(art.g,art.b);
	vec3 light=mix(hue*.45, hue*1.3, energy)+vec3(pow(energy,7.)*.28);
	art.rgb=mix(art.rgb,light,charged*crystal);
	COLOR=art;
}
