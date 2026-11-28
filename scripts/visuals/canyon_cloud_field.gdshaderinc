// Shared by the overhead cloud volume and the world-space cloud shadow.
float canyon_cloud(vec2 point, float time) {
	vec2 p = point * .047 + time * vec2(-.022, .013);
	return .55 * sin(dot(p, vec2(.78, .66))) + .3 * cos(dot(p, vec2(1.24, -.9)))
		+ .15 * sin(dot(p, vec2(-1.8, 1.04)));
}
