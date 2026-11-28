shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "res://scripts/visuals/canyon_cloud_field.gdshaderinc"
#include "res://scripts/visuals/canyon_view_depth.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float air_time;
uniform float cloud_amount;
uniform int cloud_samples = 5;
uniform float mist_amount;
uniform float overcast;
uniform float dust_amount;
uniform vec4 cloud_color : source_color = vec4(.9,.94,1.,1.);
uniform vec4 mist_color : source_color = vec4(.57,.72,.80,1.);
uniform vec4 dust_color : source_color = vec4(.73,.50,.25,1.);
uniform vec4 shelter[8];
uniform int shelter_count;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1., 1.);
}

vec3 world_point(vec2 uv, float depth, mat4 inv_projection, mat4 inv_view) {
	return (inv_view * vec4(canyon_view_point(uv, depth, inv_projection), 1.)).xyz;
}

vec2 height_interval(vec3 origin, vec3 ray, float length_to_surface, vec2 height) {
	float vertical = abs(ray.y) > .0001 ? ray.y : .0001;
	vec2 times = (height - origin.y) / vertical;
	return vec2(max(0., min(times.x,times.y)), min(length_to_surface, max(times.x,times.y)));
}

float outside_wall(vec2 p) {
	float outside = 1.;
	for (int i = 0; i < shelter_count; i++) {
		vec4 room = shelter[i];
		vec2 delta = max(room.xy - p, p - room.zw);
		outside *= smoothstep(-.1, .95, max(delta.x,delta.y));
	}
	return outside;
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec3 start = world_point(SCREEN_UV, 1., INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 end = world_point(SCREEN_UV, depth, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float distance_to_surface = max(.001, length(end - start));
	vec3 ray = (end - start) / distance_to_surface;
	float cloud_alpha = 0.;
	float mist_alpha = 0.;
	vec2 cloud = height_interval(start, ray, distance_to_surface, vec2(21., 37.));
	if (cloud_amount > .01 && cloud.y > cloud.x) {
		float step_size = min(cloud.y - cloud.x, 54.) / float(cloud_samples);
		float density = 0.;
		for (int i = 0; i < cloud_samples; i++) {
			vec3 p = start + ray * (cloud.x + (float(i) + .5) * step_size);
			float vertical = max(0., 1. - abs((p.y - 28.) / 9.));
			float body = canyon_cloud(p.xz + p.y * vec2(.62,.34), air_time)
				+ .18 * sin(dot(p, vec3(.19,.37,-.14)) + air_time * .18);
			float by_ridge = mix(.36, 1., smoothstep(16., 72., length(p.xz - vec2(6.,16.))));
			density += smoothstep(.14 - overcast * .31, .84, body) * vertical * by_ridge;
		}
		cloud_alpha = min(.52, 1. - exp(-density * step_size * .080 * cloud_amount));
	}
	vec2 mist = height_interval(start, ray, distance_to_surface, vec2(-6.9, 4.2));
	if ((mist_amount + dust_amount) > .01 && mist.y > mist.x) {
		float step_size = min(mist.y - mist.x, 36.) / 3.;
		float density = 0.;
		for (int i = 0; i < 3; i++) {
			vec3 p = start + ray * (mist.x + (float(i) + .5) * step_size);
			float channel = 64. + max(0., p.z - 35.) * .90;
			float river = 1. - smoothstep(12., 26., abs(p.x - channel));
			float court = 1. - smoothstep(8., 34., length(p.xz - vec2(3.,15.)));
			float vertical = 1. - smoothstep(-5.0, 4.2, p.y);
			float veil = mist_amount * max(river, .60 * court) * (.45 + .28 * canyon_cloud(p.xz, air_time * .48));
			float dust = dust_amount * (.66 + .24 * sin(dot(p.xz, vec2(.43,-.19)) - air_time * 1.8));
			density += (veil + dust) * vertical * outside_wall(p.xz);
		}
		mist_alpha = min(.48, 1. - exp(-density * step_size * .18));
	}
	float alpha = cloud_alpha + mist_alpha * (1. - cloud_alpha);
	vec3 ground_color = mix(mist_color.rgb, dust_color.rgb, min(1.,dust_amount * 1.45));
	ALBEDO = (cloud_color.rgb * cloud_alpha + ground_color * mist_alpha * (1. - cloud_alpha)) / max(.0001, alpha);
	ALPHA = alpha;
}
