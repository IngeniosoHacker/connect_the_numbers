-- Reglas compartidas entre servidor y cliente (precios escalonados, pincel)
local Config = require(script.Parent.Config)

local Rules = {}

-- Nivel de pincel efectivo (el VIP arranca en un nivel más fino)
function Rules.effectiveBrushTier(brushTier: number, vip: boolean): number
	local t = brushTier
	if vip then
		t = math.max(t, Config.Brush.VIP_TIER)
	end
	return math.clamp(t, 1, #Config.Brush.SIZES)
end

function Rules.brushPx(brushTier: number, vip: boolean): number
	return Config.Brush.SIZES[Rules.effectiveBrushTier(brushTier, vip)]
end

-- Cómo se compra un nivel: { tier, px, coins? , price?, productId? } o nil
function Rules.brushOffer(tier: number)
	local px = Config.Brush.SIZES[tier]
	local coins = Config.Brush.COINS[tier]
	local product = Config.Brush.PRODUCTS[tier]
	if not px or (not coins and not product) then
		return nil
	end
	return {
		tier = tier, px = px, coins = coins,
		price = product and product.price, productId = product and product.productId,
	}
end

-- Siguiente pincel a la venta (o nil si ya tiene el más fino)
function Rules.nextBrush(brushTier: number, vip: boolean)
	return Rules.brushOffer(Rules.effectiveBrushTier(brushTier, vip) + 1)
end

-- Producto escalonado: la compra n.º "count + 1" en esta partida
local function tiered(list, count: number)
	return list[math.min(count + 1, #list)]
end

function Rules.autoLineProduct(boughtThisMatch: number)
	return tiered(Config.AutoLine.PRODUCTS, boughtThisMatch)
end

function Rules.reviveProduct(boughtThisMatch: number)
	return tiered(Config.Revive.PRODUCTS, boughtThisMatch)
end

return Rules
