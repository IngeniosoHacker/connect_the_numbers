--[[
	CATÁLOGO DE PERSONALIZACIÓN

	El nombre visible de cada objeto está en Strings: ITEM_<CATEGORÍA>_<ID>
	(p. ej. ITEM_COLOR_AZUL). Si añades un objeto, añade también su texto
	en src/shared/Strings.lua y en localization/es.lua.

	price  = coste en monedas (nil = no se vende con monedas)
	robux  = objeto PREMIUM: se compra con Robux (precio de respaldo en R$) y
	         productId = su Developer Product (0 = compra simulada en Studio).
	         Se guarda igual que los demás: owned[categoría][id] = true.
	match / matchEffect = con qué forma / efecto combina (para formar un tema;
	         se compran por separado)
	default = true → todos lo tienen gratis
	vip     = true → solo con el pase VIP

	Las formas usan una imagen blanca (se tiñe por código). Sube las PNG de la
	carpeta "imagenes_formas" a Roblox y pega aquí el ID ("rbxassetid://...").
	Si una forma no tiene imagen todavía, se dibuja como círculo.
]]

local Catalog = {}

Catalog.COLORS = {
	{ id = "azul", color = Color3.fromRGB(40, 60, 230), default = true },
	{ id = "rosa", color = Color3.fromRGB(240, 60, 230), default = true },
	{ id = "verde", color = Color3.fromRGB(30, 170, 70), default = true },
	{ id = "naranja", color = Color3.fromRGB(240, 140, 20), default = true },
	{ id = "rojo", color = Color3.fromRGB(215, 35, 35), price = 100 },
	{ id = "morado", color = Color3.fromRGB(130, 50, 200), price = 100 },
	{ id = "cian", color = Color3.fromRGB(20, 180, 200), price = 100 },
	{ id = "amarillo", color = Color3.fromRGB(230, 200, 0), price = 150 },
	{ id = "cafe", color = Color3.fromRGB(130, 80, 40), price = 150 },
	{ id = "lima", color = Color3.fromRGB(140, 220, 20), price = 200 },
	{ id = "turquesa", color = Color3.fromRGB(0, 150, 130), price = 200 },
	{ id = "gris", color = Color3.fromRGB(110, 110, 120), price = 250 },
	{ id = "dorado", color = Color3.fromRGB(212, 160, 30), vip = true },
	{ id = "negro", color = Color3.fromRGB(20, 20, 25), vip = true },
	{ id = "neonrosa", color = Color3.fromRGB(255, 20, 147), vip = true },
	{ id = "plata", color = Color3.fromRGB(170, 175, 190), vip = true },
}

Catalog.SHAPES = {
	{ id = "circle", image = "", default = true },
	{ id = "hexagon", image = "", price = 250 },
	{ id = "star", image = "", price = 300 },
	{ id = "heart", image = "", price = 300 },
	{ id = "cloud", image = "", price = 400 },
	{ id = "cat", image = "", price = 500 },
	{ id = "snake", image = "", price = 600 },
	{ id = "caterpillar", image = "", price = 600 },
	-- Tema serpiente: la serpiente (efecto premium) "come" manzanas
	{ id = "apple", image = "", price = 350, matchEffect = "snake" },
}

-- Fondo (relleno) de la forma que contiene el número
Catalog.BACKGROUNDS = {
	{ id = "white", color = Color3.fromRGB(255, 255, 255), default = true },
	{ id = "cream", color = Color3.fromRGB(255, 244, 214), price = 100 },
	{ id = "sky", color = Color3.fromRGB(200, 230, 255), price = 100 },
	{ id = "mint", color = Color3.fromRGB(205, 250, 220), price = 100 },
	{ id = "black", color = Color3.fromRGB(25, 25, 30), price = 200 },
	{
		id = "sunset", price = 400,
		gradient = { Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 90, 120) },
	},
	{
		id = "rainbow", price = 600,
		gradient = {
			Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 200, 60), Color3.fromRGB(90, 220, 90),
			Color3.fromRGB(70, 160, 255), Color3.fromRGB(180, 90, 255),
		},
	},
}

-- Efectos de línea. "match" = forma con la que combina (se venden por separado)
Catalog.EFFECTS = {
	{ id = "solid", default = true },
	{ id = "dots", price = 300 },
	{ id = "neon", price = 500 },
	{ id = "rainbow", price = 800, match = "cloud" },
	-- PREMIUM (Robux): degradados y la serpiente
	{ id = "grad_sunset", robux = 49, productId = 0, gradient = { Color3.fromRGB(255, 190, 60), Color3.fromRGB(255, 80, 140) } },
	{ id = "grad_ocean", robux = 49, productId = 0, gradient = { Color3.fromRGB(60, 230, 220), Color3.fromRGB(70, 90, 255) } },
	{ id = "grad_candy", robux = 49, productId = 0, gradient = { Color3.fromRGB(255, 130, 200), Color3.fromRGB(150, 110, 255) } },
	{ id = "snake", robux = 99, productId = 0, match = "apple" },
	{ id = "caterpillar", price = 1000, match = "caterpillar" },
}

Catalog.CATEGORIES = {
	color = Catalog.COLORS,
	shape = Catalog.SHAPES,
	bg = Catalog.BACKGROUNDS,
	effect = Catalog.EFFECTS,
}

Catalog.DEFAULTS = { color = "azul", shape = "circle", bg = "white", effect = "solid" }

-- Clave de Strings con el nombre visible del objeto
function Catalog.nameKey(category: string, id: string): string
	return string.upper("ITEM_" .. category .. "_" .. id)
end

function Catalog.get(category: string, id: string)
	local list = Catalog.CATEGORIES[category]
	if not list then
		return nil
	end
	for _, item in ipairs(list) do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- owned: tabla { [id] = true } de lo comprado; vip: si tiene el pase
function Catalog.owns(category: string, id: string, owned: { [string]: boolean }?, vip: boolean): boolean
	local item = Catalog.get(category, id)
	if not item then
		return false
	end
	if item.default then
		return true
	end
	if item.vip then
		return vip
	end
	return owned ~= nil and owned[id] == true
end

return Catalog
