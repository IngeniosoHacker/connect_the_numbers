--[[
	Mesa de los juegos "clásicos de papel" (puntos y cajas, pintar cuadros).
	Se encarga de lo común: sentarse, elegir color, cuenta atrás, monedas y
	resultados. Las reglas de cada juego van en un módulo aparte (DotsGame,
	PaintGame) con estas funciones:
	  rules.setup(game)                  → prepara el tablero al empezar
	  rules.snapshot(game, s)            → añade el tablero al estado que se envía
	  rules.input(game, i, kind, a, b)   → jugada del participante i
	  rules.left(game, i)                → el participante i se fue de la mesa
	  rules.stop(game)?                  → la partida termina (parar timers propios)
	  rules.sizes?, rules.defaultSize?   → tamaños de tablero que elige el
	                                       primer jugador sentado (game.size)

	Para terminar, las reglas llaman a game:finish(order, winner) con los
	participantes ordenados del primero al último y el ganador (o nil = empate).

	Misma interfaz que TableGame para Lobby: join, leave, handle, phase, seated,
	capacity. levelId = nil (estos juegos no tienen niveles).
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local PlayerData = require(script.Parent.PlayerData)
local Net = require(script.Parent.Net)

local RESULTS_TIME = Config.Match.RESULTS_TIME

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

local function msg(key: string, params: { [string]: any }?)
	return { key = key, params = params }
end

local MiniGame = {}
MiniGame.__index = MiniGame
MiniGame.msg = msg
MiniGame.now = now

function MiniGame.new(gameId: string, rules, id: number, zoneId: string, number: number, capacity: number, seats: { Seat }, onStatus: (any) -> ())
	local self = setmetatable({}, MiniGame)
	self.gameId = gameId
	self.rules = rules
	self.id = id
	self.zoneId = zoneId
	self.number = number
	self.capacity = capacity
	self.zoneKey = "ZONE_" .. string.upper(zoneId)
	self.levelId = nil
	self.seats = seats
	self.onStatus = onStatus
	self.seated = {} :: { Player }
	self.colors = {} :: { [Player]: string }
	self.phase = "waiting" -- waiting | countdown | playing | results
	self.token = 0
	self.matchId = 0
	self.deadline = 0
	self.message = nil
	self.participants = nil
	self.size = rules.defaultSize
	return self
end

-------------------------------------------------------------------------------
-- RED
-------------------------------------------------------------------------------
function MiniGame:snapshot()
	local s = {
		game = self.gameId,
		tableId = self.id,
		zoneId = self.zoneId,
		capacity = self.capacity,
		phase = self.phase,
		message = self.message,
		deadline = self.deadline,
		size = self.size,
		sizes = self.rules.sizes,
		hostUserId = self.seated[1] and self.seated[1].UserId or 0,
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
				alive = p.alive, score = p.score,
			}
		end
		self.rules.snapshot(self, s)
	end
	return s
end

function MiniGame:broadcast()
	Net.sendMany(self.seated, "game:state", self:snapshot())
	self.onStatus(self)
end

function MiniGame:send(kind: string, ...)
	Net.sendMany(self.seated, kind, ...)
end

function MiniGame:toast(key: string, params: { [string]: any }?)
	Net.sendMany(self.seated, "toast", key, params)
end

function MiniGame:armTimer(seconds: number, onExpire: () -> ())
	self.token += 1
	local tok = self.token
	self.deadline = now() + seconds
	task.delay(seconds, function()
		if self.token == tok then
			onExpire()
		end
	end)
end

-------------------------------------------------------------------------------
-- ENTRAR / SALIR
-------------------------------------------------------------------------------
function MiniGame:hasPlayer(player: Player): boolean
	return table.find(self.seated, player) ~= nil
end

function MiniGame:_colorTaken(colorId: string, except: Player?): boolean
	for plr, c in pairs(self.colors) do
		if c == colorId and plr ~= except then
			return true
		end
	end
	return false
end

function MiniGame:join(player: Player)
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

function MiniGame:participantIndex(player: Player): number?
	if not self.participants then
		return nil
	end
	for i, p in ipairs(self.participants) do
		if p.player == player then
			return i
		end
	end
	return nil
end

function MiniGame:leave(player: Player)
	if not table.find(self.seated, player) then
		return
	end
	local i = self:participantIndex(player)
	if i and self.phase == "playing" then
		local p = self.participants[i]
		if p.alive then
			p.alive = false
			p.left = true
			self:toast("PLAYER_LEFT_GAME", { name = p.name })
			self.rules.left(self, i)
		end
	end
	local idx = table.find(self.seated, player)
	if idx then
		table.remove(self.seated, idx)
	end
	self.colors[player] = nil
	if #self.seated == 0 then
		self.size = self.rules.defaultSize -- mesa vacía: vuelve al tamaño normal
	end
	setJump(player, true)
	Net.send(player, "game:close")
	if self.phase == "waiting" or self.phase == "countdown" then
		self:_updateLobby()
	else
		if self.phase == "playing" then
			self:checkLastStanding()
		end
		if self.phase ~= "waiting" then
			self:broadcast()
		end
	end
end

function MiniGame:chooseColor(player: Player, colorId: string)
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
	self:broadcast()
end

-- Solo el primer jugador sentado (el anfitrión) elige el tamaño, antes de empezar
function MiniGame:chooseSize(player: Player, size: number)
	if self.phase ~= "waiting" and self.phase ~= "countdown" then
		return
	end
	if self.seated[1] ~= player or not self.rules.sizes or not table.find(self.rules.sizes, size) then
		return
	end
	self.size = size
	self:broadcast()
end

function MiniGame:_updateLobby()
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
	self:broadcast()
end

-------------------------------------------------------------------------------
-- PARTIDA
-------------------------------------------------------------------------------
function MiniGame:_start()
	local list = {}
	for _, plr in ipairs(self.seated) do
		if PlayerData.get(plr) and plr.Parent then
			table.insert(list, plr)
		end
	end
	if #list < Config.Table.MIN_PLAYERS then
		self.phase = "waiting"
		self:_updateLobby()
		return
	end
	self.matchId += 1
	self.participants = {}
	for _, plr in ipairs(list) do
		local d = PlayerData.get(plr)
		local colorId = self.colors[plr] or "azul"
		local item = Catalog.get("color", colorId)
		table.insert(self.participants, {
			player = plr,
			userId = plr.UserId,
			name = plr.DisplayName,
			colorId = colorId,
			color = item and item.color or Color3.new(0, 0, 0),
			alive = true,
			score = 0,
		})
		d.games += 1
		setJump(plr, false)
	end
	for _, seat in ipairs(self.seats) do
		if not seat.Occupant then
			seat.Disabled = true
		end
	end
	self.phase = "playing"
	self.deadline = 0
	self.message = nil
	self:toast("GAME_START")
	self.rules.setup(self)
	self:broadcast()
end

-- Si solo queda uno en juego, gana él
function MiniGame:checkLastStanding(): boolean
	if self.phase ~= "playing" then
		return false
	end
	local alive = {}
	for _, p in ipairs(self.participants) do
		if p.alive then
			table.insert(alive, p)
		end
	end
	if #alive <= 1 then
		self:finish(self:rankByScore(), alive[1])
		return true
	end
	return false
end

-- Orden por defecto: vivos primero, luego más puntos
function MiniGame:rankByScore()
	local order = table.clone(self.participants)
	table.sort(order, function(a, b)
		if a.alive ~= b.alive then
			return a.alive
		end
		return a.score > b.score
	end)
	return order
end

-- Ganador por puntos entre los vivos (nil si hay empate arriba)
function MiniGame:bestByScore()
	local order = self:rankByScore()
	local first, second = order[1], order[2]
	if not first or not first.alive then
		return order, nil
	end
	if second and second.alive and second.score == first.score then
		return order, nil
	end
	return order, first
end

function MiniGame:finish(order, winner)
	if self.phase ~= "playing" then
		return
	end
	self.phase = "results"
	if self.rules.stop then
		self.rules.stop(self)
	end
	if winner then
		-- el ganador va siempre primero
		local idx = table.find(order, winner)
		if idx then
			table.remove(order, idx)
		end
		table.insert(order, 1, winner)
	end
	local C = Config.MiniCoins
	local n = #self.participants
	local winCoins = math.floor((C.WIN[self.gameId] or 40) * (C.PLAYER_FACTOR[n] or 1) + 0.5)
	local per = C.PER_POINT[self.gameId] or 0
	local results = {}
	for rank, p in ipairs(order) do
		local coins
		if p == winner then
			coins = winCoins
		elseif not winner and p.alive and p.score == order[1].score then
			coins = C.DRAW
		else
			coins = C.LOSE + math.floor(per * p.score)
		end
		if p.left then
			coins = 0
		end
		local d = PlayerData.get(p.player)
		if d and coins > 0 then
			d.gems += coins
		end
		if d then
			if p == winner then
				d.wins += 1
				d.streak += 1
				d.bestStreak = math.max(d.bestStreak, d.streak)
			elseif winner then
				d.streak = 0
			end
			PlayerData.changed(p.player)
		end
		results[rank] = {
			userId = p.userId, name = p.name, colorId = p.colorId, color = p.color,
			score = p.score, coins = coins, winner = (p == winner), out = not p.alive,
		}
	end
	self.message = winner and msg("WINNER", { name = winner.name }) or msg("DRAW")
	if winner and winner.player.Parent then
		Net.send(winner.player, "sound", "win")
	end
	Net.sendMany(self.seated, "game:results", { game = self.gameId, results = results, message = self.message })
	self:armTimer(RESULTS_TIME, function()
		self:_backToLobby()
	end)
	self:broadcast()
end

function MiniGame:_backToLobby()
	self.participants = nil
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
-- ENTRADA
-------------------------------------------------------------------------------
function MiniGame:handle(player: Player, kind: string, a: any, b: any)
	if kind == "color" then
		if type(a) == "string" then
			self:chooseColor(player, a)
		end
		return
	elseif kind == "size" then
		if type(a) == "number" then
			self:chooseSize(player, a)
		end
		return
	end
	if self.phase ~= "playing" then
		return
	end
	local i = self:participantIndex(player)
	if not i or not self.participants[i].alive then
		return
	end
	self.rules.input(self, i, kind, a, b)
end

return MiniGame
