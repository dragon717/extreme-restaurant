// The sampled normals include the rounded form of the silhouette and small
// painted folds. Mirroring the art reverses the tangent-X component as well.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec2 atlas_grid = vec2(4.,4.);
uniform float armour = 0.0;
vec3 portrait_normal(vec2 at,bool mirrored) {
	vec2 xy = texture(relief,at).rg*2.-1.;
	vec3 normal = vec3(xy,sqrt(max(0.,1.-dot(xy,xy))));
	if(mirrored) normal.x = -normal.x;
	normal.y += .24*max(0.,normal.z);
	return normalize(normal)*.5+.5;
}
float metal_trim(vec3 color) {
	float spread = max(max(color.r,color.g),color.b)-min(min(color.r,color.g),color.b);
	return armour*(1.-smoothstep(.05,.22,spread))*smoothstep(.12,.45,dot(color,vec3(.27,.58,.15)));
}

// Stroke width is measured in display pixels. Clamp every lookup to its atlas
// cell so a neighbour's weapon or silhouette cannot leak across frames.
vec4 outlined_paint(vec2 at) {
	vec4 fill = texture(paint,at);
	vec2 dx = dFdx(at), dy = dFdy(at);
	vec2 pixels = vec2(textureSize(paint,0));
	float stride = max(length(dx*pixels),length(dy*pixels));
	float width = mix(2.1,1.35,smoothstep(1.,5.,stride));
	if(fill.a>.96) return fill;
	vec2 grid = atlas_grid;
	vec2 a = floor(at*grid)/grid + .5/pixels;
	vec2 b = a + 1./grid - 1./pixels;
	float edge=0.;
	for(int k=0;k<8;k++){
		float angle=float(k)*.78539816;
		vec2 delta=(cos(angle)*dx+sin(angle)*dy)*width;
		edge=max(edge,textureGrad(paint,clamp(at+delta,a,b),dx,dy).a);
	}
	float line=edge*(1.-fill.a);
	float alpha=fill.a+line;
	vec3 ink=vec3(.075,.083,.093);
	return vec4(mix(ink,fill.rgb,fill.a/max(.0001,alpha)),alpha);
}
