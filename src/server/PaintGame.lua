--[[
	PINTAR CUADROS (reglas para MiniGame) — todos pintan a la vez, con crayón.

	Cada jugador empieza con un bloque pintado cerca de una esquina y solo puede
	pintar cuadros vacíos pegados (arriba/abajo/izquierda/derecha) a los suyos.

	ENCERRAR: los cuadros vacíos forman "huecos" (zonas conectadas). Un jugador
	queda AISLADO cuando ninguno de sus huecos toca a otro jugador: lo separan
	paredes de pintura y los bordes de la hoja. Su "final posible" es lo que ya
	pintó + sus huecos. Si el final posible de un aislado es menor que el de
	algún rival (los huecos compartidos se reparten a partes iguales para
	estimarlo), queda ENCERRADO y pierde.
	Si nadie encierra a nadie, al llenarse la hoja o acabarse el tiempo gana
	quien haya pintado más.

	Cuadros: índice = (y-1)·N + x, con x, y de 1 a N. Valor 0 = vacío, i = jugador i.
	Cada jugador tiene un "cubo" de pintura (BURST cuadros) que se rellena a
	1 cuadro cada COOLDOWN segundos: así arrastrar el dedo pinta en fila, pero
	nadie puede pintar más rápido que los demás.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local MiniGame = require(script.Parent.MiniGame)

local P = Config.Paint
local now = MiniGame.now

local Paint = {}

local function idx(N, x, y)
	return (y - 1) * N + x
end

-- Esquinas de salida según jugadores: 2 = diagonal, 3 = tres esquinas, 4 = todas
local CORNERS = {
	[2] = { { 0, 0 }, { 1, 1 } },
	[3] = { { 0, 0 }, { 1, 0 }, { 0.5, 1 } },
	[4] = { { 0, 0 }, { 1, 1 }, { 1, 0 }, { 0, 1 } },
}

function Paint.setup(g)
	local n = #g.participants
	local N = P.SIZE[n] or 16
	g.N = N
	g.cells = table.create(N * N, 0)
	g.pending = {}
	local corners = CORNERS[n] or CORNERS[4]
	local S, I = P.START, P.INSET
	for i, p in ipairs(g.participants) do
		local corner = corners[(i - 1) % #corners + 1]
		-- x0, y0 = primer cuadro del bloque (1..N)
		local x0 = math.floor(1 + I + corner[1] * (N - 2 * I - S) + 0.5)
		local y0 = math.floor(1 + I + corner[2] * (N - 2 * I - S) + 0.5)
		for dy = 0, S - 1 do
			for dx = 0, S - 1 do
				g.cells[idx(N, x0 + dx, y0 + dy)] = i
			end
		end
		p.score = S * S
		p.bucket = P.BURST
		p.bucketT = now()
	end
	g.message = MiniGame.msg("PAINT_GO")
	g:armTimer(P.TIME, function()
		if g.phase == "playing" then
			Paint.flush(g)
			if g.phase == "playing" then
				local order, winner = g:bestByScore()
				g:finish(order, winner)
			end
		end
	end)
	-- Envío por tandas de los cuadros nuevos + comprobación de encierros
	local matchId = g.matchId
	task.spawn(function()
		while g.phase == "playing" and g.matchId == matchId do
			task.wait(P.FLUSH)
			if g.phase == "playing" and g.matchId == matchId then
				Paint.flush(g)
			end
		end
	end)
end

function Paint.snapshot(g, s)
	s.N = g.N
	s.cells = g.cells
	s.matchId = g.matchId
end

local function adjacentToOwn(g, i, x, y): boolean
	local N, cells = g.N, g.cells
	return (x > 1 and cells[idx(N, x - 1, y)] == i)
		or (x < N and cells[idx(N, x + 1, y)] == i)
		or (y > 1 and cells[idx(N, x, y - 1)] == i)
		or (y < N and cells[idx(N, x, y + 1)] == i)
end

function Paint.input(g, i: number, kind: string, x: any, y: any)
	if kind ~= "paint" then
		return
	end
	if type(x) ~= "number" or type(y) ~= "number" or x ~= math.floor(x) or y ~= math.floor(y) then
		return
	end
	local N = g.N
	if x < 1 or x > N or y < 1 or y > N then
		return
	end
	local k = idx(N, x, y)
	if g.cells[k] ~= 0 or not adjacentToOwn(g, i, x, y) then
		return
	end
	local p = g.participants[i]
	local t = now()
	p.bucket = math.min(P.BURST, p.bucket + (t - p.bucketT) / P.COOLDOWN)
	p.bucketT = t
	if p.bucket < 1 then
		return
	end
	p.bucket -= 1
	g.cells[k] = i
	p.score += 1
	table.insert(g.pending, x)
	table.insert(g.pending, y)
	table.insert(g.pending, i)
end

-------------------------------------------------------------------------------
-- ENCIERROS
-------------------------------------------------------------------------------
-- Huecos: zonas conectadas de cuadros vacíos. Devuelve, por jugador vivo,
-- su final posible estimado, si está aislado, y si aún puede pintar algo.
local function analyze(g)
	local N, cells = g.N, g.cells
	local region = table.create(N * N, 0)
	local sizes = {}
	local touching = {} -- touching[r] = { [jugador] = true }
	local nRegions = 0
	local alive = {}
	for i, p in ipairs(g.participants) do
		alive[i] = p.alive
	end
	for start = 1, N * N do
		if cells[start] == 0 and region[start] == 0 then
			nRegions += 1
			local r = nRegions
			local touch = {}
			local stack = { start }
			region[start] = r
			local size = 0
			while #stack > 0 do
				local k = table.remove(stack)
				size += 1
				local x, y = (k - 1) % N + 1, (k - 1) // N + 1
				local function visit(nx, ny)
					if nx < 1 or nx > N or ny < 1 or ny > N then
						return
					end
					local nk = idx(N, nx, ny)
					local v = cells[nk]
					if v == 0 then
						if region[nk] == 0 then
							region[nk] = r
							table.insert(stack, nk)
						end
					elseif alive[v] then
						touch[v] = true
					end
				end
				visit(x - 1, y)
				visit(x + 1, y)
				visit(x, y - 1)
				visit(x, y + 1)
			end
			sizes[r] = size
			touching[r] = touch
		end
	end
	local info = {}
	for i, p in ipairs(g.participants) do
		if p.alive then
			info[i] = { potential = p.score, isolated = true, canPaint = false }
		end
	end
	for r = 1, nRegions do
		local list = {}
		for i in pairs(touching[r]) do
			table.insert(list, i)
		end
		for _, i in ipairs(list) do
			local inf = info[i]
			inf.canPaint = true
			inf.potential += sizes[r] / #list
			if #list > 1 then
				inf.isolated = false
			end
		end
	end
	return info
end

function Paint.check(g)
	local info = analyze(g)
	local enclosed = {}
	for i, inf in pairs(info) do
		if inf.isolated then
			for j, other in pairs(info) do
				if j ~= i and other.potential > inf.potential + 1e-6 then
					table.insert(enclosed, i)
					break
				end
			end
		end
	end
	local changed = false
	for _, i in ipairs(enclosed) do
		local p = g.participants[i]
		p.alive = false
		changed = true
		g:toast("PAINT_ENCLOSED", { name = p.name })
		g:send("sound", "death")
	end
	if changed and g:checkLastStanding() then
		return
	end
	-- Nadie puede pintar más: se acaba por cuadros pintados
	local anyCan = false
	for i, inf in pairs(info) do
		if inf.canPaint and g.participants[i].alive then
			anyCan = true
		end
	end
	if not anyCan then
		local order, winner = g:bestByScore()
		g:finish(order, winner)
		return
	end
	if changed then
		g:broadcast()
	end
end

function Paint.flush(g)
	if #g.pending == 0 then
		return
	end
	local list = g.pending
	g.pending = {}
	g:send("game:cells", g.matchId, list)
	Paint.check(g)
end

function Paint.left(g, _i: number)
	-- Sus cuadros se quedan en la hoja (cuentan como pared)
	Paint.check(g)
end

function Paint.stop(g)
	-- Que no se pierdan los últimos cuadros antes de los resultados
	if g.pending and #g.pending > 0 then
		local list = g.pending
		g.pending = {}
		g:send("game:cells", g.matchId, list)
	end
end

return Paint
