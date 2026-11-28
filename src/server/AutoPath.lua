--[[
	AUTO-LÍNEA: busca un camino libre entre dos números con A* sobre una cuadrícula,
	lo suaviza y devuelve una lista de puntos {x, y} (coordenadas 0..1).

	board = {
		segments = { { a = {x,y}, b = {x,y}, w = grosor } },
		dots = { { x, y } ... },
		R = radio de los números,
	}
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Geometry = require(Shared.Geometry)

local AutoPath = {}

local N = 100           -- resolución de la cuadrícula
local PLAN_MARGIN = 0.01 -- holgura extra al planificar (mayor que medio paso diagonal)
local CHECK_MARGIN = 0.002
local LOOKAHEAD = 40
local STEP = 0.01       -- distancia entre puntos al animar

local DIRS = {
	{ 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
	{ 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 },
}

local function buildBlocked(board, w, startDot, targetDot)
	local blocked = table.create(N * N, false)
	local function center(i)
		return (i + 0.5) / N
	end

	local edge = w / 2 + PLAN_MARGIN
	for iy = 0, N - 1 do
		local py = center(iy)
		for ix = 0, N - 1 do
			local px = center(ix)
			if px < edge or px > 1 - edge or py < edge or py > 1 - edge then
				blocked[iy * N + ix + 1] = true
			end
		end
	end

	local function markWhere(minx, miny, maxx, maxy, test)
		local x0 = math.max(0, math.floor(minx * N))
		local x1 = math.min(N - 1, math.floor(maxx * N))
		local y0 = math.max(0, math.floor(miny * N))
		local y1 = math.min(N - 1, math.floor(maxy * N))
		for iy = y0, y1 do
			local py = center(iy)
			for ix = x0, x1 do
				local idx = iy * N + ix + 1
				if not blocked[idx] and test(center(ix), py) then
					blocked[idx] = true
				end
			end
		end
	end

	for _, s in ipairs(board.segments) do
		local c = (w + s.w) / 2 + PLAN_MARGIN
		local a, b = s.a, s.b
		markWhere(
			math.min(a[1], b[1]) - c, math.min(a[2], b[2]) - c,
			math.max(a[1], b[1]) + c, math.max(a[2], b[2]) + c,
			function(px, py)
				return Geometry.distPointSeg(px, py, a[1], a[2], b[1], b[2]) < c
			end
		)
	end

	for _, d in ipairs(board.dots) do
		if d ~= startDot and d ~= targetDot then
			local c = board.R + w / 2 + PLAN_MARGIN
			markWhere(d.x - c, d.y - c, d.x + c, d.y + c, function(px, py)
				return (px - d.x) ^ 2 + (py - d.y) ^ 2 < c * c
			end)
		end
	end

	-- El interior de los números de salida y llegada siempre es transitable
	for _, d in ipairs({ startDot, targetDot }) do
		local c = board.R
		local x0, x1 = math.floor((d.x - c) * N), math.floor((d.x + c) * N)
		local y0, y1 = math.floor((d.y - c) * N), math.floor((d.y + c) * N)
		for iy = math.max(0, y0), math.min(N - 1, y1) do
			for ix = math.max(0, x0), math.min(N - 1, x1) do
				if (center(ix) - d.x) ^ 2 + (center(iy) - d.y) ^ 2 < c * c then
					blocked[iy * N + ix + 1] = false
				end
			end
		end
	end
	return blocked
end

-- Montículo binario mínimo
local function heapPush(keys, prio, k, p)
	table.insert(keys, k)
	table.insert(prio, p)
	local i = #keys
	while i > 1 do
		local parent = i // 2
		if prio[parent] <= prio[i] then
			break
		end
		keys[parent], keys[i] = keys[i], keys[parent]
		prio[parent], prio[i] = prio[i], prio[parent]
		i = parent
	end
end

local function heapPop(keys, prio)
	local top = keys[1]
	local n = #keys
	keys[1], prio[1] = keys[n], prio[n]
	keys[n], prio[n] = nil, nil
	n -= 1
	local i = 1
	while true do
		local l, r = i * 2, i * 2 + 1
		local m = i
		if l <= n and prio[l] < prio[m] then
			m = l
		end
		if r <= n and prio[r] < prio[m] then
			m = r
		end
		if m == i then
			break
		end
		keys[m], keys[i] = keys[i], keys[m]
		prio[m], prio[i] = prio[i], prio[m]
		i = m
	end
	return top
end

local function toCell(v)
	return math.clamp(math.floor(v * N), 0, N - 1)
end

local function astar(blocked, sx, sy, gx, gy)
	local function idx(x, y)
		return y * N + x + 1
	end
	local function h(x, y)
		local dx, dy = math.abs(x - gx), math.abs(y - gy)
		return math.max(dx, dy) + 0.4142 * math.min(dx, dy)
	end
	local g = {}
	local came = {}
	local closed = {}
	local keys, prio = {}, {}
	local s = idx(sx, sy)
	g[s] = 0
	heapPush(keys, prio, s, h(sx, sy))
	local goal = idx(gx, gy)

	while #keys > 0 do
		local cur = heapPop(keys, prio)
		if cur == goal then
			local path = {}
			local k = cur
			while k do
				table.insert(path, 1, k)
				k = came[k]
			end
			return path, g[goal]
		end
		if not closed[cur] then
			closed[cur] = true
			local cx, cy = (cur - 1) % N, (cur - 1) // N
			for _, d in ipairs(DIRS) do
				local nx, ny = cx + d[1], cy + d[2]
				if nx >= 0 and nx < N and ny >= 0 and ny < N then
					local ni = idx(nx, ny)
					local free = not blocked[ni]
					if free and d[3] > 1 then
						-- sin cortar esquinas
						free = not blocked[idx(cx + d[1], cy)] and not blocked[idx(cx, cy + d[2])]
					end
					if free and not closed[ni] then
						local ng = g[cur] + d[3]
						if g[ni] == nil or ng < g[ni] then
							g[ni] = ng
							came[ni] = cur
							heapPush(keys, prio, ni, ng + h(nx, ny))
						end
					end
				end
			end
		end
	end
	return nil, math.huge
end

local function isClear(board, w, startDot, targetDot, p, q)
	for _, pt in ipairs({ p, q }) do
		if pt[1] < w / 2 or pt[1] > 1 - w / 2 or pt[2] < w / 2 or pt[2] > 1 - w / 2 then
			return false
		end
	end
	for _, s in ipairs(board.segments) do
		if Geometry.segDist(p, q, s.a, s.b) < (w + s.w) / 2 + CHECK_MARGIN then
			return false
		end
	end
	for _, d in ipairs(board.dots) do
		if d ~= startDot and d ~= targetDot then
			if Geometry.distPointSeg(d.x, d.y, p[1], p[2], q[1], q[2]) < board.R + w / 2 + CHECK_MARGIN then
				return false
			end
		end
	end
	return true
end

-- Solo mide (sin suavizar ni generar puntos): coste del camino libre más corto
-- en la cuadrícula y coste de ir en línea recta, en las mismas unidades.
-- Si no hay camino, el primer valor es nil.
function AutoPath.gridCost(board, w: number, startDot, targetDot): (number?, number)
	local blocked = buildBlocked(board, w, startDot, targetDot)
	local sx, sy = toCell(startDot.x), toCell(startDot.y)
	local gx, gy = toCell(targetDot.x), toCell(targetDot.y)
	local dx, dy = math.abs(sx - gx), math.abs(sy - gy)
	local direct = math.max(dx, dy) + 0.4142 * math.min(dx, dy)
	local cells, cost = astar(blocked, sx, sy, gx, gy)
	if not cells then
		return nil, direct
	end
	return cost, direct
end

-- Camino entre dos números; devuelve puntos y longitud, o nil
function AutoPath.between(board, w: number, startDot, targetDot)
	local blocked = buildBlocked(board, w, startDot, targetDot)
	local cells = astar(blocked, toCell(startDot.x), toCell(startDot.y), toCell(targetDot.x), toCell(targetDot.y))
	if not cells then
		return nil
	end

	local pts = { { startDot.x, startDot.y } }
	for i = 2, #cells - 1 do
		local k = cells[i] - 1
		table.insert(pts, { (k % N + 0.5) / N, (k // N + 0.5) / N })
	end
	table.insert(pts, { targetDot.x, targetDot.y })

	-- Suavizado: tirar del hilo hasta el punto visible más lejano
	local pulled = { pts[1] }
	local i = 1
	while i < #pts do
		local j = math.min(#pts, i + LOOKAHEAD)
		while j > i + 1 and not isClear(board, w, startDot, targetDot, pts[i], pts[j]) do
			j -= 1
		end
		table.insert(pulled, pts[j])
		i = j
	end

	-- Puntos uniformes para animar
	local out = { pulled[1] }
	local length = 0
	for k = 2, #pulled do
		local a, b = pulled[k - 1], pulled[k]
		local len = Geometry.dist(a, b)
		length += len
		local steps = math.max(1, math.ceil(len / STEP))
		for s = 1, steps do
			local t = s / steps
			table.insert(out, { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t })
		end
	end
	return out, length
end

return AutoPath
