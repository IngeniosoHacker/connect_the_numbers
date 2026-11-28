--[[
	Tienda en tres secciones + pincel y VIP:
	  - Colores: colores lisos, con monedas
	  - Efectos: diseños de línea; los premium (degradados, serpiente) con Robux
	  - Números: formas y rellenos de los números (p. ej. la manzana del tema serpiente)
	Desde la mesa (pantalla de elegir color) se abre en "modo mesa": solo las
	tres secciones, y en Colores el botón es "Usar" (elige ese color en la mesa)
	u "Ocupado" si ya lo tiene otro jugador.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Prices = require(Shared.Prices)
local UI = require(script.Parent.UI)
local L = require(script.Parent.Loc).T
local BoardView = require(script.Parent.BoardView)

local T = UI.THEME
local ShopUI = {}

local send, getProfile
local modal, content, tabsFrame, gemsLabel
local hintLabel
local currentTab = "color"
local tableMode = nil -- { colorState = function() → (miColor, { [colorId] = true }) } en la mesa
local render: () -> () -- se define más abajo (las tarjetas la llaman al cambiar de pestaña)

local TABS = {
	{ id = "color", name = "TAB_COLORS", cats = { "color" }, hint = "SHOP_HINT_COLORS" },
	{ id = "effect", name = "TAB_EFFECTS", cats = { "effect" }, hint = "SHOP_HINT_EFFECTS" },
	{ id = "numbers", name = "TAB_NUMBERS", cats = { "shape", "bg" }, hint = "SHOP_HINT_NUMBERS" },
	{ id = "brush", name = "TAB_BRUSH", lobbyOnly = true },
	{ id = "vip", name = "TAB_VIP", lobbyOnly = true },
}

local function tabInfo(id: string)
	for _, tab in ipairs(TABS) do
		if tab.id == id then
			return tab
		end
	end
	return TABS[1]
end

local function myColor(profile)
	local c = Catalog.get("color", profile.equipped.color)
	return c and c.color or Color3.fromRGB(40, 60, 230)
end

local function preview(category: string, item, profile, parent: Instance)
	local box = UI.new("Frame", {
		Position = UDim2.fromScale(0.1, 0.05), Size = UDim2.fromScale(0.8, 0.5),
		BackgroundColor3 = T.board, Parent = parent,
	})
	UI.corner(box, 8)
	local color = myColor(profile)
	if category == "color" then
		box.BackgroundColor3 = item.color
	elseif category == "shape" then
		BoardView.makeDot(box, 0.5, 0.5, 0.8, "1", color, item.id, profile.equipped.bg)
	elseif category == "bg" then
		BoardView.makeDot(box, 0.5, 0.5, 0.8, "1", color, profile.equipped.shape, item.id)
	elseif category == "effect" then
		local area = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = box,
		})
		UI.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = area })
		local r = BoardView.LineRenderer.new(area, { color = color, w = 0.07, effect = item.id, head = true })
		for k = 0, 20 do
			local x = 0.1 + k * 0.04
			r:add(x, 0.5 + math.sin(k * 0.6) * 0.22)
		end
	end
end

local function itemCard(category: string, item, profile)
	local card = UI.new("Frame", { BackgroundColor3 = T.panel2, Parent = content })
	UI.corner(card, 12)
	preview(category, item, profile, card)
	UI.label({
		Position = UDim2.fromScale(0.05, 0.57), Size = UDim2.fromScale(0.9, 0.14), Text = L(Catalog.nameKey(category, item.id)), Parent = card,
	})
	local owned = Catalog.owns(category, item.id, profile.owned[category], profile.vip)
	local equipped = profile.equipped[category] == item.id
	local text, color, action
	if tableMode and category == "color" and owned then
		-- En la mesa: el color se elige para esta partida (sin repetir el de otro)
		local mine, taken = tableMode.colorState()
		if mine == item.id then
			text, color = L("EQUIPPED"), T.good
		elseif taken[item.id] then
			text, color = L("TAKEN"), T.panel
		else
			text, color = L("USE"), T.accent
			action = function()
				send("game:color", item.id)
			end
		end
	elseif equipped then
		text, color = L("EQUIPPED"), T.good
	elseif owned then
		text, color = L("EQUIP"), T.accent
		action = function()
			send("shop:equip", category, item.id)
		end
	elseif item.vip then
		text, color = L("VIP_ONLY"), T.gold
		action = function()
			currentTab = "vip"
			render()
		end
	elseif item.robux then
		-- Premium: Robux (precio real del Developer Product si está configurado)
		text = L("PRICE_ROBUX", { price = Prices.of({ price = item.robux, productId = item.productId or 0 }) })
		color = T.gold
		action = function()
			send("shop:buyRobux", category, item.id)
		end
	else
		text = "🪙 " .. item.price
		color = profile.gems >= item.price and T.accent or T.panel
		action = function()
			send("shop:buy", category, item.id)
		end
	end
	UI.button({
		Position = UDim2.fromScale(0.08, 0.74), Size = UDim2.fromScale(0.84, 0.2),
		Text = text, BackgroundColor3 = color,
		TextColor3 = color == T.gold and Color3.new(0, 0, 0) or T.text, Parent = card,
	}, action)
	if item.robux then
		UI.new("UIStroke", { Color = T.gold, Thickness = 3, Parent = card }) -- marco dorado = premium
	end
	-- Tema: con qué forma / efecto combina (se compran por separado)
	local matchKey = (item.match and Catalog.nameKey("shape", item.match))
		or (item.matchEffect and Catalog.nameKey("effect", item.matchEffect))
	if matchKey then
		UI.label({
			Position = UDim2.fromScale(0.05, 0.0), Size = UDim2.fromScale(0.9, 0.1),
			Text = L("MATCHES_WITH", { shape = { key = matchKey } }),
			TextColor3 = T.gold, ZIndex = 2, Parent = card,
		})
	end
end

local function renderBrush(profile)
	local card = UI.new("Frame", { BackgroundColor3 = T.panel2, Parent = content })
	UI.corner(card, 12)
	UI.label({
		Position = UDim2.fromScale(0.05, 0.05), Size = UDim2.fromScale(0.9, 0.2),
		Text = L("YOUR_BRUSH", { px = profile.brushPx }), Parent = card,
	})
	local nb = profile.nextBrush
	UI.label({
		Position = UDim2.fromScale(0.05, 0.3), Size = UDim2.fromScale(0.9, 0.25), TextColor3 = T.muted,
		Text = nb and L("BRUSH_HINT") or L("BRUSH_MAXED"), Parent = card,
	})
	if nb then
		-- El siguiente grosor se compra con monedas o con Robux según Config.Brush
		local text = nb.coins and L("BRUSH_BUY_COINS", { px = nb.px, price = nb.coins })
			or L("BRUSH_BUY", { px = nb.px, price = Prices.of(Config.Brush.PRODUCTS[nb.tier]) })
		UI.button({
			Position = UDim2.fromScale(0.08, 0.65), Size = UDim2.fromScale(0.84, 0.25),
			Text = text, BackgroundColor3 = T.gold, TextColor3 = Color3.new(0, 0, 0), Parent = card,
		}, function()
			send(nb.coins and "shop:brushCoins" or "shop:brush", nb.tier)
		end)
	end
end

local function renderVip(profile)
	local card = UI.new("Frame", { BackgroundColor3 = T.panel2, Parent = content })
	UI.corner(card, 12)
	local perks = {
		L("VIP_PERK_BRUSH", { px = Config.Brush.SIZES[Config.Brush.VIP_TIER] }),
		L("VIP_PERK_AUTO", { n = Config.AutoLine.VIP_FREE_PER_MATCH }),
		L("VIP_PERK_COLORS"),
		L("VIP_PERK_FOREVER"),
	}
	UI.label({
		Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, 0.12),
		Text = L("VIP_TITLE"), TextColor3 = T.gold, Parent = card,
	})
	for i, perk in ipairs(perks) do
		UI.label({
			Position = UDim2.fromScale(0.05, 0.15 + (i - 1) * 0.11), Size = UDim2.fromScale(0.9, 0.09),
			Text = perk, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left, Parent = card,
		})
	end
	UI.button({
		Position = UDim2.fromScale(0.15, 0.75), Size = UDim2.fromScale(0.7, 0.17),
		Text = profile.vip and L("VIP_OWNED") or L("VIP_BUY", { price = Prices.pass(Config.VIP.GAMEPASS_ID, Config.VIP.PRICE) }),
		BackgroundColor3 = profile.vip and T.good or T.gold,
		TextColor3 = profile.vip and T.text or Color3.new(0, 0, 0), Parent = card,
	}, function()
		if not profile.vip then
			send("shop:vip")
		end
	end)
end

function render()
	local profile = getProfile()
	if not modal or not modal.Visible or not profile then
		return
	end
	gemsLabel.Text = "🪙 " .. profile.gems
	-- En la mesa solo se ven Colores, Efectos y Números
	local visible = 0
	for _, tab in ipairs(TABS) do
		if not (tableMode and tab.lobbyOnly) then
			visible += 1
		end
	end
	for _, b in ipairs(tabsFrame:GetChildren()) do
		if b:IsA("TextButton") then
			local tab = tabInfo(b.Name)
			b.Visible = not (tableMode and tab.lobbyOnly)
			b.Size = UDim2.new(1 / visible, -6, 1, 0)
			b.BackgroundColor3 = b.Name == currentTab and T.accent or T.panel2
		end
	end
	local info = tabInfo(currentTab)
	hintLabel.Text = info.hint and L(info.hint) or ""
	local layout = content:FindFirstChildOfClass("UIGridLayout")
	UI.clear(content, { layout :: Instance })
	if currentTab == "brush" or currentTab == "vip" then
		layout.CellSize = UDim2.new(1, -10, 0, 280)
		if currentTab == "brush" then
			renderBrush(profile)
		else
			renderVip(profile)
		end
	else
		layout.CellSize = UDim2.fromOffset(150, 190)
		for _, category in ipairs(info.cats or {}) do
			for _, item in ipairs(Catalog.CATEGORIES[category]) do
				itemCard(category, item, profile)
			end
		end
	end
end

function ShopUI.init(gui: ScreenGui, sendFn, profileFn)
	send, getProfile = sendFn, profileFn
	modal = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.75, 0.8), BackgroundColor3 = T.bg, Visible = false, ZIndex = 50, Parent = gui,
	})
	UI.corner(modal, 18)
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(900, 650), Parent = modal })
	UI.label({ Position = UDim2.fromScale(0.03, 0.02), Size = UDim2.fromScale(0.4, 0.08), Text = L("SHOP_TITLE"), TextXAlignment = Enum.TextXAlignment.Left, Parent = modal })
	gemsLabel = UI.label({ Position = UDim2.fromScale(0.5, 0.02), Size = UDim2.fromScale(0.3, 0.08), Text = "", TextColor3 = T.gold, Parent = modal })
	UI.button({
		Position = UDim2.fromScale(0.9, 0.02), Size = UDim2.fromScale(0.07, 0.08), Text = "✕", BackgroundColor3 = T.bad, Parent = modal,
	}, function()
		ShopUI.close()
	end)
	tabsFrame = UI.new("Frame", { Position = UDim2.fromScale(0.03, 0.12), Size = UDim2.fromScale(0.94, 0.08), BackgroundTransparency = 1, Parent = modal })
	UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = tabsFrame })
	for _, tab in ipairs(TABS) do
		UI.button({ Name = tab.id, Size = UDim2.new(1 / #TABS, -6, 1, 0), Text = L(tab.name), Parent = tabsFrame }, function()
			currentTab = tab.id
			render()
		end)
	end
	hintLabel = UI.label({
		Position = UDim2.fromScale(0.03, 0.21), Size = UDim2.fromScale(0.94, 0.05), Text = "",
		TextColor3 = T.muted, Font = Enum.Font.GothamMedium, Parent = modal,
	})
	content = UI.new("ScrollingFrame", {
		Position = UDim2.fromScale(0.03, 0.27), Size = UDim2.fromScale(0.94, 0.7), BackgroundTransparency = 1,
		ScrollBarThickness = 8, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = modal,
	})
	UI.new("UIGridLayout", { CellSize = UDim2.fromOffset(150, 190), CellPadding = UDim2.fromOffset(10, 10), Parent = content })
end

-- opts.tableMode = { colorState = fn } cuando se abre desde la mesa
function ShopUI.open(tab: string?, opts: { tableMode: any? }?)
	tableMode = opts and opts.tableMode or nil
	if tab then
		currentTab = tab
	end
	if tableMode and tabInfo(currentTab).lobbyOnly then
		currentTab = "color"
	end
	modal.Visible = true
	render()
end

function ShopUI.close()
	modal.Visible = false
	tableMode = nil
end

function ShopUI.isTableMode(): boolean
	return modal ~= nil and modal.Visible and tableMode ~= nil
end

function ShopUI.refresh()
	render()
end

return ShopUI
