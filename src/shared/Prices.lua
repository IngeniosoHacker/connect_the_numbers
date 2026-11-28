--[[
	Precios en vivo: lee el precio real del producto desde Roblox (GetProductInfo)
	para que funcionen Price Optimization y Regional Pricing (que no pueden
	cambiar precios escritos a mano). Mientras no hay respuesta, usa el de Config.
]]
local MarketplaceService = game:GetService("MarketplaceService")

local Prices = {}
local cache: { [string]: number } = {}
local pending: { [string]: boolean } = {}

local function fetch(key: string, id: number, infoType: Enum.InfoType)
	if pending[key] then
		return
	end
	pending[key] = true
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, infoType)
		end)
		if ok and info and type(info.PriceInRobux) == "number" then
			cache[key] = info.PriceInRobux
		else
			pending[key] = nil -- se reintentará en la próxima consulta
		end
	end)
end

-- product = { price = n, productId = id }
function Prices.of(product): number
	if not product then
		return 0
	end
	local id = product.productId
	if not id or id == 0 then
		return product.price
	end
	local key = "p" .. id
	if cache[key] then
		return cache[key]
	end
	fetch(key, id, Enum.InfoType.Product)
	return product.price
end

function Prices.pass(passId: number, fallback: number): number
	if passId == 0 then
		return fallback
	end
	local key = "g" .. passId
	if cache[key] then
		return cache[key]
	end
	fetch(key, passId, Enum.InfoType.GamePass)
	return fallback
end

return Prices
