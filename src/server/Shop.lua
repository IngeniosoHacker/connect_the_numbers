-- Tienda: compras con gemas, equipar, pincel (Robux) y VIP
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Rules = require(Shared.Rules)
local PlayerData = require(script.Parent.PlayerData)
local Monetization = require(script.Parent.Monetization)
local Net = require(script.Parent.Net)

local Shop = {}

function Shop.init()
	Net.on("shop:buy", function(player, category, id)
		local d = PlayerData.get(player)
		local item = type(category) == "string" and type(id) == "string" and Catalog.get(category, id)
		if not d or not item or not item.price then
			return
		end
		if PlayerData.owns(player, category, id) then
			return
		end
		if d.gems < item.price then
			Net.send(player, "toast", "NOT_ENOUGH_COINS")
			return
		end
		d.gems -= item.price
		d.owned[category][id] = true
		d.equipped[category] = id
		Net.send(player, "toast", "BOUGHT_ITEM", { item = { key = Catalog.nameKey(category, id) } })
		Net.send(player, "sound", "buy")
		PlayerData.changed(player)
	end)

	-- Objetos premium del catálogo (degradados, serpiente…): se pagan con Robux
	Net.on("shop:buyRobux", function(player, category, id)
		local d = PlayerData.get(player)
		local item = type(category) == "string" and type(id) == "string" and Catalog.get(category, id)
		if not d or not item or not item.robux or PlayerData.owns(player, category, id) then
			return
		end
		Monetization.prompt(player, item.productId or 0, function()
			d.owned[category][id] = true
			d.equipped[category] = id
			Net.send(player, "toast", "BOUGHT_ITEM", { item = { key = Catalog.nameKey(category, id) } })
			Net.send(player, "sound", "buy")
		end)
	end)

	Net.on("shop:equip", function(player, category, id)
		local d = PlayerData.get(player)
		if not d or type(category) ~= "string" or type(id) ~= "string" then
			return
		end
		if not PlayerData.owns(player, category, id) then
			return
		end
		d.equipped[category] = id
		PlayerData.changed(player)
	end)

	-- Pincel con Robux (para siempre). tier = nivel pedido (o el siguiente)
	Net.on("shop:brush", function(player, tier)
		local d = PlayerData.get(player)
		if not d then
			return
		end
		local current = Rules.effectiveBrushTier(d.brushTier, d.vip)
		local offer = Rules.brushOffer(type(tier) == "number" and tier or current + 1)
		if not offer or not offer.productId or offer.tier <= current then
			return
		end
		Monetization.prompt(player, offer.productId, function()
			d.brushTier = math.max(d.brushTier, offer.tier)
			Net.send(player, "toast", "NEW_BRUSH", { px = offer.px })
		end)
	end)

	-- Pincel con monedas (para siempre)
	Net.on("shop:brushCoins", function(player, tier)
		local d = PlayerData.get(player)
		if not d or type(tier) ~= "number" then
			return
		end
		local offer = Rules.brushOffer(tier)
		if not offer or not offer.coins or offer.tier <= Rules.effectiveBrushTier(d.brushTier, d.vip) then
			return
		end
		if d.gems < offer.coins then
			Net.send(player, "toast", "NOT_ENOUGH_COINS")
			return
		end
		d.gems -= offer.coins
		d.brushTier = math.max(d.brushTier, offer.tier)
		Net.send(player, "toast", "NEW_BRUSH", { px = offer.px })
		Net.send(player, "sound", "buy")
		PlayerData.changed(player)
	end)

	Net.on("shop:vip", function(player)
		Monetization.promptVip(player)
	end)
end

return Shop
