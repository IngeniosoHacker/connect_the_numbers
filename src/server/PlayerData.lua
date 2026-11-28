-- Datos persistentes de cada jugador (DataStore) + leaderstats + envío al cliente
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Strings = require(Shared.Strings)
local Rules = require(Shared.Rules)
local Net = require(script.Parent.Net)

local PlayerData = {}

local profiles: { [Player]: any } = {}
local loaded: { [Player]: BindableEvent } = {}

local store, winsStore
do
	local ok = pcall(function()
		store = DataStoreService:GetDataStore(Config.DATASTORE_NAME)
		winsStore = DataStoreService:GetOrderedDataStore(Config.DATASTORE_NAME .. "_Wins")
	end)
	if not ok then
		warn("[PlayerData] DataStore no disponible (en Studio activa 'Enable Studio Access to API Services'). Los datos no se guardarán.")
	end
end

local function defaultData()
	return {
		gems = 0,
		wins = 0,
		games = 0,
		streak = 0,
		bestStreak = 0,
		brushTier = 1,
		owned = { color = {}, shape = {}, bg = {}, effect = {} },
		equipped = table.clone(Catalog.DEFAULTS),
		tokens = { autoLine = 0, revive = 0 },
		lastSpin = 0,
		receipts = {}, -- PurchaseIds ya entregados (evita duplicados)
	}
end

-- Rellena campos que falten en datos viejos
local function reconcile(data, template)
	for k, v in pairs(template) do
		if data[k] == nil then
			data[k] = if type(v) == "table" then table.clone(v) else v
		elseif type(v) == "table" and type(data[k]) == "table" and k ~= "receipts" then
			reconcile(data[k], v)
		end
	end
	return data
end

local function makeLeaderstats(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	-- Nombres de la lista de jugadores (inglés: son nombres de instancia, no se traducen)
	for _, name in ipairs({ Strings.STAT_WINS, Strings.STAT_STREAK, Strings.STAT_COINS }) do
		local v = Instance.new("IntValue")
		v.Name = name
		v.Parent = ls
	end
	ls.Parent = player
end

local function checkVip(player: Player): boolean
	if RunService:IsStudio() and Config.STUDIO_TEST_VIP then
		return true
	end
	if Config.VIP.GAMEPASS_ID == 0 then
		return false
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, Config.VIP.GAMEPASS_ID)
	end)
	return ok and owns == true
end

PlayerData.winsStore = winsStore

function PlayerData.load(player: Player)
	local data
	if store then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return store:GetAsync("u_" .. player.UserId)
			end)
			if ok then
				data = result
				break
			end
			task.wait(attempt)
		end
	end
	data = reconcile(data or defaultData(), defaultData())
	data.vip = checkVip(player) -- no se guarda: se comprueba en cada entrada
	profiles[player] = data
	makeLeaderstats(player)
	PlayerData.changed(player)
	if loaded[player] then
		loaded[player]:Fire()
	end
end

-- Espera a que el perfil esté cargado (o nil si el jugador se fue)
function PlayerData.get(player: Player, wait: boolean?)
	if profiles[player] or not wait then
		return profiles[player]
	end
	local ev = loaded[player] or Instance.new("BindableEvent")
	loaded[player] = ev
	local deadline = os.clock() + 15
	while not profiles[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
	return profiles[player]
end

function PlayerData.save(player: Player)
	local data = profiles[player]
	if not data or not store then
		return
	end
	local copy = table.clone(data)
	copy.vip = nil
	-- Limita el historial de recibos
	while #copy.receipts > 60 do
		table.remove(copy.receipts, 1)
	end
	pcall(function()
		store:SetAsync("u_" .. player.UserId, copy)
	end)
	if winsStore then
		pcall(function()
			winsStore:SetAsync(tostring(player.UserId), data.wins)
		end)
	end
end

-- Lo que el cliente necesita saber de su perfil
function PlayerData.public(player: Player)
	local d = profiles[player]
	if not d then
		return nil
	end
	return {
		gems = d.gems,
		wins = d.wins,
		streak = d.streak,
		bestStreak = d.bestStreak,
		vip = d.vip,
		brushTier = d.brushTier,
		brushPx = Rules.brushPx(d.brushTier, d.vip),
		nextBrush = Rules.nextBrush(d.brushTier, d.vip),
		owned = d.owned,
		equipped = d.equipped,
		tokens = d.tokens,
		nextSpin = d.lastSpin + Config.Spin.COOLDOWN,
	}
end

function PlayerData.changed(player: Player)
	local d = profiles[player]
	if not d then
		return
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		(ls:FindFirstChild(Strings.STAT_WINS) :: IntValue).Value = d.wins;
		(ls:FindFirstChild(Strings.STAT_STREAK) :: IntValue).Value = d.streak;
		(ls:FindFirstChild(Strings.STAT_COINS) :: IntValue).Value = d.gems
	end
	Net.send(player, "profile", PlayerData.public(player))
end

-- Monedas (se guardan en el campo "gems" para no romper el DataStore)
function PlayerData.addCoins(player: Player, amount: number)
	local d = profiles[player]
	if d and amount > 0 then
		d.gems += amount
		PlayerData.changed(player)
	end
end

function PlayerData.owns(player: Player, category: string, id: string): boolean
	local d = profiles[player]
	if not d then
		return false
	end
	return Catalog.owns(category, id, d.owned[category], d.vip)
end

function PlayerData.setVip(player: Player)
	local d = profiles[player]
	if d then
		d.vip = true
		PlayerData.changed(player)
	end
end

function PlayerData.init()
	Players.PlayerAdded:Connect(PlayerData.load)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(PlayerData.load, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		PlayerData.save(player)
		profiles[player] = nil
		loaded[player] = nil
	end)
	game:BindToClose(function()
		for player in pairs(profiles) do
			task.spawn(PlayerData.save, player)
		end
		task.wait(3)
	end)
	task.spawn(function()
		while true do
			task.wait(120)
			for player in pairs(profiles) do
				task.spawn(PlayerData.save, player)
			end
		end
	end)
	Net.on("hello", function(player)
		PlayerData.changed(player)
	end)
end

return PlayerData
