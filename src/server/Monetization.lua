-- Compras con Robux: Developer Products escalonados + Game Pass VIP
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local PlayerData = require(script.Parent.PlayerData)
local Net = require(script.Parent.Net)

local Monetization = {}

type Pending = { productId: number, onGrant: () -> () }
local pending: { [Player]: Pending } = {}
-- Entrega por defecto de cada producto (si la compra llega sin contexto, p. ej. tras reiniciar)
local staticHandlers: { [number]: (Player) -> () } = {}

local function simulate(): boolean
	return RunService:IsStudio() and Config.STUDIO_SIMULATE_PURCHASES
end

-- Pide al jugador comprar un producto. onGrant se ejecuta cuando Roblox confirma el pago.
-- onGrant debe encargarse de entregar algo aunque el contexto haya cambiado.
function Monetization.prompt(player: Player, productId: number, onGrant: () -> ())
	if productId == 0 then
		if simulate() then
			Net.send(player, "toast", "PURCHASE_SIMULATED")
			task.defer(function()
				onGrant()
				PlayerData.changed(player)
			end)
		else
			Net.send(player, "toast", "PRODUCT_NOT_SET")
		end
		return
	end
	pending[player] = { productId = productId, onGrant = onGrant }
	MarketplaceService:PromptProductPurchase(player, productId)
end

function Monetization.promptVip(player: Player)
	local d = PlayerData.get(player)
	if not d or d.vip then
		return
	end
	if Config.VIP.GAMEPASS_ID == 0 then
		if simulate() then
			Net.send(player, "toast", "VIP_SIMULATED")
			PlayerData.setVip(player)
		else
			Net.send(player, "toast", "VIP_NOT_SET")
		end
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, Config.VIP.GAMEPASS_ID)
end

local function registerStatic()
	for tier, product in pairs(Config.Brush.PRODUCTS) do
		if product.productId ~= 0 then
			staticHandlers[product.productId] = function(player)
				local d = PlayerData.get(player)
				d.brushTier = math.max(d.brushTier, tier)
			end
		end
	end
	for _, product in ipairs(Config.AutoLine.PRODUCTS) do
		if product.productId ~= 0 then
			staticHandlers[product.productId] = function(player)
				local d = PlayerData.get(player)
				d.tokens.autoLine += 1
			end
		end
	end
	-- Objetos premium del catálogo: la compra los desbloquea para siempre
	for category, list in pairs(Catalog.CATEGORIES) do
		for _, item in ipairs(list) do
			if item.robux and (item.productId or 0) ~= 0 then
				staticHandlers[item.productId] = function(player)
					local d = PlayerData.get(player)
					d.owned[category][item.id] = true
				end
			end
		end
	end
	for _, product in ipairs(Config.Revive.PRODUCTS) do
		if product.productId ~= 0 then
			staticHandlers[product.productId] = function(player)
				local d = PlayerData.get(player)
				d.tokens.revive += 1
			end
		end
	end
end

function Monetization.init()
	registerStatic()

	MarketplaceService.ProcessReceipt = function(info)
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local d = PlayerData.get(player, true)
		if not d then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if table.find(d.receipts, info.PurchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end

		local ok, err
		local p = pending[player]
		if p and p.productId == info.ProductId then
			pending[player] = nil
			ok, err = pcall(p.onGrant)
		else
			local h = staticHandlers[info.ProductId]
			if h then
				ok, err = pcall(h, player)
			else
				ok, err = false, "producto desconocido " .. tostring(info.ProductId)
			end
		end
		if not ok then
			warn("[Monetization] " .. tostring(err))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		table.insert(d.receipts, info.PurchaseId)
		PlayerData.changed(player)
		task.spawn(PlayerData.save, player)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
		if purchased then
			return
		end
		local player = Players:GetPlayerByUserId(userId)
		if player and pending[player] and pending[player].productId == productId then
			pending[player] = nil
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if purchased and passId == Config.VIP.GAMEPASS_ID then
			PlayerData.setVip(player)
			Net.send(player, "toast", "VIP_NOW")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)
end

return Monetization
