--[[
	Una partida por mesa: espera de jugadores → cuenta atrás → partida → resultados.
	La lógica de colisiones vive aquí (autoritativa en el servidor).

	Textos: el servidor nunca manda frases hechas. Envía claves de Strings con
	parámetros ({ key = "TURN_OF", params = { name = ... } }) y el cliente las
	traduce. Los motivos de muerte son códigos ("HIT_LINE" → REASON_HIT_LINE).
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Geometry = require(Shared.Geometry)
local Rules = require(Shared.Rules)
local PlayerData = require(script.Parent.PlayerData)
local Monetization = require(script.Parent.Monetization)
local AutoPath = require(script.Parent.AutoPath)
local Difficulty = require(script.Parent.Difficulty)
local Net = require(script.Parent.Net)

local M = Config.Match

local function now(): number
	return workspace:GetServerTimeNow()
end

local function setJump(player: Player, enabled: boolean)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.JumpPower = enabled and 50 or 0
		hum.JumpHeight = enabled and 7.2 or 0
	end
end

local TableGame = {}
TableGame.__index = TableGame

-- id: número global de mesa · zoneId: zona (Config.Table.ZONES) · number: n.º dentro de la zona
-- capacity: jugadores máximos de esta mesa
function TableGame.new(id: number, zoneId: string, number: number, capacity: number, seats: { Seat }, onStatus: (any) -> ())
	local self = setmetatable({}, TableGame)
	self.id = id
	self.zoneId = zoneId
	self.number = number
	self.capacity = capacity
	self.zoneKey = "ZONE_" .. string.upper(zoneId)
	self.levelId = Config.Levels.DEFAULT
	self.R = Config.level(self.levelId).dotRadius
	self.seats = seats
	self.onStatus = onStatus
	self.seated = {} :: { Player }
	self.colors = {} :: { [Player]: string }
	self.phase = "waiting" -- waiting | countdown | playing | revive | results
	self.token = 0
	self.matchId = 0
	self.message = nil :: { key: string, params: { [string]: any }? }?
	self:_clearBoard()
	return self
end

function TableGame:_clearBoard()
	self.participants = nil
	self.dots = {}
	self.lines = {}
	self.segments = {}
	self.stroke = nil
	self.turnIndex = 0
	self.deathCount = 0
	self.pendingIndex = nil
	self.pendingStroke = nil
	self.pendingReason = nil
	self.autoRunning = false
	self.deadline = 0
end

local function msg(key: string, params: { [string]: any }?)
	return { key = key, params = params }
end

-------------------------------------------------------------------------------
-- RED
-------------------------------------------------------------------------------
function TableGame:_snapshot()
	local s = {
		tableId = self.id,
		zoneId = self.zoneId,
		capacity = self.capacity,
		phase = self.phase,
		message = self.message,
		deadline = self.deadline,
		level = self.levelId,
		hostUserId = self.seated[1] and self.seated[1].UserId or 0,
		R = self.R,
		refPx = M.BOARD_REF_PX,
		seated = {},
	}
	for _, plr in ipairs(self.seated) do
		table.insert(s.seated, { userId = plr.UserId, name = plr.DisplayName, colorId = self.colors[plr] })
	end
	if self.participants then
		s.players = {}
		for i, p in ipairs(self.participants) do
			s.players[i] = {
				userId = p.userId, name = p.name, colorId = p.colorId, color = p.color,
				shape = p.shape, bg = p.bg, effect = p.effect, w = p.w,
				alive = p.alive, pending = p.pending, pairsLeft = p.pairsLeft, freeAuto = p.freeAuto,
				autoBought = p.autoBought, reviveBought = p.reviveBought,
					tier = p.tier, matchTier = p.matchTier,
			}
		end
		s.dots = {}
		for i, d in ipairs(self.dots) do
			s.dots[i] = { id = d.id, owner = d.owner, number = d.number, x = d.x, y = d.y, connected = d.connected }
		end
		s.lines = {}
		for i, l in ipairs(self.lines) do
			s.lines[i] = { owner = l.owner, points = l.points, w = l.w }
		end
		if self.pendingStroke and self.pendingIndex then
			table.insert(s.lines, {
				owner = self.pendingIndex, points = self.pendingStroke.points,
				w = self.participants[self.pendingIndex].w, pending = true,
			})
		end
		local cur = self.participants[self.turnIndex]
		s.turnUserId = cur and cur.userId or 0
	end
	return s
end

function TableGame:_broadcast()
	Net.sendMany(self.seated, "game:state", self:_snapshot())
	self.onStatus(self)
end

function TableGame:_toast(key: string, params: { [string]: any }?)
	Net.sendMany(self.seated, "toast", key, params)
end

function TableGame:_sound(kind: string)
	Net.sendMany(self.seated, "sound", kind)
end

-------------------------------------------------------------------------------
-- ENTRAR / SALIR DE LA MESA
-------------------------------------------------------------------------------
function TableGame:hasPlayer(player: Player): boolean
	return table.find(self.seated, player) ~= nil
end

function TableGame:_colorTaken(colorId: string, except: Player?): boolean
	for plr, c in pairs(self.colors) do
		if c == colorId and plr ~= except then
			return true
		end
	end
	return false
end

function TableGame:join(player: Player)
	if self:hasPlayer(player) then
		return
	end
	table.insert(self.seated, player)
	local d = PlayerData.get(player)
	local pick
	if d and PlayerData.owns(player, "color", d.equipped.color) and not self:_colorTaken(d.equipped.color) then
		pick = d.equipped.color
	else
		for _, c in ipairs(Catalog.COLORS) do
			if PlayerData.owns(player, "color", c.id) and not self:_colorTaken(c.id) then
				pick = c.id
				break
			end
		end
	end
	self.colors[player] = pick or "azul"
	self:_updateLobby()
end

function TableGame:leave(player: Player)
	local idx = table.find(self.seated, player)
	if not idx then
		return
	end
	if self.participants then
		for i, p in ipairs(self.participants) do
			if p.player == player then
				self:_eliminate(i, "LEFT_TABLE")
			end
		end
	end
	idx = table.find(self.seated, player)
	if idx then
		table.remove(self.seated, idx)
	end
	self.colors[player] = nil
	if #self.seated == 0 then
		self.levelId = Config.Levels.DEFAULT -- mesa vacía: vuelve al nivel normal
	end
	setJump(player, true)
	Net.send(player, "game:close")
	if self.phase == "waiting" or self.phase == "countdown" then
		self:_updateLobby()
	else
		self:_broadcast()
	end
end

function TableGame:chooseColor(player: Player, colorId: string)
	if self.phase ~= "waiting" and self.phase ~= "countdown" then
		return
	end
	if not self:hasPlayer(player) or not PlayerData.owns(player, "color", colorId) then
		return
	end
	if self:_colorTaken(colorId, player) then
		Net.send(player, "toast", "COLOR_TAKEN")
		return
	end
	self.colors[player] = colorId
	local d = PlayerData.get(player)
	if d then
		d.equipped.color = colorId
		PlayerData.changed(player)
	end
	self:_broadcast()
end

-- Solo el primer jugador sentado (el anfitrión) elige el nivel, antes de empezar
function TableGame:chooseLevel(player: Player, levelId: string)
	if self.phase ~= "waiting" and self.phase ~= "countdown" then
		return
	end
	if self.seated[1] ~= player or Config.level(levelId).id ~= levelId then
		return
	end
	self.levelId = levelId
	self.R = Config.level(levelId).dotRadius
	self:_broadcast()
end

function TableGame:_updateLobby()
	if self.phase ~= "waiting" and self.phase ~= "countdown" then
		return
	end
	local n = #self.seated
	local T = Config.Table
	if n >= T.MIN_PLAYERS then
		local full = n >= self.capacity
		local wanted = full and math.min(T.FULL_COUNTDOWN, T.COUNTDOWN) or T.COUNTDOWN
		if self.phase == "waiting" or (full and self.deadline - now() > wanted) then
			self.phase = "countdown"
			self.token += 1
			local tok = self.token
			self.deadline = now() + wanted
			task.delay(wanted, function()
				if self.token == tok and self.phase == "countdown" then
					self:_start()
				end
			end)
		end
		self.message = msg("LOBBY_PICK_COLOR", {
			zone = { key = self.zoneKey }, table = self.number, n = n, max = self.capacity,
		})
	else
		if self.phase == "countdown" then
			self.token += 1
		end
		self.phase = "waiting"
		self.deadline = 0
		self.message = msg("LOBBY_WAITING", {
			zone = { key = self.zoneKey }, table = self.number, n = n, min = T.MIN_PLAYERS,
		})
	end
	self:_broadcast()
end

-------------------------------------------------------------------------------
-- INICIO DE PARTIDA
-------------------------------------------------------------------------------
function TableGame:_generateDots()
	local level = Config.level(self.levelId)
	local minDist = level.minDotDistance
	local dots = {}
	local function farEnough(x, y)
		for _, d in ipairs(dots) do
			if (d.x - x) ^ 2 + (d.y - y) ^ 2 < minDist ^ 2 then
				return false
			end
		end
		return true
	end
	local span = 1 - 2 * M.MARGIN
	-- Una pareja de cada número (dos 1, dos 2, …), repartidas en orden de llegada
	-- a la mesa: número 1 → jugador 1, número 2 → jugador 2, … y se repite.
	local players = #self.participants
	for number = 1, Config.levelPairs(level, players) do
		local owner = (number - 1) % players + 1
		self.participants[owner].pairsLeft += 1
		local first
		for k = 1, 2 do
			local x, y = 0.5, 0.5
			for _ = 1, 800 do
				x = M.MARGIN + math.random() * span
				y = M.MARGIN + math.random() * span
				local ok = farEnough(x, y)
				if ok and k == 2 and (first.x - x) ^ 2 + (first.y - y) ^ 2 < M.MIN_PAIR_DISTANCE ^ 2 then
					ok = false
				end
				if ok then
					break
				end
			end
			local d = { id = #dots + 1, owner = owner, number = number, x = x, y = y, connected = false }
			table.insert(dots, d)
			first = first or d
		end
	end
	self.dots = dots
	for _, p in ipairs(self.participants) do
		p.pairsTotal = p.pairsLeft
	end
end

-- Nivel de rotulador más fino que puede usar ahora (comprado o ganado en la partida)
function TableGame:_maxTier(p): number
	local d = PlayerData.get(p.player)
	local owned = d and Rules.effectiveBrushTier(d.brushTier, d.vip) or 1
	return math.max(owned, p.matchTier or 1)
end

-- Cambiar de rotulador (grosor). No se puede a mitad de una línea propia.
function TableGame:_chooseBrush(i: number, tier: number)
	local p = self.participants[i]
	if tier ~= math.floor(tier) or tier < 1 or tier > #Config.Brush.SIZES or tier > self:_maxTier(p) then
		return
	end
	if (self.stroke and self.turnIndex == i) or (self.autoRunning and self.turnIndex == i) or self.pendingIndex == i then
		return
	end
	p.tier = tier
	p.w = Config.Brush.SIZES[tier] / M.BOARD_REF_PX
	self:_broadcast()
end

function TableGame:_start()
	local list = {}
	for _, plr in ipairs(self.seated) do
		local d = PlayerData.get(plr)
		if d and plr.Parent then
			table.insert(list, plr)
		end
	end
	if #list < Config.Table.MIN_PLAYERS then
		self.phase = "waiting"
		self:_updateLobby()
		return
	end
	-- Sin barajar: el orden de turnos y de números es el orden en que se sentaron

	self:_clearBoard()
	self.R = Config.level(self.levelId).dotRadius
	self.matchId += 1
	self.participants = {}
	for _, plr in ipairs(list) do
		local d = PlayerData.get(plr)
		local colorId = self.colors[plr] or "azul"
		local colorItem = Catalog.get("color", colorId)
		table.insert(self.participants, {
			player = plr,
			userId = plr.UserId,
			name = plr.DisplayName,
			colorId = colorId,
			color = colorItem and colorItem.color or Color3.new(0, 0, 0),
			shape = d.equipped.shape,
			bg = d.equipped.bg,
			effect = d.equipped.effect,
			-- Empieza con el rotulador más fino que tenga; puede cambiarlo en la partida
			tier = Rules.effectiveBrushTier(d.brushTier, d.vip),
			matchTier = 1, -- nivel ganado en esta partida (mitad de parejas)
			w = Rules.brushPx(d.brushTier, d.vip) / M.BOARD_REF_PX,
			alive = true,
			pending = false,
			pairsLeft = 0, -- se cuenta al repartir los números
			pairsDone = 0,
			coinsEarned = 0,
			freeAuto = d.vip and Config.AutoLine.VIP_FREE_PER_MATCH or 0,
			autoBought = 0,
			reviveBought = 0,
			freeRevives = Config.Revive.FREE_PER_MATCH,
		})
		d.games += 1
		setJump(plr, false)
	end

	for _, seat in ipairs(self.seats) do
		if not seat.Occupant then
			seat.Disabled = true
		end
	end

	self:_generateDots()
	self.phase = "playing"
	self:_toast("GAME_START")
	self:_nextTurn()
end

-------------------------------------------------------------------------------
-- TURNOS
-------------------------------------------------------------------------------
function TableGame:_armTimer(seconds: number, onExpire: () -> ())
	self.token += 1
	local tok = self.token
	self.deadline = now() + seconds
	task.delay(seconds, function()
		if self.token == tok then
			onExpire()
		end
	end)
end

local function living(p)
	return p.alive or p.pending
end

function TableGame:_checkWinner()
	for _, p in ipairs(self.participants) do
		if p.alive and p.pairsLeft == 0 then
			return p
		end
	end
	local alive = {}
	for _, p in ipairs(self.participants) do
		if living(p) then
			table.insert(alive, p)
		end
	end
	if #alive == 1 then
		return alive[1]
	elseif #alive == 0 then
		return "none"
	end
	return nil
end

function TableGame:_beginTurn(i: number)
	self.turnIndex = i
	self.stroke = nil
	self.phase = "playing"
	self.participants[i].extendedTurn = false
	self.turnStartedAt = now()
	self.message = msg("TURN_OF", { name = self.participants[i].name })
	self:_armTimer(M.TURN_TIME, function()
		if self.phase == "playing" and self.turnIndex == i and not self.autoRunning then
			self:_onTimeout(i)
		end
	end)
	self:_broadcast()
end

function TableGame:_nextTurn()
	self.stroke = nil
	local w = self:_checkWinner()
	if w then
		self:_endRound(w)
		return
	end
	local n = #self.participants
	local i = self.turnIndex
	for _ = 1, n do
		i = (i % n) + 1
		if self.participants[i].alive then
			self:_beginTurn(i)
			return
		end
	end
	self:_endRound("none")
end

function TableGame:_onTimeout(i: number)
	if M.TIMEOUT_KILLS then
		self:_die(i, "TIMEOUT")
	else
		if self.stroke then
			self.stroke = nil
			Net.sendMany(self.seated, "game:strokeEnd")
		end
		self:_toast("LOST_TURN", { name = self.participants[i].name })
		self:_nextTurn()
	end
end

-------------------------------------------------------------------------------
-- COLISIONES
-------------------------------------------------------------------------------
-- Devuelve el código del choque del segmento a→q, o nil si es válido
function TableGame:_check(st, a, q, w: number): string?
	local half = w / 2
	if q[1] < half or q[1] > 1 - half or q[2] < half or q[2] > 1 - half then
		return "OUT_OF_BOARD"
	end
	for _, s in ipairs(self.segments) do
		if Geometry.segDist(a, q, s.a, s.b) < (w + s.w) / 2 then
			return "HIT_LINE"
		end
	end
	-- Su propia línea: se ignora el tramo reciente (está pegado al pincel)
	local skip = M.SELF_SKIP_FACTOR * w
	for _, s in ipairs(st.segs) do
		if st.len - s.arcEnd < skip then
			break
		end
		if Geometry.segDist(a, q, s.a, s.b) < w then
			return "HIT_OWN_LINE"
		end
	end
	for _, d in ipairs(self.dots) do
		if d ~= st.start and d ~= st.target then
			if Geometry.distPointSeg(d.x, d.y, a[1], a[2], q[1], q[2]) < self.R + half then
				return "HIT_NUMBER"
			end
		end
	end
	return nil
end

local function pushSeg(st, a, q, w)
	st.len += Geometry.dist(a, q)
	table.insert(st.segs, { a = a, b = q, w = w, arcEnd = st.len })
	table.insert(st.points, q)
end

local function newStroke(startDot, targetDot, auto: boolean)
	return {
		start = startDot, target = targetDot, auto = auto,
		points = { { startDot.x, startDot.y } }, segs = {}, len = 0,
	}
end

function TableGame:_commitStroke(st, ownerIndex: number)
	if #st.points < 2 then
		return
	end
	local w = self.participants[ownerIndex].w
	table.insert(self.lines, { owner = ownerIndex, points = st.points, w = w })
	for _, s in ipairs(st.segs) do
		table.insert(self.segments, { a = s.a, b = s.b, w = s.w })
	end
end

-- Añade un punto a la línea en curso. Devuelve "ok" | "dead" | "done"
function TableGame:_addPoint(x: number, y: number): string
	local st = self.stroke
	local i = self.turnIndex
	local p = self.participants[i]
	local last = st.points[#st.points]
	local a = { last[1], last[2] }
	local q = { x, y }
	if (q[1] - a[1]) ^ 2 + (q[2] - a[2]) ^ 2 < M.MIN_POINT_SPACING ^ 2 then
		return "ok"
	end
	local reason = self:_check(st, a, q, p.w)
	if reason then
		self:_die(i, reason)
		return "dead"
	end
	pushSeg(st, a, q, p.w)
	Net.sendMany(self.seated, "game:point", x, y)

	local t = st.target
	if Geometry.distPointSeg(t.x, t.y, a[1], a[2], q[1], q[2]) <= self.R then
		pushSeg(st, q, { t.x, t.y }, p.w)
		self:_complete()
		return "done"
	end
	return "ok"
end

function TableGame:_complete()
	local i = self.turnIndex
	local p = self.participants[i]
	local st = self.stroke
	-- Bonus: se mide ANTES de guardar la línea (el tablero que tenía delante)
	local bonus, bonusLabel = 0, nil
	if not st.auto then
		local C = Config.Coins
		local labels = {}
		if now() - (self.turnStartedAt or now()) <= C.FAST_SECONDS then
			bonus += C.FAST
			table.insert(labels, { key = "BONUS_FAST" })
		end
		local ok, result = pcall(function(): number
			local level = Difficulty.of(self:_boardForPath(), p.w, st.start, st.target)
			return level
		end)
		if not ok then
			warn("[Difficulty] " .. tostring(result))
		elseif (result :: number) > 0 then
			local level = result :: number
			bonus += C.PATH[level]
			table.insert(labels, { key = "BONUS_PATH_" .. level })
		end
		if #labels == 1 then
			bonusLabel = labels[1]
		elseif #labels == 2 then
			bonusLabel = { key = "BONUS_BOTH", params = { a = labels[1], b = labels[2] } }
		end
	end
	st.start.connected = true
	st.target.connected = true
	self:_commitStroke(st, i)
	self.stroke = nil
	p.pairsLeft -= 1
	p.pairsDone += 1
	-- A mitad de sus parejas gana el siguiente rotulador para esta partida
	local unlock = Config.Brush.MATCH_UNLOCK_TIER
	if p.matchTier < unlock and p.pairsDone >= math.ceil((p.pairsTotal or 0) / 2) then
		local before = self:_maxTier(p)
		p.matchTier = unlock
		if before < unlock then
			Net.send(p.player, "toast", "BRUSH_UNLOCKED_MATCH", { px = Config.Brush.SIZES[unlock] })
			Net.send(p.player, "sound", "buy")
		end
	end
	Net.sendMany(self.seated, "game:strokeEnd")
	self:_sound("connect")
	if bonus > 0 then
		p.coinsEarned += bonus
		PlayerData.addCoins(p.player, bonus)
		self:_toast("PAIR_DONE_BONUS", { name = p.name, number = st.start.number, bonus = bonusLabel, coins = bonus })
	else
		self:_toast("PAIR_DONE", { name = p.name, number = st.start.number })
	end
	self:_nextTurn()
end

-------------------------------------------------------------------------------
-- MUERTE, REVIVIR, ELIMINACIÓN
-------------------------------------------------------------------------------
-- Muerte en su turno: abre la ventana para revivir
function TableGame:_die(i: number, reason: string)
	local p = self.participants[i]
	local partial = self.stroke
	self.stroke = nil
	self.autoRunning = false
	Net.sendMany(self.seated, "game:strokeEnd")
	self:_sound("death")

	if not (p.player.Parent and self:hasPlayer(p.player)) then
		self.stroke = partial
		self:_eliminate(i, reason)
		return
	end

	p.alive = false
	p.pending = true
	self.pendingIndex = i
	self.pendingStroke = partial
	self.pendingReason = reason
	self.phase = "revive"
	self.message = msg("DIED_PENDING", { name = p.name, reason = reason })
	self:_armTimer(M.REVIVE_WINDOW, function()
		if self.phase == "revive" and self.pendingIndex == i then
			self:_eliminate(i, reason)
		end
	end)
	self:_sendReviveOffer(i, reason)
	self:_broadcast()
end

function TableGame:_sendReviveOffer(i: number, reason: string)
	local p = self.participants[i]
	local d = PlayerData.get(p.player)
	if not d then
		return
	end
	Net.send(p.player, "game:reviveOffer", {
		reason = reason,
		deadline = self.deadline,
		tokens = d.tokens.revive,
		free = p.freeRevives,
		price = Rules.reviveProduct(p.reviveBought).price,
		streak = d.streak,
	})
end

function TableGame:_revive(i: number)
	local p = self.participants[i]
	p.alive = true
	p.pending = false
	self.pendingIndex = nil
	self.pendingStroke = nil -- la línea del choque se borra
	self.pendingReason = nil
	Net.send(p.player, "game:reviveClose")
	self:_toast("REVIVED", { name = p.name })
	self:_sound("revive")
	if M.REVIVE_RETRY_TURN then
		self:_beginTurn(i)
	else
		self:_nextTurn()
	end
end

-- Muerte definitiva (sin revivir)
function TableGame:_eliminate(i: number, reason: string)
	local p = self.participants and self.participants[i]
	if not p or not living(p) or self.phase == "results" then
		return
	end
	local wasTurn = (i == self.turnIndex)
	if self.stroke and wasTurn then
		self:_commitStroke(self.stroke, i)
		self.stroke = nil
		self.autoRunning = false
		Net.sendMany(self.seated, "game:strokeEnd")
	end
	if self.pendingIndex == i then
		if self.pendingStroke then
			self:_commitStroke(self.pendingStroke, i)
		end
		self.pendingIndex = nil
		self.pendingStroke = nil
		self.pendingReason = nil
		self.phase = "playing"
		Net.send(p.player, "game:reviveClose")
	end
	p.alive = false
	p.pending = false
	self.deathCount += 1
	p.deathOrder = self.deathCount

	local d = PlayerData.get(p.player)
	if d then
		d.streak = 0
		PlayerData.changed(p.player)
	end
	self:_toast("PLAYER_DIED", { name = p.name, reason = reason })

	local w = self:_checkWinner()
	if w then
		self:_endRound(w)
	elseif wasTurn then
		self:_nextTurn()
	else
		self:_broadcast()
	end
end

-------------------------------------------------------------------------------
-- FIN DE PARTIDA
-------------------------------------------------------------------------------
function TableGame:_endRound(winner)
	self.phase = "results"
	self.stroke = nil
	self.autoRunning = false
	-- Si el ganador estaba pendiente de revivir, vuelve a la vida
	if winner ~= "none" then
		winner.alive = true
		winner.pending = false
	end
	if self.pendingIndex then
		Net.send(self.participants[self.pendingIndex].player, "game:reviveClose")
		if self.pendingStroke then
			self:_commitStroke(self.pendingStroke, self.pendingIndex)
		end
		self.pendingIndex = nil
		self.pendingStroke = nil
		self.pendingReason = nil
	end

	local order = table.clone(self.participants)
	table.sort(order, function(a, b)
		if a == winner then
			return true
		elseif b == winner then
			return false
		end
		if a.alive ~= b.alive then
			return a.alive
		end
		if a.alive then
			return a.pairsLeft < b.pairsLeft
		end
		return (a.deathOrder or 0) > (b.deathOrder or 0)
	end)

	-- Monedas: el ganador cobra según nivel y rivales; los demás, consolación
	local C = Config.Coins
	local n = #self.participants
	local levelId = Config.level(self.levelId).id
	local winCoins = math.floor((C.WIN[levelId] or C.WIN.normal) * (C.PLAYER_FACTOR[n] or 1) + 0.5)
	local results = {}
	for rank, p in ipairs(order) do
		local coins = (p == winner) and winCoins or (C.LOSE + C.LOSE_PER_PAIR * p.pairsDone)
		p.coinsEarned += coins
		local d = PlayerData.get(p.player)
		if d then
			d.gems += coins -- el campo guardado se sigue llamando "gems"
			if p == winner then
				d.wins += 1
				d.streak += 1
				d.bestStreak = math.max(d.bestStreak, d.streak)
			else
				d.streak = 0
			end
			PlayerData.changed(p.player)
		end
		results[rank] = {
			userId = p.userId, name = p.name, colorId = p.colorId, color = p.color,
			pairs = p.pairsDone, coins = p.coinsEarned, winner = (p == winner),
		}
	end

	self.message = (winner == "none") and msg("NO_WINNER") or msg("WINNER", { name = winner.name })
	if winner ~= "none" and winner.player.Parent then
		Net.send(winner.player, "sound", "win")
	end
	Net.sendMany(self.seated, "game:results", { results = results, message = self.message })
	self:_armTimer(M.RESULTS_TIME, function()
		self:_backToLobby()
	end)
	self:_broadcast()
end

function TableGame:_backToLobby()
	self:_clearBoard()
	self.phase = "waiting"
	for _, seat in ipairs(self.seats) do
		seat.Disabled = false
	end
	for _, plr in ipairs(self.seated) do
		setJump(plr, true)
	end
	self:_updateLobby()
end

-------------------------------------------------------------------------------
-- AUTO-LÍNEA
-------------------------------------------------------------------------------
function TableGame:_boardForPath()
	return { segments = self.segments, dots = self.dots, R = self.R }
end

-- Comprueba el camino con las mismas reglas que una línea dibujada a mano
function TableGame:_dryRun(points, startDot, targetDot, w: number): boolean
	local st = newStroke(startDot, targetDot, true)
	for k = 2, #points do
		local last = st.points[#st.points]
		local a = { last[1], last[2] }
		local q = points[k]
		if self:_check(st, a, q, w) then
			return false
		end
		pushSeg(st, a, q, w)
	end
	return true
end

function TableGame:_findAutoPath(i: number)
	local p = self.participants[i]
	local best, bestLen = nil, math.huge
	local board = self:_boardForPath()
	for _, d in ipairs(self.dots) do
		if d.owner == i and not d.connected then
			local target
			for _, o in ipairs(self.dots) do
				if o ~= d and o.owner == i and o.number == d.number then
					target = o
				end
			end
			if target and d.id < target.id then
				local pts, len = AutoPath.between(board, p.w, d, target)
				if pts and len < bestLen and self:_dryRun(pts, d, target, p.w) then
					best, bestLen = { start = d, target = target, points = pts }, len
				end
			end
		end
	end
	return best
end

function TableGame:_runAuto(i: number, path)
	local p = self.participants[i]
	self.autoRunning = true
	self.stroke = newStroke(path.start, path.target, true)
	Net.sendMany(self.seated, "game:strokeStart", path.start.x, path.start.y, i)
	self:_toast("AUTO_USED", { name = p.name })
	self:_sound("auto")
	local matchId = self.matchId
	task.spawn(function()
		for k = 2, #path.points do
			if self.matchId ~= matchId or not self.stroke or not self.stroke.auto then
				break
			end
			local r = self:_addPoint(path.points[k][1], path.points[k][2])
			if r ~= "ok" then
				break
			end
			task.wait(M.AUTO_LINE_STEP_TIME)
		end
		if self.matchId == matchId and self.stroke and self.stroke.auto then
			-- No debería pasar: se borra y pasa el turno
			self.stroke = nil
			Net.sendMany(self.seated, "game:strokeEnd")
			self.autoRunning = false
			self:_nextTurn()
		end
		self.autoRunning = false
	end)
end

function TableGame:_requestAuto(player: Player, i: number)
	local p = self.participants[i]
	local d = PlayerData.get(player)
	if not d then
		return
	end
	local path = self:_findAutoPath(i)
	if not path then
		Net.send(player, "toast", "AUTO_NO_PATH")
		return
	end
	if p.freeAuto > 0 then
		p.freeAuto -= 1
		self:_runAuto(i, path)
	elseif d.tokens.autoLine > 0 then
		d.tokens.autoLine -= 1
		PlayerData.changed(player)
		self:_runAuto(i, path)
	else
		local product = Rules.autoLineProduct(p.autoBought)
		local matchId = self.matchId
		-- Da tiempo extra para el diálogo de compra (una vez por turno)
		if not p.extendedTurn then
			p.extendedTurn = true
			self:_armTimer(math.max(0, self.deadline - now()) + 15, function()
				if self.phase == "playing" and self.turnIndex == i and not self.autoRunning then
					self:_onTimeout(i)
				end
			end)
			self:_broadcast()
		end
		Monetization.prompt(player, product.productId, function()
			p.autoBought += 1
			if self.matchId == matchId and self.phase == "playing" and self.turnIndex == i
				and p.alive and not self.stroke and not self.autoRunning then
				local fresh = self:_findAutoPath(i)
				if fresh then
					self:_runAuto(i, fresh)
					return
				end
			end
			d.tokens.autoLine += 1
			Net.send(player, "toast", "AUTO_SAVED")
		end)
	end
end

-------------------------------------------------------------------------------
-- ENTRADA DEL JUGADOR
-------------------------------------------------------------------------------
function TableGame:handle(player: Player, kind: string, a: any, b: any)
	if kind == "color" then
		if type(a) == "string" then
			self:chooseColor(player, a)
		end
		return
	elseif kind == "level" then
		if type(a) == "string" then
			self:chooseLevel(player, a)
		end
		return
	end
	if not self.participants then
		return
	end

	local i
	for idx, p in ipairs(self.participants) do
		if p.player == player then
			i = idx
		end
	end
	if not i then
		return
	end
	local p = self.participants[i]

	if kind == "revive" then
		if self.phase ~= "revive" or self.pendingIndex ~= i then
			return
		end
		local d = PlayerData.get(player)
		if a == "free" and p.freeRevives > 0 then
			p.freeRevives -= 1
			self:_revive(i)
		elseif a == "token" and d and d.tokens.revive > 0 then
			d.tokens.revive -= 1
			PlayerData.changed(player)
			self:_revive(i)
		elseif a == "robux" then
			local product = Rules.reviveProduct(p.reviveBought)
			local matchId = self.matchId
			local reason = self.pendingReason or "NO_REVIVE"
			-- Más tiempo mientras se abre el diálogo de compra
			self:_armTimer(20, function()
				if self.phase == "revive" and self.pendingIndex == i then
					self:_eliminate(i, "NO_REVIVE")
				end
			end)
			self:_sendReviveOffer(i, reason)
			self:_broadcast()
			Monetization.prompt(player, product.productId, function()
				p.reviveBought += 1
				if self.matchId == matchId and self.phase == "revive" and self.pendingIndex == i then
					self:_revive(i)
				elseif d then
					d.tokens.revive += 1
					Net.send(player, "toast", "REVIVE_SAVED")
				end
			end)
		elseif a == "decline" then
			self:_eliminate(i, "NO_REVIVE")
		end
		return
	end

	-- Cambiar de rotulador: en cualquier momento de la partida (no solo en tu turno)
	if kind == "brush" then
		if type(a) == "number" and p.alive and (self.phase == "playing" or self.phase == "revive") then
			self:_chooseBrush(i, a)
		end
		return
	end

	if self.phase ~= "playing" or self.turnIndex ~= i or not p.alive then
		return
	end

	if kind == "start" then
		if self.stroke or self.autoRunning or type(a) ~= "number" then
			return
		end
		local d = self.dots[a]
		if not d or d.owner ~= i or d.connected then
			return
		end
		local target
		for _, o in ipairs(self.dots) do
			if o ~= d and o.owner == i and o.number == d.number then
				target = o
			end
		end
		if not target then
			return
		end
		self.stroke = newStroke(d, target, false)
		Net.sendMany(self.seated, "game:strokeStart", d.x, d.y, i)
	elseif kind == "point" then
		if not self.stroke or self.stroke.auto then
			return
		end
		if type(a) ~= "number" or type(b) ~= "number" or a ~= a or b ~= b then
			return
		end
		self:_addPoint(a, b)
	elseif kind == "release" then
		if not self.stroke or self.stroke.auto then
			return
		end
		if M.RELEASE_KILLS then
			self:_die(i, "RELEASED")
		else
			self.stroke = nil
			Net.sendMany(self.seated, "game:strokeEnd")
			self:_toast("RELEASED", { name = p.name })
			self:_nextTurn()
		end
	elseif kind == "auto" then
		if self.stroke or self.autoRunning then
			return
		end
		self:_requestAuto(player, i)
	end
end

return TableGame
