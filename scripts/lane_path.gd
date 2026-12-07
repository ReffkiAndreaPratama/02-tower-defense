class_name LanePath
extends RefCounted

## The enemy lane: grid waypoints, walkable cells and pixel-space helpers.
## Segments are strictly axis-aligned, so enemies walk clean right angles.

const TILE := 48
const COLS := 20
const ROWS := 13
const MAP_X := 0
const MAP_Y := 64

## [col, row] pairs. The lane enters off-grid on the left and leaves on the right.
const WAYPOINT_GRID := [
	[-1, 6], [4, 6], [4, 2], [9, 2], [9, 10], [14, 10], [14, 4], [19, 4], [20, 4],
]


static func waypoints() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pair in WAYPOINT_GRID:
		out.append(Vector2i(int(pair[0]), int(pair[1])))
	return out


static func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(
		MAP_X + (cell.x + 0.5) * TILE,
		MAP_Y + (cell.y + 0.5) * TILE
	)


static func point_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(
		int(floor((p.x - MAP_X) / TILE)),
		int(floor((p.y - MAP_Y) / TILE))
	)


static func in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < COLS and cell.y < ROWS


## Every grid cell the lane runs through, in order, without duplicates.
static func lane_cells() -> Array[Vector2i]:
	var wp := waypoints()
	var seen := {}
	var out: Array[Vector2i] = []
	for i in wp.size() - 1:
		var a: Vector2i = wp[i]
		var b: Vector2i = wp[i + 1]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var cur := a
		while cur != b:
			if in_grid(cur) and not seen.has(cur):
				seen[cur] = true
				out.append(cur)
			cur += step
		if in_grid(b) and not seen.has(b):
			seen[b] = true
			out.append(b)
	return out


static func is_lane_cell(cell: Vector2i) -> bool:
	return lane_cells().has(cell)


## Total length of the lane in pixels (used to rank "who is furthest along").
static func segment_lengths() -> Array[float]:
	var wp := waypoints()
	var out: Array[float] = []
	for i in wp.size() - 1:
		out.append(cell_center(wp[i]).distance_to(cell_center(wp[i + 1])))
	return out
