## Arc-length route in the local XZ plane of the baked 53394525 street mesh.
extends RefCounted

const WEST := -101.0
const EAST := 245.45
const NORTH := -16.25
const SOUTH := -177.10
const HEIGHT := 0.12
const RADIUS := 8.7
const LONG := EAST - WEST - 2.0 * RADIUS
const SHORT := NORTH - SOUTH - 2.0 * RADIUS
const TURN := PI * 0.5 * RADIUS
const HALF := LONG + SHORT + 2.0 * TURN
const LAP := 2.0 * HALF
const START := 170.0 - WEST - RADIUS

# Raised crossings cover gaps in the source pavement, in order of travel.
const CROSSINGS := [
	Rect2(243.75, -76.9, 3.4, 8.6),
	Rect2(243.75, -134.0, 3.4, 8.8),
	Rect2(125.0, -178.8, 18.7, 3.4),
	Rect2(114.0, -178.8, 6.5, 3.4),
]

static func position_at(metres: float) -> Vector3:
	# The opposite two straights are a half-turn about the block center.
	var d := fposmod(metres, LAP)
	var opposite := d >= HALF
	if opposite:
		d -= HALF
	var x := WEST + RADIUS
	var z := NORTH
	if d < LONG:
		x += d
	elif d < LONG + TURN:
		var angle := (d - LONG) / RADIUS
		x = EAST - RADIUS + RADIUS * sin(angle)
		z = NORTH - RADIUS + RADIUS * cos(angle)
	elif d < LONG + TURN + SHORT:
		x = EAST
		z = NORTH - RADIUS - (d - LONG - TURN)
	else:
		var angle := (d - LONG - TURN - SHORT) / RADIUS
		x = EAST - RADIUS + RADIUS * cos(angle)
		z = SOUTH + RADIUS - RADIUS * sin(angle)
	if opposite:
		x = WEST + EAST - x
		z = NORTH + SOUTH - z
	return Vector3(x, HEIGHT, z)
