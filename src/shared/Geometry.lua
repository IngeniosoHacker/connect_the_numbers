--!strict
-- Geometría 2D en coordenadas del tablero (0..1). Un punto es { x, y }.

export type Point = { number }

local Geometry = {}

function Geometry.distPointSeg(px: number, py: number, ax: number, ay: number, bx: number, by: number): number
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	local t = 0
	if len2 > 0 then
		t = math.clamp(((px - ax) * dx + (py - ay) * dy) / len2, 0, 1)
	end
	local cx, cy = ax + t * dx, ay + t * dy
	return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

local function cross(ax: number, ay: number, bx: number, by: number, cx: number, cy: number): number
	return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

function Geometry.segsIntersect(a: Point, b: Point, c: Point, d: Point): boolean
	local d1 = cross(c[1], c[2], d[1], d[2], a[1], a[2])
	local d2 = cross(c[1], c[2], d[1], d[2], b[1], b[2])
	local d3 = cross(a[1], a[2], b[1], b[2], c[1], c[2])
	local d4 = cross(a[1], a[2], b[1], b[2], d[1], d[2])
	return ((d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)) and ((d3 > 0 and d4 < 0) or (d3 < 0 and d4 > 0))
end

-- Distancia mínima entre los segmentos AB y CD
function Geometry.segDist(a: Point, b: Point, c: Point, d: Point): number
	if Geometry.segsIntersect(a, b, c, d) then
		return 0
	end
	return math.min(
		Geometry.distPointSeg(a[1], a[2], c[1], c[2], d[1], d[2]),
		Geometry.distPointSeg(b[1], b[2], c[1], c[2], d[1], d[2]),
		Geometry.distPointSeg(c[1], c[2], a[1], a[2], b[1], b[2]),
		Geometry.distPointSeg(d[1], d[2], a[1], a[2], b[1], b[2])
	)
end

function Geometry.dist(a: Point, b: Point): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
end

return Geometry
