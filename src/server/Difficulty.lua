--[[
	DIFICULTAD DE UNA CONEXIÓN (0 = normal … 3 = épica)

	Se mide con el tablero tal como estaba justo ANTES de unir la pareja
	(líneas y números que ya había), no con la línea que dibujó el jugador:
	así un garabato largo no cuenta como "difícil".

	1) DESVÍO — búsqueda A* del camino libre más corto entre los dos números,
	   esquivando líneas, números y el borde (la misma que usa la auto-línea).
	   A* es Dijkstra guiado: su lista de candidatos es un montículo que los
	   mantiene ORDENADOS por coste, y siempre expande el más barato.
	   desvío = longitud del camino más corto / longitud en línea recta.
	   1,0 = se puede ir recto; 2,0 = hay que dar una vuelta del doble.

	2) ESTRECHEZ — se repite la búsqueda con un pincel 2× y 3,5× más gordo.
	   Si con el pincel gordo ya no hay camino, el jugador pasó por un hueco
	   estrecho (cuello de botella).

	3) Si la búsqueda no encuentra camino ni con el pincel del jugador (la
	   cuadrícula de 100×100 es más torpe que un dedo) pero el jugador lo unió,
	   es ÉPICA.

	Nivel = el mayor de los dos (desvío y estrechez), +1 si hay las dos cosas
	a la vez, con máximo 3.
]]
local AutoPath = require(script.Parent.AutoPath)

local Difficulty = {}

local DETOUR = { 1.35, 1.9, 2.7 } -- desvío mínimo para los niveles 1, 2 y 3
local WIDE = { 2, 3.5 } -- grosores de prueba para medir la estrechez

-- board = { segments, dots, R } · w = grosor del pincel del jugador
function Difficulty.of(board, w: number, startDot, targetDot): (number, { detour: number, narrow: number })
	local cost, direct = AutoPath.gridCost(board, w, startDot, targetDot)
	if not cost then
		return 3, { detour = math.huge, narrow = 2 }
	end
	local detour = cost / math.max(direct, 1)
	local detourLevel = 0
	for i, threshold in ipairs(DETOUR) do
		if detour >= threshold then
			detourLevel = i
		end
	end

	-- 0 = cabe con pincel 3,5× · 1 = solo con 2× · 2 = solo con el suyo
	local narrow = 0
	if not AutoPath.gridCost(board, w * WIDE[2], startDot, targetDot) then
		narrow = 1
		if not AutoPath.gridCost(board, w * WIDE[1], startDot, targetDot) then
			narrow = 2
		end
	end

	local level = math.max(detourLevel, narrow)
	if detourLevel >= 1 and narrow >= 1 then
		level += 1
	end
	return math.min(3, level), { detour = detour, narrow = narrow }
end

return Difficulty
