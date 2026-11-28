uniform vec4 region;
uniform vec2 extent;
uniform vec2 sole;
uniform vec2 pivot;
uniform vec3 planted_shift;
uniform bool flipped;
uniform float seat_height;
uniform vec3 seat_direction;
uniform float opacity = 1.;
#include "res://scripts/visuals/portrait_depth.gdshaderinc"
void vertex() {
	float foot = flipped ? 1.-sole.x : sole.x;
	// The torso follows the path. The loaded leg stays on its previous contact
	// point until weight transfers; the other leg is free to take the next step.
	float leg = smoothstep(sole.y-.35,sole.y-.035,UV.y)*(1.-smoothstep(.105,.33,abs(UV.x-foot)));
	float root_x = flipped ? 1.-pivot.x : pivot.x;
	VERTEX = vec3((UV.x-root_x)*extent.x,(pivot.y-UV.y)*extent.y,0.)+leg*planted_shift;
	if (seat_height > 0.) {
		float hips = max(.12, extent.y * .41);
		float blend = smoothstep(0., hips, VERTEX.y);
		VERTEX.y -= (hips - seat_height) * blend;
		VERTEX += seat_direction * (1. - blend);
	}
	POSITION = upright_clip(VERTEX, MODELVIEW_MATRIX, PROJECTION_MATRIX, INV_VIEW_MATRIX);
	NORMAL = vec3(0.,0.,1.);
	TANGENT = vec3(1.,0.,0.);
	BINORMAL = vec3(0.,1.,0.);
}
