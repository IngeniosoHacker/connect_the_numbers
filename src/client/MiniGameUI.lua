--[[
	Pantalla de los juegos de papel: PUNTOS Y CAJAS (lapiceros) y PINTAR
	CUADROS (crayones). Aparece al sentarse en una mesa de esas zonas.
	  - Antes de empezar: elegir color y esperar.
	  - Puntos y cajas: tocar entre dos puntos traza una raya (en tu turno).
	  - Pintar cuadros: mantener y arrastrar desde tu color; los cuadros se
	    mandan en fila al ritmo que permite el servidor (Config.Paint.COOLDOWN).
]]
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local UI = require(script.Parent.UI)
local Loc = require(script.Parent.Loc)
local L = Loc.T

local player = Players.LocalPlayer
local T = UI.THEME
local PAGE = Color3.fromRGB(248, 246, 238)
local PAGE_LINE = Color3.fromRGB(160, 198, 236)
local PAGE_MARGIN = Color3.fromRGB(236, 112, 112)
local INK = Color3.fromRGB(55, 65, 120)
local SHEET = Color3.fromRGB(252, 251, 246)
local GRID = Color3.fromRGB(196, 214, 236)

local MiniGameUI = {}

local send: (string, ...any) -> ()
local getProfile: () -> any
local root, topLabel, leaveButton, listFrame, coinsLabel, hintLabel
local boardHolder, sheet, picker, pickerGrid, pickerTitle, resultsModal
local sizeHint, sizeRow
local state = nil
local leaveArmed = 0

-- Puntos y cajas
local dotsBuilt = nil -- B de la rejilla construida
local edgeLines: { Frame } = {}
local edgeGeom: { { number } } = {} -- [id] = { x1, y1, x2, y2 } en fracción de la hoja
local dotsStep = 0
local hoverEdge = 0
-- Se definen más abajo (las usa la entrada de init)
local nearestFreeEdge: (Vector3 | Vector2) -> number?
local setHover: (number) -> ()
local dotsMyTurn: () -> boolean
local boxFrames: { Frame } = {}

-- Pintar cuadros
local paintBuilt = nil -- "N|matchId" de la hoja construida
local cells: { number } = {}
local cellFrames: { GuiObject } = {}
local queue: { { number } } = {}
local queued: { [number]: boolean } = {}
local lastCell: { number }? = nil
local painting = false
local lastSendT = 0
local topKey = ""
local paintCell: (number, number) -> ()

local function now()
	return workspace:GetServerTimeNow()
end

local function myIndex(): number?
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

local function colorOf(i: number): Color3
	local p = state and state.players and state.players[i]
	return p and p.color or T.muted
end

-------------------------------------------------------------------------------
-- CONSTRUCCIÓN
-------------------------------------------------------------------------------
local function buildPicker()
	picker = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.6), BackgroundColor3 = T.panel, ZIndex = 20, Visible = false, Parent = boardHolder,
	})
	UI.corner(picker, 16)
	pickerTitle = UI.label({
		Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.9, 0.13),
		Text = L("PICK_COLOR"), ZIndex = 21, Parent = picker,
	})
	-- Tamaño del tablero (puntos y cajas): lo elige el primer jugador sentado
	sizeHint = UI.label({
		Position = UDim2.fromScale(0.05, 0.19), Size = UDim2.fromScale(0.3, 0.08),
		Text = "", TextColor3 = T.muted, ZIndex = 21, Visible = false, Parent = picker,
	})
	sizeRow = UI.new("Frame", {
		Position = UDim2.fromScale(0.37, 0.18), Size = UDim2.fromScale(0.58, 0.1),
		BackgroundTransparency = 1, ZIndex = 21, Visible = false, Parent = picker,
	})
	UI.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = sizeRow,
	})
	pickerGrid = UI.new("ScrollingFrame", {
		Position = UDim2.fromScale(0.05, 0.22), Size = UDim2.fromScale(0.9, 0.6),
		BackgroundTransparency = 1, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ZIndex = 21, Parent = picker,
	})
	UI.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(64, 64), CellPadding = UDim2.fromOffset(10, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = pickerGrid,
	})
	UI.button({
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.96),
		Size = UDim2.fromScale(0.5, 0.11), Text = L("LEAVE_TABLE"), BackgroundColor3 = T.bad,
		ZIndex = 21, Parent = picker,
	}, function()
		send("game:leave")
	end)
end

local function renderPicker()
	UI.clear(pickerGrid, { pickerGrid:FindFirstChildOfClass("UIGridLayout") :: Instance })
	local profile = getProfile()
	local taken, mine = {}, nil
	local names = {}
	for _, s in ipairs(state.seated) do
		table.insert(names, s.name)
		if s.userId == player.UserId then
			mine = s.colorId
		else
			taken[s.colorId or ""] = true
		end
	end
	pickerTitle.Text = L("PICK_COLOR_WITH", { names = table.concat(names, ", ") })

	-- Tamaños (solo si el juego los tiene)
	local sizes = state.sizes
	local hasSizes = type(sizes) == "table" and #sizes > 0
	sizeHint.Visible, sizeRow.Visible = hasSizes, hasSizes
	pickerGrid.Position = UDim2.fromScale(0.05, hasSizes and 0.32 or 0.22)
	pickerGrid.Size = UDim2.fromScale(0.9, hasSizes and 0.5 or 0.6)
	UI.clear(sizeRow, { sizeRow:FindFirstChildOfClass("UIListLayout") :: Instance })
	if hasSizes then
		local isHost = state.hostUserId == player.UserId
		sizeHint.Text = isHost and L("SIZE_YOU_PICK") or L("SIZE_HOST_PICKS")
		for i, n in ipairs(sizes) do
			local selected = n == state.size
			local b = UI.button({
				LayoutOrder = i, Size = UDim2.new(1 / #sizes, -6, 1, 0), Text = n .. "×" .. n,
				BackgroundColor3 = T.accent, BackgroundTransparency = selected and 0 or 0.65,
				AutoButtonColor = isHost, ZIndex = 22, Parent = sizeRow,
			}, function()
				if state and state.hostUserId == player.UserId then
					send("game:size", n)
				end
			end)
			if selected then
				UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Parent = b })
			end
		end
	end
	for _, c in ipairs(Catalog.COLORS) do
		if profile and Catalog.owns("color", c.id, profile.owned.color, profile.vip) then
			local b = UI.button({
				Text = mine == c.id and "✓" or (taken[c.id] and "✕" or ""),
				BackgroundColor3 = c.color, ZIndex = 22, AutoButtonColor = not taken[c.id], Parent = pickerGrid,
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
end

local function buildResults()
	resultsModal = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.6),
		BackgroundColor3 = T.panel, Visible = false, ZIndex = 30, Parent = root,
	})
	UI.corner(resultsModal, 16)
end

function MiniGameUI.init(parentGui: ScreenGui, sendFn, profileFn)
	send = sendFn
	getProfile = profileFn

	root = UI.new("Frame", {
		Name = "PaperGameScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = PAGE,
		BorderSizePixel = 0, Active = true, Visible = false, Parent = parentGui,
	})
	-- Fondo: hoja de cuaderno
	for k = 1, 23 do
		UI.new("Frame", {
			Position = UDim2.fromScale(0, k / 24), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = PAGE_LINE,
			BorderSizePixel = 0, ZIndex = 0, Parent = root,
		})
	end
	UI.new("Frame", {
		Position = UDim2.fromScale(0.058, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = PAGE_MARGIN,
		BorderSizePixel = 0, ZIndex = 0, Parent = root,
	})

	topLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.64, 0, 0, 34), Text = "", BackgroundTransparency = 0.2, BackgroundColor3 = T.bg,
		ZIndex = 5, Parent = root,
	})
	UI.corner(topLabel, 17)
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = topLabel })

	leaveButton = UI.button({
		Position = UDim2.new(0, 10, 0, 8), Size = UDim2.new(0.13, 0, 0, 34),
		Text = L("LEAVE_SHORT"), BackgroundColor3 = T.bad, ZIndex = 5, Parent = root,
	}, function()
		local inGame = state and state.phase == "playing"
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

	boardHolder = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 40, 0.5, 20),
		Size = UDim2.new(0.62, 0, 1, -80), BackgroundTransparency = 1, Parent = root,
	})
	-- La hoja: cuadrada, blanca, con sombra de papel
	sheet = UI.new("Frame", {
		Name = "Sheet", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = SHEET, BorderSizePixel = 0, ZIndex = 2, Parent = boardHolder,
	})
	UI.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = sheet })
	UI.new("UIStroke", { Color = Color3.fromRGB(200, 196, 184), Thickness = 2, Parent = sheet })

	local side = UI.new("Frame", {
		Position = UDim2.new(0, 10, 0, 50), Size = UDim2.new(0.17, 0, 1, -60),
		BackgroundTransparency = 1, ZIndex = 3, Parent = root,
	})
	listFrame = UI.new("Frame", { Size = UDim2.fromScale(1, 0.6), BackgroundTransparency = 1, Parent = side })
	UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = listFrame })
	coinsLabel = UI.label({
		Position = UDim2.fromScale(0, 0.64), Size = UDim2.fromScale(1, 0.08), Text = "",
		BackgroundTransparency = 0.2, BackgroundColor3 = T.bg, TextColor3 = T.gold, ZIndex = 4, Parent = side,
	})
	UI.corner(coinsLabel, 10)
	hintLabel = UI.label({
		Position = UDim2.fromScale(0, 0.76), Size = UDim2.fromScale(1, 0.12), Text = "",
		TextColor3 = INK, Font = Enum.Font.PatrickHand, TextWrapped = true, ZIndex = 4, Parent = side,
	})

	buildPicker()
	buildResults()

	-- Entrada: tocar una raya (puntos y cajas) o arrastrar para pintar
	local function boardCell(pos: Vector3 | Vector2): (number?, number?)
		if not state or not state.N then
			return nil, nil
		end
		local ap, as = sheet.AbsolutePosition, sheet.AbsoluteSize
		local x = math.floor((pos.X - ap.X) / as.X * state.N) + 1
		local y = math.floor((pos.Y - ap.Y) / as.Y * state.N) + 1
		if x < 1 or y < 1 or x > state.N or y > state.N then
			return nil, nil
		end
		return x, y
	end

	local function enqueue(x: number, y: number)
		local N = state.N
		local k = (y - 1) * N + x
		if queued[k] or cells[k] ~= 0 then
			return
		end
		queued[k] = true
		table.insert(queue, { x, y })
		lastCell = { x, y }
		local f = cellFrames[k]
		if f then
			f.BackgroundTransparency = 0.75
			f.BackgroundColor3 = colorOf(myIndex() or 1)
		end
	end

	-- Camino de cuadros vecinos (sin diagonales) del último cuadro al nuevo
	local function walkTo(x: number, y: number)
		if not lastCell then
			return
		end
		local cx, cy = lastCell[1], lastCell[2]
		local me = myIndex()
		local guard = 0
		while (cx ~= x or cy ~= y) and guard < 64 do
			guard += 1
			if cx ~= x then
				cx += (x > cx) and 1 or -1
			else
				cy += (y > cy) and 1 or -1
			end
			local v = cells[(cy - 1) * state.N + cx]
			if v ~= 0 and v ~= me then
				-- Pintura de otro: el trazo se corta aquí
				lastCell = nil
				return
			end
			enqueue(cx, cy)
			lastCell = { cx, cy }
		end
	end

	local function ownsNear(x: number, y: number): boolean
		local me = myIndex()
		local N = state.N
		for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local nx, ny = x + d[1], y + d[2]
			if nx >= 1 and ny >= 1 and nx <= N and ny <= N then
				local k = (ny - 1) * N + nx
				if cells[k] == me or queued[k] then
					return true
				end
			end
		end
		return false
	end

	-- Puntos y cajas: un toque o clic entre dos puntos traza esa raya
	UserInputService.InputBegan:Connect(function(input)
		if not root.Visible or not dotsMyTurn() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local id = nearestFreeEdge(input.Position)
		if id then
			setHover(0)
			send("game:move", id)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement or not root.Visible then
			return
		end
		setHover(dotsMyTurn() and nearestFreeEdge(input.Position) or 0)
	end)

	UserInputService.InputBegan:Connect(function(input)
		if not root.Visible or not state or state.game ~= "paint" or state.phase ~= "playing" then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local me = myIndex()
		if not me or not state.players[me].alive then
			return
		end
		local x, y = boardCell(input.Position)
		if x and ownsNear(x, y) then
			painting = true
			local k = (y - 1) * state.N + x
			if cells[k] == me then
				lastCell = { x, y }
			else
				lastCell = nil
				enqueue(x, y)
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not painting then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local x, y = boardCell(input.Position)
		if not x or not y then
			return
		end
		if lastCell and lastCell[1] == x and lastCell[2] == y then
			return
		end
		if lastCell then
			walkTo(x, y)
		elseif ownsNear(x, y) then
			enqueue(x, y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			painting = false
		end
	end)

	RunService.Heartbeat:Connect(function()
		if not root.Visible or not state then
			return
		end
		-- Cola de cuadros: uno cada COOLDOWN (el servidor deja encadenar BURST)
		if #queue > 0 and os.clock() - lastSendT >= Config.Paint.COOLDOWN + 0.01 then
			local c = table.remove(queue, 1)
			lastSendT = os.clock()
			local k = (c[2] - 1) * state.N + c[1]
			queued[k] = nil
			if cells[k] == 0 then
				send("game:paint", c[1], c[2])
				-- Si el servidor no lo acepta (otro llegó antes), se borra la marca
				task.delay(0.8, function()
					if cells[k] == 0 and not queued[k] then
						paintCell(k, 0)
					end
				end)
			else
				paintCell(k, cells[k])
			end
		end
		local left = (state.deadline and state.deadline > 0) and math.max(0, math.ceil(state.deadline - now())) or -1
		local myTurn = state.phase == "playing" and state.game == "dots" and state.turnUserId == player.UserId
		local cacheKey = tostring(state.message and state.message.key) .. "|" .. state.phase .. "|" .. left .. "|" .. tostring(myTurn)
		if cacheKey == topKey then
			return
		end
		topKey = cacheKey
		local text = myTurn and L("DOTS_YOUR_TURN") or Loc.message(state.message)
		if left >= 0 then
			if state.phase == "countdown" then
				text = text .. "  ·  " .. L("STARTS_IN", { n = left })
			elseif state.phase == "playing" then
				text = text .. "  ⏱ " .. left
			end
		end
		topLabel.Text = text
	end)
end

-------------------------------------------------------------------------------
-- PUNTOS Y CAJAS
-------------------------------------------------------------------------------
local DOTS_MARGIN = 0.07

local function clearSheet()
	UI.clear(sheet, {
		sheet:FindFirstChildOfClass("UIAspectRatioConstraint") :: Instance,
		sheet:FindFirstChildOfClass("UIStroke") :: Instance,
	})
	dotsBuilt, paintBuilt = nil, nil
	edgeLines, edgeGeom, boxFrames, cellFrames = {}, {}, {}, {}
	hoverEdge = 0
end

local function buildDots(B: number)
	clearSheet()
	dotsBuilt = B
	local span = 1 - 2 * DOTS_MARGIN
	local step = span / B
	dotsStep = step
	local function pos(r, c)
		return DOTS_MARGIN + c * step, DOTS_MARGIN + r * step
	end
	-- Cuadrícula tenue de fondo (hoja cuadriculada)
	for k = 0, B * 2 do
		local v = DOTS_MARGIN + k * step / 2
		UI.new("Frame", {
			Position = UDim2.fromScale(v, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = GRID,
			BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 2, Parent = sheet,
		})
		UI.new("Frame", {
			Position = UDim2.fromScale(0, v), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = GRID,
			BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 2, Parent = sheet,
		})
	end
	-- Cajas
	for r = 0, B - 1 do
		for c = 0, B - 1 do
			local x, y = pos(r, c)
			local f = UI.new("Frame", {
				Position = UDim2.fromScale(x + step * 0.08, y + step * 0.08), Size = UDim2.fromScale(step * 0.84, step * 0.84),
				BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3, Parent = sheet,
			})
			UI.corner(f, 4)
			-- Foto del avatar de quien la cerró
			local avatar = UI.new("ImageLabel", {
				Name = "Avatar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.82, 0.82), BackgroundTransparency = 1, Visible = false, ZIndex = 4, Parent = f,
			})
			UI.round(avatar)
			boxFrames[r * B + c + 1] = f
		end
	end
	-- Rayas: solo se dibujan; el toque lo decide la raya libre más cercana
	-- (ver dotsTap), así basta con tocar en cualquier sitio entre dos puntos.
	local function edge(id: number, x1, y1, x2, y2)
		local horizontal = y1 == y2
		local holder = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((x1 + x2) / 2, (y1 + y2) / 2),
			Size = horizontal and UDim2.fromScale(step, 0.01) or UDim2.fromScale(0.01, step),
			BackgroundTransparency = 1, ZIndex = 5, Parent = sheet,
		})
		local line = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = horizontal and UDim2.new(1, 0, 0, 5) or UDim2.new(0, 5, 1, 0),
			BackgroundColor3 = INK, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Parent = holder,
		})
		UI.round(line)
		edgeGeom[id] = { x1, y1, x2, y2 }
		edgeLines[id] = line
	end
	for r = 0, B do
		for c = 0, B - 1 do
			local x1, y1 = pos(r, c)
			local x2, y2 = pos(r, c + 1)
			edge(r * B + c + 1, x1, y1, x2, y2)
		end
	end
	for r = 0, B - 1 do
		for c = 0, B do
			local x1, y1 = pos(r, c)
			local x2, y2 = pos(r + 1, c)
			edge((B + 1) * B + r * (B + 1) + c + 1, x1, y1, x2, y2)
		end
	end
	-- Puntos (encima de todo)
	for r = 0, B do
		for c = 0, B do
			local x, y = pos(r, c)
			local d = UI.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(0.022, 0.022),
				BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 7, Parent = sheet,
			})
			UI.round(d)
		end
	end
end

-- Raya libre más cercana a un punto de la pantalla (o nil si cae lejos)
function nearestFreeEdge(pos: Vector3 | Vector2): number?
	if not state or not state.edges or dotsStep <= 0 then
		return nil
	end
	local ap, as = sheet.AbsolutePosition, sheet.AbsoluteSize
	local u, v = (pos.X - ap.X) / as.X, (pos.Y - ap.Y) / as.Y
	local best, bestD = nil, dotsStep * 0.62
	for id, g in pairs(edgeGeom) do
		if state.edges[id] == 0 then
			local x1, y1, x2, y2 = g[1], g[2], g[3], g[4]
			local dx, dy = x2 - x1, y2 - y1
			local t = math.clamp(((u - x1) * dx + (v - y1) * dy) / (dx * dx + dy * dy), 0, 1)
			local d = math.sqrt((u - x1 - t * dx) ^ 2 + (v - y1 - t * dy) ^ 2)
			if d < bestD then
				best, bestD = id, d
			end
		end
	end
	return best
end

function setHover(id: number)
	if id == hoverEdge then
		return
	end
	local old = edgeLines[hoverEdge]
	if old and state and state.edges and state.edges[hoverEdge] == 0 then
		old.BackgroundTransparency = 1
	end
	hoverEdge = id
	local line = edgeLines[id]
	if line then
		line.BackgroundColor3 = colorOf(myIndex() or 1)
		line.BackgroundTransparency = 0.55
	end
end

function dotsMyTurn(): boolean
	return state ~= nil and state.game == "dots" and state.phase == "playing" and state.turnUserId == player.UserId
end

local function renderDots()
	if not state.B then
		return
	end
	if dotsBuilt ~= state.B then
		buildDots(state.B)
	end
	for id, line in pairs(edgeLines) do
		local owner = state.edges[id]
		if owner and owner > 0 then
			line.BackgroundColor3 = colorOf(owner)
			line.BackgroundTransparency = 0
			line.Size = (line.Size.X.Scale > 0) and UDim2.new(1, 0, 0, id == state.lastEdge and 8 or 6)
				or UDim2.new(0, id == state.lastEdge and 8 or 6, 1, 0)
		elseif id ~= hoverEdge then
			line.BackgroundTransparency = 1
		end
	end
	for k, f in pairs(boxFrames) do
		local owner = state.boxes[k]
		local avatar = f:FindFirstChild("Avatar") :: ImageLabel
		if owner and owner > 0 then
			f.BackgroundColor3 = colorOf(owner)
			f.BackgroundTransparency = 0.45
			local p = state.players[owner]
			avatar.Image = p and string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", p.userId) or ""
			avatar.Visible = true
		else
			f.BackgroundTransparency = 1
			avatar.Visible = false
		end
	end
end

-------------------------------------------------------------------------------
-- PINTAR CUADROS
-------------------------------------------------------------------------------
function paintCell(k: number, owner: number)
	local f = cellFrames[k]
	if not f then
		return
	end
	if owner > 0 then
		local c = colorOf(owner)
		if f:IsA("ImageLabel") and Config.Images.CRAYON ~= "" then
			f.ImageColor3 = c
			f.ImageTransparency = 0
			f.BackgroundTransparency = 1
		else
			-- Sin textura: color liso con un poco de variación, como cera
			local jitter = ((k * 37) % 9 - 4) / 60
			f.BackgroundColor3 = jitter > 0 and c:Lerp(Color3.new(1, 1, 1), jitter) or c:Lerp(Color3.new(0, 0, 0), -jitter)
			f.BackgroundTransparency = 0
		end
	else
		f.BackgroundTransparency = 1
		if f:IsA("ImageLabel") then
			f.ImageTransparency = 1
		end
	end
end

local function buildPaint(N: number, key: string)
	clearSheet()
	paintBuilt = key
	local step = 1 / N
	for k = 1, N - 1 do
		UI.new("Frame", {
			Position = UDim2.fromScale(k * step, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = GRID,
			BorderSizePixel = 0, ZIndex = 2, Parent = sheet,
		})
		UI.new("Frame", {
			Position = UDim2.fromScale(0, k * step), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = GRID,
			BorderSizePixel = 0, ZIndex = 2, Parent = sheet,
		})
	end
	local tex = Config.Images.CRAYON
	for y = 1, N do
		for x = 1, N do
			local k = (y - 1) * N + x
			local props = {
				Position = UDim2.fromScale((x - 1) * step, (y - 1) * step), Size = UDim2.fromScale(step, step),
				BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3, Parent = sheet,
			}
			local f
			if tex ~= "" then
				-- Cada cuadro toma un trozo distinto de la textura de cera (512 px)
				props.Image = tex
				props.ImageTransparency = 1
				props.ImageRectSize = Vector2.new(128, 128)
				props.ImageRectOffset = Vector2.new(((x * 3 + y) % 4) * 128, ((y * 3 + x * 2) % 4) * 128)
				f = UI.new("ImageLabel", props)
			else
				f = UI.new("Frame", props)
			end
			cellFrames[k] = f
		end
	end
	cells = table.create(N * N, 0)
end

local function renderPaint()
	if not state.N or not state.cells then
		return
	end
	local key = state.N .. "|" .. tostring(state.matchId)
	if paintBuilt ~= key then
		buildPaint(state.N, key)
		queue, queued, lastCell, painting = {}, {}, nil, false
	end
	for k, v in ipairs(state.cells) do
		if cells[k] ~= v or v > 0 then
			cells[k] = v
			paintCell(k, v)
		end
	end
end

-- Cuadros nuevos que manda el servidor por tandas: { x, y, dueño, x, y, dueño… }
function MiniGameUI.cells(matchId: number, list: { number })
	if not state or state.game ~= "paint" or state.matchId ~= matchId or not state.N then
		return
	end
	local N = state.N
	for j = 1, #list, 3 do
		local x, y, owner = list[j], list[j + 1], list[j + 2]
		local k = (y - 1) * N + x
		cells[k] = owner
		state.cells[k] = owner
		paintCell(k, owner)
	end
	-- Un cuadro de la cola que ya pintó otro: se quita
	for i = #queue, 1, -1 do
		local c = queue[i]
		local k = (c[2] - 1) * N + c[1]
		if cells[k] ~= 0 then
			queued[k] = nil
			table.remove(queue, i)
		end
	end
	MiniGameUI.renderList()
end

-------------------------------------------------------------------------------
-- LISTA DE JUGADORES Y ESTADO
-------------------------------------------------------------------------------
function MiniGameUI.renderList()
	for _, c in ipairs(listFrame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if not state or not state.players then
		return
	end
	-- En pintar cuadros, la puntuación se cuenta en el cliente (más al día)
	local counts = {}
	if state.game == "paint" then
		for _, v in ipairs(cells) do
			if v > 0 then
				counts[v] = (counts[v] or 0) + 1
			end
		end
	end
	for i, p in ipairs(state.players) do
		local score = counts[i] or p.score
		local scoreText = L(state.game == "dots" and "SCORE_BOXES" or "SCORE_SQUARES", { n = score })
		local status = p.alive and scoreText or ("💀 " .. scoreText)
		local arrow = state.turnUserId == p.userId and "▶ " or ""
		local row = UI.label({
			LayoutOrder = i, Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = p.alive and 0 or 0.7,
			BackgroundColor3 = p.color, Text = arrow .. p.name .. " · " .. status, Parent = listFrame,
		})
		UI.corner(row, 8)
	end
end

local function renderCoins()
	local profile = getProfile()
	if profile then
		UI.setMoney(coinsLabel, "🪙 " .. profile.gems)
	end
end

function MiniGameUI.setState(s)
	if state and state.game ~= s.game then
		clearSheet()
	end
	state = s
	topKey = ""
	root.Visible = true
	local inLobby = s.phase == "waiting" or s.phase == "countdown"
	picker.Visible = inLobby
	if inLobby then
		resultsModal.Visible = false
		painting = false
		renderPicker()
	end
	if s.phase ~= "results" then
		resultsModal.Visible = false
	end
	hintLabel.Text = L(s.game == "dots" and "DOTS_HINT" or "PAINT_HINT")
	if s.game == "dots" then
		renderDots()
	elseif s.game == "paint" then
		renderPaint()
		local me = myIndex()
		if me and not s.players[me].alive then
			painting = false
			queue, queued = {}, {}
		end
	end
	if inLobby and not s.players then
		clearSheet()
	end
	renderCoins()
	MiniGameUI.renderList()
end

function MiniGameUI.onProfile()
	if root and root.Visible then
		renderCoins()
		if state and (state.phase == "waiting" or state.phase == "countdown") then
			renderPicker()
		end
	end
end

function MiniGameUI.showResults(data)
	UI.clear(resultsModal, { resultsModal:FindFirstChildOfClass("UICorner") :: Instance })
	resultsModal.Visible = true
	painting = false
	UI.label({
		Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.9, 0.14),
		Text = Loc.message(data.message), TextColor3 = T.gold, Font = Enum.Font.GothamBlack, ZIndex = 31, Parent = resultsModal,
	})
	local unit = data.game == "dots" and "SCORE_BOXES" or "SCORE_SQUARES"
	for rank, r in ipairs(data.results) do
		local score = L(unit, { n = r.score })
		if r.out and data.game == "paint" then
			score = score .. " · " .. L("TRAPPED")
		end
		local row = UI.label({
			Position = UDim2.fromScale(0.08, 0.2 + (rank - 1) * 0.17), Size = UDim2.fromScale(0.84, 0.14),
			BackgroundTransparency = 0, BackgroundColor3 = r.color, ZIndex = 31,
			Text = L("RESULT_ROW_SCORE", { crown = r.winner and "👑 " or "", rank = rank, name = r.name, score = score, coins = r.coins }),
			Parent = resultsModal,
		})
		UI.corner(row, 10)
	end
end

function MiniGameUI.close()
	root.Visible = false
	resultsModal.Visible = false
	state = nil
	painting = false
	queue, queued, lastCell = {}, {}, nil
	clearSheet()
end

function MiniGameUI.isOpen(): boolean
	return root ~= nil and root.Visible
end

return MiniGameUI
