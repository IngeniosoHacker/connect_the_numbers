--[[
	PUNTOS Y CAJAS (reglas para MiniGame) — el clásico de la hoja cuadriculada.
	Rejilla de B × B cajas ((B+1) × (B+1) puntos). Por turnos, cada jugador
	traza una raya entre dos puntos vecinos. Si cierra una o dos cajas, se las
	queda y vuelve a tirar. Cuando no quedan cajas, gana quien tenga más.
	Si se acaba el tiempo del turno, se traza una raya al azar por el jugador
	(para que la partida no se quede parada).

	Rayas numeradas así (r = fila, c = columna, empezando en 0):
	  horizontal (r, c), r = 0..B, c = 0..B-1 → id = r·B + c + 1
	  vertical   (r, c), r = 0..B-1, c = 0..B → id = (B+1)·B + r·(B+1) + c + 1
	Caja (r, c) → id = r·B + c + 1
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local MiniGame = require(script.Parent.MiniGame)

local D = Config.Dots
local msg = MiniGame.msg

local Dots = {}
Dots.sizes = D.SIZES
Dots.defaultSize = D.DEFAULT_SIZE

local function hId(B, r, c)
	return r * B + c + 1
end
local function vId(B, r, c)
	return (B + 1) * B + r * (B + 1) + c + 1
end

-- Cajas que toca una raya: lista de { r, c }
local function boxesOf(B, id): { { number } }
	local list = {}
	local nh = (B + 1) * B
	if id <= nh then
		local r, c = (id - 1) // B, (id - 1) % B
		if r > 0 then
			table.insert(list, { r - 1, c })
		end
		if r < B then
			table.insert(list, { r, c })
		end
	else
		local k = id - nh - 1
		local r, c = k // (B + 1), k % (B + 1)
		if c > 0 then
			table.insert(list, { r, c - 1 })
		end
		if c < B then
			table.insert(list, { r, c })
		end
	end
	return list
end

local function closed(g, r, c): boolean
	local B, e = g.B, g.edges
	return e[hId(B, r, c)] ~= 0 and e[hId(B, r + 1, c)] ~= 0 and e[vId(B, r, c)] ~= 0 and e[vId(B, r, c + 1)] ~= 0
end

local function beginTurn(g, i: number)
	g.turnIndex = i
	local p = g.participants[i]
	g.message = msg("TURN_OF", { name = p.name })
	g:armTimer(D.TURN_TIME, function()
		if g.phase == "playing" and g.turnIndex == i then
			-- Raya al azar por el jugador que no tiró
			local free = {}
			for id, owner in ipairs(g.edges) do
				if owner == 0 then
					table.insert(free, id)
				end
			end
			if #free > 0 then
				g:toast("DOTS_TIMEOUT", { name = p.name })
				Dots.play(g, i, free[math.random(#free)])
			end
		end
	end)
end

local function nextTurn(g)
	local n = #g.participants
	for step = 1, n do
		local i = (g.turnIndex - 1 + step) % n + 1
		if g.participants[i].alive then
			beginTurn(g, i)
			return
		end
	end
end

function Dots.setup(g)
	local B = g.size or D.DEFAULT_SIZE
	g.B = B
	g.edges = table.create(2 * B * (B + 1), 0)
	g.boxes = table.create(B * B, 0)
	g.boxesLeft = B * B
	g.lastEdge = 0
	g.turnIndex = 0
	nextTurn(g)
end

function Dots.snapshot(g, s)
	s.B = g.B
	s.edges = g.edges
	s.boxes = g.boxes
	s.lastEdge = g.lastEdge
	local cur = g.participants[g.turnIndex]
	s.turnUserId = cur and cur.userId or 0
end

function Dots.play(g, i: number, id: number)
	if g.edges[id] ~= 0 then
		return
	end
	g.edges[id] = i
	g.lastEdge = id
	local made = 0
	for _, b in ipairs(boxesOf(g.B, id)) do
		local r, c = b[1], b[2]
		local bi = r * g.B + c + 1
		if g.boxes[bi] == 0 and closed(g, r, c) then
			g.boxes[bi] = i
			made += 1
		end
	end
	local p = g.participants[i]
	if made > 0 then
		p.score += made
		g.boxesLeft -= made
		g:send("sound", "connect")
	end
	if g.boxesLeft <= 0 then
		local order, winner = g:bestByScore()
		g:finish(order, winner)
		return
	end
	if made > 0 and p.alive then
		beginTurn(g, i) -- cerró caja: vuelve a tirar
	else
		nextTurn(g)
	end
	g:broadcast()
end

function Dots.input(g, i: number, kind: string, a: any)
	if kind ~= "move" or g.turnIndex ~= i then
		return
	end
	if type(a) ~= "number" or a ~= math.floor(a) or a < 1 or a > #g.edges then
		return
	end
	Dots.play(g, i, a)
end

function Dots.left(g, i: number)
	if g.turnIndex == i then
		nextTurn(g)
	end
end

return Dots
