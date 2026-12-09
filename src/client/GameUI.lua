--[[
	Pantalla de la mesa: aparece al sentarse.
	  - Antes de empezar: elegir color y esperar.
	  - En partida: tablero, turnos, revivir y resultados.
]]
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Rules = require(Shared.Rules)
local Prices = require(Shared.Prices)
local BonusFx = require(script.Parent.BonusFx)
local UI = require(script.Parent.UI)
local BoardView = require(script.Parent.BoardView)
local Loupe = require(script.Parent.Loupe)
local ShopUI = require(script.Parent.ShopUI)
local Loc = require(script.Parent.Loc)
local L = Loc.T

local player = Players.LocalPlayer
local T = UI.THEME
local TABLE_KRAFT = Color3.fromRGB(200, 156, 106) -- = Paper.COLORS.kraft de las mesas 3D (cartón)
local PAGE = Color3.fromRGB(248, 246, 238) -- hoja de cuaderno (suelo del mundo de papel)
local PAGE_LINE = Color3.fromRGB(160, 198, 236)
local PAGE_MARGIN = Color3.fromRGB(236, 112, 112)
local EMPTY_MARKER = Color3.fromRGB(200, 200, 210) -- rotulador de un asiento vacío
local POINT_SPACING = 0.005

local GameUI = {}

local send: (string, ...any) -> ()
local getProfile: () -> any
local gui, root, board, topLabel, listFrame, sidePanel, brushLabel, coinsLabel
local coinsInFlight = 0 -- monedas de bonus que aún vuelan hacia el contador
local picker, pickerGrid, pickerTitle, levelRow, levelHint, levelBadge
local tabletop, tableMarkers, tableKey, leaveButton
local leaveArmed = 0 -- hora hasta la que vale el segundo toque de "salir"
local pickerMine, pickerTaken = nil, {} -- mi color y los ocupados (para la tienda en modo mesa)
local tray, trayRows = nil, {} -- bandeja de rotuladores (grosor de línea)
local wantTier: number? = nil -- rotulador comprado que se elegirá al llegar el perfil
local coinArmed = { tier = 0, untilT = 0 } -- compra con monedas: hace falta un segundo toque
local INK = Color3.fromRGB(80, 70, 130)

-- Abre la tienda desde la mesa: Colores / Efectos / Números
local function openMore(tab: string)
	ShopUI.open(tab, {
		tableMode = {
			colorState = function()
				return pickerMine, pickerTaken
			end,
		},
	})
end
local reviveModal, resultsModal
local state = nil
local stateMessage = "" -- state.message ya traducido (se recalcula en setState)
local topCacheKey, topCacheText = nil, ""
local reviveOffer = nil
local drawing = false
local drawInput: Enum.UserInputType? = nil -- con qué se está dibujando (dedo o ratón)
local lastSent = nil
local loupe -- lupa para móvil (Loupe.lua)

local function now()
	return workspace:GetServerTimeNow()
end

local function myIndex()
	if not state or not state.players then
		return nil
	end
	for i, p in ipairs(state.players) do
		if p.userId == player.UserId then
			return i
		end
	end
	return nil
end

local function isMyTurn()
	return state ~= nil and state.phase == "playing" and state.turnUserId == player.UserId
end

-------------------------------------------------------------------------------
-- CONSTRUCCIÓN
-------------------------------------------------------------------------------
local function buildPicker()
	picker = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.7), BackgroundColor3 = T.panel, ZIndex = 20, Parent = board.frame,
	})
	UI.corner(picker, 16)
	pickerTitle = UI.label({
		Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, 0.12),
		Text = L("PICK_COLOR"), ZIndex = 21, Parent = picker,
	})
	-- Nivel: lo elige el primer jugador sentado; los demás solo lo ven
	levelHint = UI.label({
		Position = UDim2.fromScale(0.05, 0.16), Size = UDim2.fromScale(0.28, 0.08),
		Text = "", TextColor3 = T.muted, ZIndex = 21, Parent = picker,
	})
	levelRow = UI.new("Frame", {
		Position = UDim2.fromScale(0.35, 0.155), Size = UDim2.fromScale(0.6, 0.09),
		BackgroundTransparency = 1, ZIndex = 21, Parent = picker,
	})
	UI.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = levelRow,
	})
	for i, lv in ipairs(Config.Levels.LIST) do
		UI.button({
			Name = lv.id, LayoutOrder = i, Size = UDim2.new(1 / #Config.Levels.LIST, -6, 1, 0),
			Text = L("LEVEL_" .. string.upper(lv.id)), BackgroundColor3 = lv.color, ZIndex = 22, Parent = levelRow,
		}, function()
			if state and state.hostUserId == player.UserId then
				send("game:level", lv.id)
			end
		end)
	end
	pickerGrid = UI.new("ScrollingFrame", {
		Position = UDim2.fromScale(0.05, 0.28), Size = UDim2.fromScale(0.9, 0.56),
		BackgroundTransparency = 1, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ZIndex = 21, Parent = picker,
	})
	UI.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(70, 70), CellPadding = UDim2.fromOffset(10, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = pickerGrid,
	})
	UI.button({
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.73, 0.96),
		Size = UDim2.fromScale(0.42, 0.1), Text = L("MORE_OPTIONS"), BackgroundColor3 = T.gold,
		TextColor3 = Color3.new(0, 0, 0), ZIndex = 21, Parent = picker,
	}, function()
		openMore("color")
	end)
	UI.button({
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.27, 0.96),
		Size = UDim2.fromScale(0.42, 0.1), Text = L("LEAVE_TABLE"), BackgroundColor3 = T.bad,
		ZIndex = 21, Parent = picker,
	}, function()
		send("game:leave") -- el servidor levanta al jugador del asiento
	end)
end

-------------------------------------------------------------------------------
-- BANDEJA DE ROTULADORES (cambiar el grosor de la línea durante la partida)
-- Un rotulador por grosor (Config.Brush.SIZES), dibujado con su grosor real:
--   resaltado = el que usas · color normal = desbloqueado · gris = bloqueado
-------------------------------------------------------------------------------
local renderTray: () -> () -- se define más abajo

local function trayTap(tier: number)
	local profile = getProfile()
	if not profile or not state then
		return
	end
	local row = trayRows[tier]
	if row.unlocked then
		local me = myIndex()
		local inGame = state.phase == "playing" or state.phase == "revive"
		if me and inGame and not drawing and state.players[me].tier ~= tier then
			send("game:brush", tier)
		end
		return
	end
	local offer = Rules.brushOffer(tier)
	if not offer then
		return
	end
	if offer.coins then
		-- Monedas: el primer toque avisa del precio, el segundo compra
		if coinArmed.tier == tier and os.clock() < coinArmed.untilT then
			coinArmed.tier = 0
			wantTier = tier
			send("shop:brushCoins", tier)
		else
			coinArmed.tier, coinArmed.untilT = tier, os.clock() + 3
			task.delay(3.1, function()
				renderTray()
			end)
		end
		renderTray()
	else
		wantTier = tier
		send("shop:brush", tier) -- Robux: Roblox ya muestra su propia confirmación
	end
end

local function buildTray()
	tray = UI.new("Frame", {
		Name = "MarkerTray", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 20),
		Size = UDim2.new(0.16, 0, 0.58, 0), BackgroundColor3 = Color3.fromRGB(242, 230, 208),
		ZIndex = 4, Parent = root,
	})
	UI.corner(tray, 16)
	UI.new("UIStroke", { Color = Color3.fromRGB(215, 195, 165), Thickness = 3, Parent = tray })
	UI.label({
		Position = UDim2.fromScale(0.06, 0.01), Size = UDim2.fromScale(0.88, 0.1),
		Text = L("MARKERS_TITLE"), TextColor3 = INK, ZIndex = 5, Parent = tray,
	})
	local n = #Config.Brush.SIZES
	for tier, px in ipairs(Config.Brush.SIZES) do
		local h = 0.86 / n
		local row = UI.new("TextButton", {
			Name = "Tier" .. tier, Text = "", AutoButtonColor = false, AutoLocalize = false,
			Position = UDim2.fromScale(0.05, 0.12 + (tier - 1) * h), Size = UDim2.fromScale(0.9, h - 0.015),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 5, Parent = tray,
		})
		UI.corner(row, 10)
		-- Cuerpo del rotulador: grosor proporcional al de la línea
		local body = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.32),
			Size = UDim2.new(0.86, 0, 0, 6 + px * 1.6), BorderSizePixel = 0, ZIndex = 6, Parent = row,
		})
		UI.round(body)
		local cap = UI.new("Frame", {
			Position = UDim2.fromScale(0.76, 0), Size = UDim2.fromScale(0.24, 1),
			BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 7, Parent = body,
		})
		UI.round(cap)
		local stroke = UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Enabled = false, Parent = body })
		local label = UI.label({
			Position = UDim2.fromScale(0, 0.58), Size = UDim2.fromScale(1, 0.4),
			Text = "", TextColor3 = INK, ZIndex = 6, Parent = row,
		})
		row.Activated:Connect(function()
			trayTap(tier)
		end)
		trayRows[tier] = { row = row, body = body, cap = cap, stroke = stroke, label = label, unlocked = tier == 1 }
	end
end

function renderTray()
	local profile = getProfile()
	if not tray or not state or not profile then
		return
	end
	local owned = Rules.effectiveBrushTier(profile.brushTier, profile.vip)
	local me = myIndex()
	local p = me and state.players[me]
	local maxTier = math.max(owned, p and p.matchTier or 1)
	local current = p and p.tier or owned
	-- Mi color: el de la partida o el elegido en la mesa
	local color = p and p.color
	if not color then
		local c = Catalog.get("color", pickerMine or profile.equipped.color)
		color = c and c.color or T.accent
	end
	for tier, r in ipairs(trayRows) do
		local px = Config.Brush.SIZES[tier]
		r.unlocked = tier <= maxTier
		local selected = tier == current
		r.row.BackgroundTransparency = selected and 0.35 or 1
		r.stroke.Enabled = selected
		r.body.BackgroundColor3 = r.unlocked and color or Color3.fromRGB(185, 185, 195)
		r.body.BackgroundTransparency = r.unlocked and 0 or 0.35
		r.cap.BackgroundTransparency = r.unlocked and 0 or 0.5
		if r.unlocked then
			r.label.Text = (selected and "✓ " or "") .. L("MARKER_PX", { px = px })
		else
			local offer = Rules.brushOffer(tier)
			if offer and offer.coins then
				local armed = coinArmed.tier == tier and os.clock() < coinArmed.untilT
				UI.setMoney(r.label, armed and L("MARKER_CONFIRM", { price = offer.coins })
					or L("MARKER_LOCKED_COINS", { price = offer.coins }))
			elseif offer then
				UI.setMoney(r.label, L("MARKER_LOCKED_ROBUX", { price = Prices.of(Config.Brush.PRODUCTS[tier]) }))
			else
				r.label.Text = "🔒"
			end
		end
	end
end

local function buildRevive()
	reviveModal = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.75, 0.6), BackgroundColor3 = T.bg, Visible = false, ZIndex = 30, Parent = board.frame,
	})
	UI.corner(reviveModal, 18)
	UI.new("UIStroke", { Color = T.gold, Thickness = 3, Parent = reviveModal })
end

local function buildResults()
	resultsModal = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.7), BackgroundColor3 = T.bg, Visible = false, ZIndex = 30, Parent = board.frame,
	})
	UI.corner(resultsModal, 18)
end

function GameUI.init(parentGui: ScreenGui, sendFn, profileFn)
	send = sendFn
	getProfile = profileFn
	gui = parentGui

	root = UI.new("Frame", {
		Name = "GameScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.bg,
		BorderSizePixel = 0, Active = true, Visible = false, Parent = gui,
	})
	-- Fondo: hoja de cuaderno con renglones y margen rojo, como el suelo del parque
	root.BackgroundColor3 = PAGE
	local ruled = UI.new("Frame", {
		Name = "Ruled", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = root,
	})
	for k = 1, 23 do
		UI.new("Frame", {
			Position = UDim2.fromScale(0, k / 24), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = PAGE_LINE,
			BorderSizePixel = 0, ZIndex = 0, Parent = ruled,
		})
	end
	for _, x in ipairs({ 0.055, 0.06 }) do
		UI.new("Frame", {
			Position = UDim2.fromScale(x, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = PAGE_MARGIN,
			BorderSizePixel = 0, ZIndex = 0, Parent = ruled,
		})
	end
	topLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.64, 0, 0, 34), Text = "", BackgroundTransparency = 0.2, BackgroundColor3 = T.bg,
		ZIndex = 5, Parent = root,
	})
	UI.corner(topLabel, 17)
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = topLabel })

	-- Salir de la mesa (siempre visible). En partida pide un segundo toque,
	-- porque salir cuenta como quedar eliminado.
	leaveButton = UI.button({
		Position = UDim2.new(0, 10, 0, 8), Size = UDim2.new(0.13, 0, 0, 34),
		Text = L("LEAVE_SHORT"), BackgroundColor3 = T.bad, ZIndex = 5, Parent = root,
	}, function()
		local inGame = state and (state.phase == "playing" or state.phase == "revive")
		if inGame and os.clock() > leaveArmed then
			leaveArmed = os.clock() + 3
			leaveButton.Text = L("LEAVE_CONFIRM")
			task.delay(3, function()
				if os.clock() >= leaveArmed then
					leaveButton.Text = L("LEAVE_SHORT")
				end
			end)
			return
		end
		leaveArmed = 0
		leaveButton.Text = L("LEAVE_SHORT")
		send("game:leave")
	end)
	-- Indicador de nivel (arriba a la derecha), visible antes y durante la partida
	levelBadge = UI.label({
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.new(0.13, 0, 0, 34), BackgroundTransparency = 0, Text = "", ZIndex = 5, Parent = root,
	})
	UI.corner(levelBadge, 10)

	local boardHolder = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 40, 0.5, 20),
		Size = UDim2.new(0.62, 0, 1, -70), BackgroundTransparency = 1, Parent = root,
	})
	-- La mesa vista desde arriba, debajo de la hoja (se ajusta en renderTabletop)
	tabletop = UI.new("Frame", {
		Name = "Tabletop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = TABLE_KRAFT, BorderSizePixel = 0, ZIndex = 0, Parent = boardHolder,
	})
	UI.new("UIAspectRatioConstraint", { Name = "Aspect", Parent = tabletop })
	UI.new("UICorner", { Name = "Corner", Parent = tabletop })
	UI.new("UIStroke", { Name = "Rim", Thickness = 12, Parent = tabletop })
	tableMarkers = UI.new("Frame", {
		Name = "Markers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = tabletop,
	})
	board = BoardView.new(boardHolder)
	loupe = Loupe.new(root, board)

	sidePanel = UI.new("Frame", {
		Position = UDim2.new(0, 10, 0, 50), Size = UDim2.new(0.17, 0, 1, -60),
		BackgroundTransparency = 1, ZIndex = 3, Parent = root, -- por encima de la mesa
	})
	listFrame = UI.new("Frame", { Size = UDim2.fromScale(1, 0.6), BackgroundTransparency = 1, Parent = sidePanel })
	UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = listFrame })

	-- Contador de monedas en la mesa (el HUD del lobby se oculta en partida)
	coinsLabel = UI.label({
		Position = UDim2.fromScale(0, 0.64), Size = UDim2.fromScale(1, 0.08), Text = "🪙 0",
		BackgroundTransparency = 0.2, BackgroundColor3 = T.bg, TextColor3 = T.gold, ZIndex = 4, Parent = sidePanel,
	})
	UI.corner(coinsLabel, 10)
	UI.new("UIPadding", {
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
		Parent = coinsLabel,
	})
	brushLabel = UI.label({
		Position = UDim2.fromScale(0, 0.8), Size = UDim2.fromScale(1, 0.06),
		Text = "", TextColor3 = Color3.fromRGB(80, 70, 130), Parent = sidePanel, -- oscuro: el fondo ahora es claro
	})

	buildPicker()
	buildRevive()
	buildResults()
	buildTray()
	brushLabel.Visible = false -- el grosor ahora se ve en la bandeja de rotuladores

	-- Entrada del jugador (mouse o dedo)
	UserInputService.InputBegan:Connect(function(input)
		if not root.Visible or drawing or not isMyTurn() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local x, y = board:toBoard(input.Position)
		local me = myIndex()
		local best, bestDist = nil, state.R * 1.5
		for _, d in ipairs(state.dots) do
			if d.owner == me and not d.connected then
				local dist = math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2)
				if dist < bestDist then
					best, bestDist = d, dist
				end
			end
		end
		if best then
			drawing = true
			drawInput = input.UserInputType
			lastSent = { best.x, best.y }
			send("game:start", best.id)
			if loupe:wants(input.UserInputType) then
				loupe:show(input.Position, x, y, state.players[me].color)
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not drawing then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local x, y = board:toBoard(input.Position)
		if drawInput and loupe:wants(drawInput) then
			loupe:show(input.Position, x, y)
		end
		local dx, dy = x - lastSent[1], y - lastSent[2]
		if dx * dx + dy * dy < POINT_SPACING * POINT_SPACING then
			return
		end
		lastSent = { x, y }
		send("game:point", x, y)
	end)
	UserInputService.InputEnded:Connect(function(input)
		if drawing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			drawing = false
			loupe:hide()
			send("game:release")
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not root.Visible or not state then
			return
		end
		-- Solo se traduce de nuevo cuando cambia el estado o el segundo
		local left = (state.deadline and state.deadline > 0) and math.max(0, math.ceil(state.deadline - now())) or -1
		local cacheKey = stateMessage .. "|" .. state.phase .. "|" .. left .. "|" .. tostring(isMyTurn())
		if cacheKey ~= topCacheKey then
			topCacheKey = cacheKey
			local text = stateMessage
			if left >= 0 then
				if state.phase == "countdown" then
					text = text .. "  ·  " .. L("STARTS_IN", { n = left })
				elseif state.phase == "playing" then
					if isMyTurn() then
						text = L("YOUR_TURN")
					end
					text = text .. "  ⏱ " .. left
				elseif state.phase == "revive" then
					text = text .. "  ⏱ " .. left
				end
			end
			topCacheText = text
		end
		topLabel.Text = topCacheText
		if reviveModal.Visible and reviveOffer then
			local timer = reviveModal:FindFirstChild("Timer")
			if timer then
				timer.Text = "⏱ " .. math.max(0, math.ceil(reviveOffer.deadline - now()))
			end
		end
	end)
end

-------------------------------------------------------------------------------
-- ACTUALIZACIÓN
-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
-- MESA VISTA DESDE ARRIBA (fondo de la pantalla de juego)
-- Igual que la mesa del parque: tablero crema con borde del color de la zona,
-- la hoja encima y un rotulador por asiento (del color de cada jugador).
-- Medidas en "unidades de hoja" (la hoja mide 1 × 1).
-------------------------------------------------------------------------------
local function zoneColor(zoneId: string?): Color3
	for _, z in ipairs(Config.Table.ZONES) do
		if z.id == zoneId then
			return z.color
		end
	end
	return T.accent
end

local function addMarker(tw: number, th: number, cx: number, cy: number, rotation: number, color: Color3)
	local len, wid = 0.22, 0.04
	local m = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + cx / tw, 0.5 + cy / th),
		Size = UDim2.fromScale(len / tw, wid / th), Rotation = rotation, BackgroundColor3 = color,
		BorderSizePixel = 0, ZIndex = 0, Parent = tableMarkers,
	})
	UI.round(m)
	local cap = UI.new("Frame", {
		Position = UDim2.fromScale(0.78, 0), Size = UDim2.fromScale(0.22, 1), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0, ZIndex = 0, Parent = m,
	})
	UI.round(cap)
end

local function renderTabletop(s)
	-- Colores de los rotuladores: jugadores en partida, o sentados antes de empezar
	local colors = {}
	if s.players then
		for _, p in ipairs(s.players) do
			table.insert(colors, p.color)
		end
	else
		for _, seated in ipairs(s.seated) do
			local c = Catalog.get("color", seated.colorId)
			table.insert(colors, c and c.color or EMPTY_MARKER)
		end
	end
	local capacity = s.capacity or math.max(2, #colors)
	local zc = zoneColor(s.zoneId)
	local parts = { s.zoneId or "", tostring(capacity) }
	for _, c in ipairs(colors) do
		table.insert(parts, c:ToHex())
	end
	local key = table.concat(parts, "|")
	if key == tableKey then
		return
	end
	tableKey = key

	local aspect = tabletop:FindFirstChild("Aspect") :: UIAspectRatioConstraint
	local corner = tabletop:FindFirstChild("Corner") :: UICorner
	local rim = tabletop:FindFirstChild("Rim") :: UIStroke
	rim.Color = zc
	UI.clear(tableMarkers)
	if capacity <= 2 then
		-- Mesa rectangular (duelos): 1,92 × 1,2 hojas, rotuladores a los lados
		local tw, th = 1.92, 1.2
		tabletop.Size = UDim2.fromScale(tw, th)
		aspect.AspectRatio = tw / th
		corner.CornerRadius = UDim.new(0.12, 0)
		for k = 1, 2 do
			local side = (k == 1) and 1 or -1
			addMarker(tw, th, side * 0.75, side * 0.22, 90, colors[k] or EMPTY_MARKER)
		end
	else
		-- Mesa redonda: 1,45 hojas de diámetro, rotuladores alrededor
		local d = 1.45
		tabletop.Size = UDim2.fromScale(d, d)
		aspect.AspectRatio = 1
		corner.CornerRadius = UDim.new(0.5, 0)
		for k = 1, capacity do
			local a = (k - 1) / capacity * math.pi * 2
			addMarker(d, d, math.sin(a) * 0.66, math.cos(a) * 0.66, -math.deg(a), colors[k] or EMPTY_MARKER)
		end
	end
end

local function renderPicker()
	UI.clear(pickerGrid, { pickerGrid:FindFirstChildOfClass("UIGridLayout") :: Instance })
	local profile = getProfile()
	local taken = {}
	local mine
	for _, s in ipairs(state.seated) do
		if s.userId == player.UserId then
			mine = s.colorId
		else
			taken[s.colorId or ""] = s.name
		end
	end
	local seatedNames = {}
	for _, s in ipairs(state.seated) do
		table.insert(seatedNames, s.name)
	end
	pickerTitle.Text = L("PICK_COLOR_WITH", { names = table.concat(seatedNames, ", ") })
	pickerMine, pickerTaken = mine, taken

	local isHost = state.hostUserId == player.UserId
	levelHint.Text = isHost and L("LEVEL_YOU_PICK") or L("LEVEL_HOST_PICKS")
	for _, b in ipairs(levelRow:GetChildren()) do
		if b:IsA("TextButton") then
			local selected = b.Name == state.level
			b.BackgroundTransparency = selected and 0 or 0.65
			b.AutoButtonColor = isHost
			local stroke = b:FindFirstChildOfClass("UIStroke")
			if selected and not stroke then
				UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Parent = b })
			elseif not selected and stroke then
				stroke:Destroy()
			end
		end
	end

	for _, c in ipairs(Catalog.COLORS) do
		local owned = profile and Catalog.owns("color", c.id, profile.owned.color, profile.vip)
		if owned then
			local b = UI.button({
				Text = mine == c.id and "✓" or (taken[c.id] and "✕" or ""),
				BackgroundColor3 = c.color, ZIndex = 22, Parent = pickerGrid,
				AutoButtonColor = not taken[c.id],
			}, function()
				if not taken[c.id] then
					send("game:color", c.id)
				end
			end)
			if taken[c.id] then
				b.BackgroundTransparency = 0.6
			end
			if mine == c.id then
				UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4, Parent = b })
			end
		end
	end
	-- Última casilla: "➕" abre la tienda en Colores para conseguir más
	UI.button({
		Text = "➕", BackgroundColor3 = T.panel2, ZIndex = 22, LayoutOrder = 999, Parent = pickerGrid,
	}, function()
		openMore("color")
	end)
end

local function renderList()
	for _, c in ipairs(listFrame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if not state.players then
		return
	end
	for i, p in ipairs(state.players) do
		local status = p.alive and L("PAIRS_LEFT", { n = p.pairsLeft }) or (p.pending and "⏳" or "💀")
		local arrow = state.turnUserId == p.userId and "▶ " or ""
		local row = UI.label({
			LayoutOrder = i, Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = (p.alive or p.pending) and 0 or 0.7,
			BackgroundColor3 = p.color, Text = arrow .. p.name .. " · " .. status, Parent = listFrame,
		})
		UI.corner(row, 8)
	end
end

local function renderCoins()
	local profile = getProfile()
	if profile then
		UI.setMoney(coinsLabel, "🪙 " .. math.max(0, profile.gems - coinsInFlight))
	end
end

local function renderBrushLabel()
	local me = myIndex()
	local p = me and state.players[me]
	if not p then
		brushLabel.Text = ""
		return
	end
	brushLabel.Text = L("BRUSH_PX", { px = math.floor(p.w * state.refPx + 0.5) })
end

function GameUI.setState(s)
	state = s
	stateMessage = Loc.message(s.message)
	renderTabletop(s)
	renderTray()
	local level = Config.level(s.level)
	levelBadge.Text = L("LEVEL_" .. string.upper(level.id))
	levelBadge.BackgroundColor3 = level.color
	root.Visible = true
	local inLobby = s.phase == "waiting" or s.phase == "countdown"
	picker.Visible = inLobby
	if not isMyTurn() then
		drawing = false
	end
	-- Tienda abierta desde la mesa: se actualiza (colores ocupados) o se cierra al empezar
	if ShopUI.isTableMode() then
		if inLobby then
			ShopUI.refresh()
		else
			ShopUI.close()
		end
	end
	if inLobby then
		resultsModal.Visible = false
		reviveModal.Visible = false
		brushLabel.Text = ""
		renderPicker()
	else
		renderBrushLabel()
	end
	if s.phase ~= "results" then
		resultsModal.Visible = false
	end
	board:setState(s, player.UserId)
	loupe:setState(s, player.UserId, isMyTurn())
	if not isMyTurn() then
		loupe:hide()
	end
	renderList()
end

function GameUI.onProfile()
	-- Acaba de comprar un rotulador: se elige solo si ya está en partida
	local profile = getProfile()
	if wantTier and profile and Rules.effectiveBrushTier(profile.brushTier, profile.vip) >= wantTier then
		local me = myIndex()
		if me and state and (state.phase == "playing" or state.phase == "revive") then
			send("game:brush", wantTier)
		end
		wantTier = nil
	end
	renderCoins()
	if state and root.Visible then
		GameUI.setState(state)
	end
end

-- Bonus al unir una pareja: tarjeta + monedas volando al contador.
-- data = { coins, labels = { {key} }, level, x, y }  (x, y = final de la línea)
function GameUI.bonus(data, playSound: (string) -> ())
	coinsInFlight += data.coins
	renderCoins()
	local title, subtitle
	for _, l in ipairs(data.labels) do
		if l.key == "BONUS_FAST" then
			subtitle = L(l.key)
		else
			title = L(l.key)
		end
	end
	if not title then
		title, subtitle = subtitle, nil
	end
	local fp, fs = board.frame.AbsolutePosition, board.frame.AbsoluteSize
	BonusFx.play({
		title = title or "", subtitle = subtitle, coins = data.coins, level = data.level,
		from = fp + Vector2.new(data.x * fs.X, data.y * fs.Y),
		cardAt = fp + Vector2.new(fs.X * 0.5, fs.Y * 0.3),
		target = coinsLabel,
		onCoin = function(n: number)
			coinsInFlight = math.max(0, coinsInFlight - n)
			renderCoins()
			playSound("coin")
		end,
	})
end

function GameUI.close()
	if ShopUI.isTableMode() then
		ShopUI.close()
	end
	root.Visible = false
	state = nil
	drawing = false
	reviveModal.Visible = false
	resultsModal.Visible = false
	board:liveClear()
	loupe:liveClear()
	loupe:hide()
end

function GameUI.isOpen(): boolean
	return root ~= nil and root.Visible
end

function GameUI.strokeStart(x, y, owner)
	board:liveStart(x, y, owner)
	if isMyTurn() then
		loupe:liveStart(x, y, owner)
	end
end

function GameUI.point(x, y)
	board:liveAdd(x, y)
	if isMyTurn() then
		loupe:liveAdd(x, y)
	end
end

function GameUI.strokeEnd()
	board:liveClear()
	loupe:liveClear()
	loupe:hide()
	drawing = false
end

function GameUI.showRevive(offer)
	reviveOffer = offer
	drawing = false
	UI.clear(reviveModal, { reviveModal:FindFirstChildOfClass("UICorner") :: Instance, reviveModal:FindFirstChildOfClass("UIStroke") :: Instance })
	reviveModal.Visible = true
	UI.label({
		Position = UDim2.fromScale(0.05, 0.05), Size = UDim2.fromScale(0.9, 0.14),
		Text = L("YOU_DIED", { reason = offer.reason }), ZIndex = 31, Parent = reviveModal,
	})
	local headline = offer.streak > 0 and L("DONT_LOSE_STREAK", { n = offer.streak }) or L("WANT_REVIVE")
	UI.label({
		Position = UDim2.fromScale(0.05, 0.2), Size = UDim2.fromScale(0.9, 0.16),
		Text = headline, TextColor3 = T.gold, Font = Enum.Font.GothamBlack, ZIndex = 31, Parent = reviveModal,
	})
	UI.label({
		Name = "Timer", Position = UDim2.fromScale(0.4, 0.37), Size = UDim2.fromScale(0.2, 0.1),
		Text = "", TextColor3 = T.muted, ZIndex = 31, Parent = reviveModal,
	})
	local me = myIndex()
	local price = offer.price
	if me and state.players[me] then
		price = Prices.of(Rules.reviveProduct(state.players[me].reviveBought))
	end
	local y = 0.45
	-- El primer revivir de cada partida es gratis
	if (offer.free or 0) > 0 then
		UI.button({
			Position = UDim2.fromScale(0.15, y), Size = UDim2.fromScale(0.7, 0.12),
			Text = L("REVIVE_FREE"), BackgroundColor3 = T.good, ZIndex = 31, Parent = reviveModal,
		}, function()
			send("game:revive", "free")
		end)
		y += 0.135
	end
	if offer.tokens > 0 then
		UI.button({
			Position = UDim2.fromScale(0.15, y), Size = UDim2.fromScale(0.7, 0.12),
			Text = L("USE_REVIVE", { n = offer.tokens }), BackgroundColor3 = T.good, ZIndex = 31, Parent = reviveModal,
		}, function()
			send("game:revive", "token")
		end)
		y += 0.135
	end
	UI.currency(UI.button({
		Position = UDim2.fromScale(0.15, y), Size = UDim2.fromScale(0.7, 0.12),
		Text = L(offer.streak > 0 and "SAVE_STREAK_PRICE" or "REVIVE_PRICE", { price = price }),
		BackgroundColor3 = T.gold, TextColor3 = Color3.new(0, 0, 0), ZIndex = 31, Parent = reviveModal,
	}, function()
		send("game:revive", "robux")
	end))
	y += 0.135
	UI.button({
		Position = UDim2.fromScale(0.3, y), Size = UDim2.fromScale(0.4, 0.1),
		Text = L("NO_THANKS"), BackgroundColor3 = T.panel2, ZIndex = 31, Parent = reviveModal,
	}, function()
		send("game:revive", "decline")
		reviveModal.Visible = false
	end)
end

function GameUI.hideRevive()
	reviveModal.Visible = false
	reviveOffer = nil
end

function GameUI.showResults(data)
	UI.clear(resultsModal, { resultsModal:FindFirstChildOfClass("UICorner") :: Instance })
	resultsModal.Visible = true
	reviveModal.Visible = false
	UI.label({
		Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.9, 0.14),
		Text = Loc.message(data.message), TextColor3 = T.gold, Font = Enum.Font.GothamBlack, ZIndex = 31, Parent = resultsModal,
	})
	for rank, r in ipairs(data.results) do
		local row = UI.label({
			Position = UDim2.fromScale(0.08, 0.2 + (rank - 1) * 0.17), Size = UDim2.fromScale(0.84, 0.14),
			BackgroundTransparency = 0, BackgroundColor3 = r.color, ZIndex = 31,
			Text = L("RESULT_ROW", {
				crown = r.winner and "👑 " or "", rank = rank, name = r.name, pairs = r.pairs, coins = r.coins,
			}),
			Parent = resultsModal,
		})
		UI.corner(row, 10)
	end
end

return GameUI
