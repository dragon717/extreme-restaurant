shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/visuals/canyon_cloud_field.gdshaderinc"
uniform sampler2D painted : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D orm : filter_linear_mipmap, repeat_disable;
uniform sampler2D ground_detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool landscape = false;
uniform vec3 season_weights = vec3(0.0);
uniform float skylight : hint_range(0.0,1.0) = 0.78;
uniform float dusk = 0.;
uniform float night_sky = 0.;
uniform float moon_phase = 0.;
uniform bool enhanced_lighting = false;
uniform float clear_light = 0.;
uniform float air_time = 0.;
varying vec2 world_ground;

void vertex() {
	world_ground = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
}

void fragment(){
	vec2 uv=UV;
	vec3 art=texture(painted,uv).rgb;
	float wet=0.0;
	if (landscape) {
		wet=smoothstep(.042,.125,art.b-art.r)*smoothstep(.025,.12,art.g-art.r);
		uv += wet*vec2(sin(uv.y*137.0+TIME*.81),cos(uv.x*95.0+TIME*.63))*.00055;
		art=texture(painted,uv).rgb;
		float close_detail = 1.0-smoothstep(.28,.8,length(fwidth(UV)*vec2(1585.,992.)));
		float moss=smoothstep(.0,.13,art.g-art.b)*(1.0-wet);
		vec3 fine=texture(ground_detail,uv*vec2(39.,24.)).rgb;
		art=mix(art,art*(.55+fine*2.3),close_detail*moss*.68);
	}
	float lightness=dot(art,vec3(.30,.55,.15));
	if (landscape) {
		float green=smoothstep(-.015,.095,art.g-art.b)*smoothstep(-.14,.01,art.g-art.r)*(1.-wet);
		art=mix(art,art*vec3(.86,1.12,.87),green*season_weights.x);
		art=mix(art,vec3(1.43,.84,.35)*lightness,green*season_weights.y*.85);
		float snow=smoothstep(.018,.32,lightness)*(.48+.52*green)*(1.-wet);
		art=mix(art,vec3(.65,.75,.78)*(.44+lightness*.58),snow*season_weights.z);
		art=mix(art,art*vec3(.74,.93,1.16),wet*season_weights.z*.65);
	} else {
		float ridge=smoothstep(.09,.37,lightness)*smoothstep(-.02,.16,art.r-art.b);
		art=mix(art,vec3(.72,.77,.81)*(.44+lightness*.50),ridge*season_weights.z*.57);
	}
	vec3 packed=texture(orm,uv).rgb;
	art *= mix(vec3(1.),vec3(.70,.78,.98),dusk);
	ALBEDO=art*.48;
	SPECULAR=.12;
	EMISSION=art*(skylight-.185)*(1.-dusk*.21);
	if(landscape && night_sky>.01 && wet>.01){
		vec2 grid=uv*vec2(187.,127.);
		float seed=fract(sin(dot(floor(grid),vec2(31.7,17.1)))*17319.);
		float star=(1.-smoothstep(.013,.095,length(fract(grid)-.5)))*step(.969,seed);
		vec2 moon=(uv-vec2(.536,.472))*vec2(78.,47.);
		moon.x+=.042*sin(TIME*1.3+moon.y*24.);
		float disc=1.-smoothstep(.89,1.,length(moon));
		vec3 normal=vec3(moon,sqrt(max(0.,1.-dot(moon,moon))));
		vec3 light=vec3(sin(moon_phase*6.28318),0.,-cos(moon_phase*6.28318));
		float crescent=disc*smoothstep(-.09,.12,dot(normal,light));
		EMISSION+=vec3(.70,.81,1.)*wet*night_sky*(star*(.32+.17*sin(TIME+seed*86.))+crescent*.42);
	}
	ROUGHNESS=mix(packed.g,.39,wet);
	METALLIC=packed.b;
	NORMAL_MAP=texture(relief,uv).rgb;
	NORMAL_MAP_DEPTH=.44;
	if (enhanced_lighting) {
		// Wide, moving cloud shadows share world coordinates across bridges,
		// slopes and buildings. World-space movement stays independent of camera zoom.
		float cloud = canyon_cloud(world_ground, air_time);
		float shade = 1. - .25 * smoothstep(-.25, .56, cloud) * clear_light;
		ALBEDO *= shade;
		EMISSION *= shade;
	}
}
