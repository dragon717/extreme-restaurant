shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
#include "res://scripts/visuals/canyon_cloud_field.gdshaderinc"
#include "res://scripts/visuals/canyon_view_depth.gdshaderinc"

uniform sampler2D shore : filter_linear_mipmap, repeat_disable;
uniform sampler2D painted_river : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D mirror_image : source_color, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform mat4 mirror_projection;
uniform float mirror_strength;
uniform float air_time;
uniform float daylight = 1.;
uniform float night;
uniform float overcast;
uniform vec4 water_sky : source_color;
varying vec3 world_water;

void vertex() {
	world_water = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	float shore_mask = texture(shore, UV).r;
	if (shore_mask < .31) discard;
	float riverbed = canyon_view_point(SCREEN_UV, texture(scene_depth, SCREEN_UV).r, INV_PROJECTION_MATRIX).z;
	float water_depth = max(0., VERTEX.z - riverbed);
	// Feather the physical intersection against the underlying painted bank.
	float water_mix = smoothstep(.31,.81,shore_mask) * smoothstep(.014,.65,water_depth);
	vec2 p = world_water.xz;
	vec2 flow = vec2(sin(p.y * .73 + p.x * .10 - air_time * 2.7),
		cos(p.x * .63 - p.y * 1.23 + air_time * 1.7));
	vec2 detail = sin(vec2(p.x * 2.8 + p.y * 3.4, p.x * 1.16 - p.y * 4.7) + air_time * vec2(-4.2, 2.2));
	vec2 surface_slope = (flow * .68 + detail * .32) * (.10 + overcast * .09);
	vec3 surface_normal = normalize(vec3(surface_slope.x, 1., surface_slope.y));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(surface_normal, 0.)).xyz, water_mix));

	vec3 sky = water_sky.rgb;
	vec3 baked = texture(painted_river, UV + surface_slope * .008 * water_mix).rgb;
	baked *= mix(vec3(1.), vec3(.70,.78,.98), night);
	float facing = max(0., dot(NORMAL, VIEW));
	float fresnel = .17 + .60 * pow(1. - facing, 3.);
	if (mirror_strength > .001 && abs(world_water.y + 7.09) < .32) {
		vec4 clip = mirror_projection * vec4(world_water, 1.);
		vec2 uv = clip.xy / clip.w * .5 + .5 + surface_slope * .058;
		vec2 border = min(uv, 1. - uv);
		float valid = smoothstep(.0, .095, min(border.x, border.y)) * step(0., clip.w);
		vec4 reflection = texture(mirror_image, uv);
		// Premultiplied edge pixels retain the local sky contribution.
		sky = sky * (1. - reflection.a * valid * mirror_strength) + reflection.rgb * valid * mirror_strength;
	}
	float running_foam = smoothstep(.59,.93, flow.x * .5 + detail.y * .5);
	float foam = (1. - smoothstep(.53, .80, shore_mask)) * running_foam;
	float cloud_shade = 1. - smoothstep(-.25,.56,canyon_cloud(p,air_time)) * daylight * .22;
	ALBEDO = mix(baked * .48, mix(baked * .47, vec3(.032,.15,.18), .33), water_mix);
	vec3 blend_bank = baked * .595 * (1. - night * .21);
	vec3 moving_water = baked * mix(.30,.60,daylight) + sky * fresnel * .55
		+ vec3(.38,.62,.71) * foam * (.03 + .12 * daylight);
	EMISSION = mix(blend_bank, moving_water, water_mix) * cloud_shade;
	ROUGHNESS = mix(.39, .20 + overcast * .12, water_mix);
	METALLIC = .12 * water_mix;
	SPECULAR = mix(.12,.53,water_mix);
	ALPHA = water_mix;
}
