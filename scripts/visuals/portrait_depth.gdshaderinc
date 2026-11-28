// A camera-facing painting keeps its apparent proportions. Depth along the
// viewing ray follows a vertical body rooted at the feet, even under a high camera.
vec4 upright_clip(vec3 local, mat4 modelview, mat4 projection, mat4 camera_world) {
	vec4 eye = modelview * vec4(local, 1.0);
	vec4 original = projection * eye;
	eye.z += local.y * clamp(camera_world[2].y / max(camera_world[1].y, .15), -.8, 1.8);
	vec4 corrected = projection * eye;
	corrected.xy = original.xy * corrected.w / max(original.w, .001);
	return corrected;
}
