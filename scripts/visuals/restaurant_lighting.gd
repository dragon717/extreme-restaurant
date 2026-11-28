extends RefCounted

# One clock drives the street, interior and character lighting. Colors are specified
# in display space to match the game's painted materials in the Compatibility renderer.
const HOURS = [0.0, 4.8, 6.4, 8.0, 9.0, 12.5, 16.5, 18.5, 21.0, 24.0]
const WASH = [Color("1e2b50", .63), Color("2c3962", .57), Color("a5738f", .34),
	Color("f5d5c0", .08), Color("dceaf1", .035), Color("edf4fb", .02), Color("efd4bb", .055),
	Color("d88991", .20), Color("243856", .53), Color("1e2b50", .63)]
const KEY = [Color("a1b8e3"), Color("a5b4dc"), Color("e5a78d"), Color("ffe1c6"),
	Color("fff1e4"), Color("fffaf3"), Color("ffe6c9"), Color("ffb487"), Color("b5c9f3"), Color("a1b8e3")]

static func sample(hour: float, colors: Array) -> Color:
	for i in range(1, HOURS.size()):
		if hour <= HOURS[i]:
			return colors[i - 1].lerp(colors[i], smoothstep(HOURS[i - 1], HOURS[i], hour))
	return colors.back()

static func lamplight(hour: float) -> float:
	if hour < 9.0: return 1.0 - smoothstep(5.25, 8.55, hour)
	return smoothstep(15.75, 20.5, hour)

static func sun_direction(hour: float) -> Vector3:
	# The restaurant's eastern ridge is +X. The moon lights the same arc after dusk.
	var day := hour >= 6.0 and hour < 18.0
	var phase := fposmod(hour - (6.0 if day else 18.0), 24.0) * PI / 12.0
	if day: return Vector3(cos(phase), .26 + .97 * sin(phase), -.46).normalized()
	return Vector3(-cos(phase), .26 + .48 * sin(phase), -.46 - sin(phase)).normalized()

static func cast_direction(hour: float) -> Vector2:
	var sun := sun_direction(hour)
	return -Vector2(sun.x, sun.z) / maxf(.55, sun.y)

static func radial_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, .22, .55, .82, 1])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,.89), Color(1,1,1,.43), Color(1,1,1,.095), Color(1,1,1,0)])
	var texture := GradientTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5, .5)
	texture.fill_to = Vector2(1, .5)
	texture.gradient = gradient
	return texture

static func moon_light(day: int) -> float:
	return .5-.5*cos(TAU*fposmod(float(day-1),29.53)/29.53)
