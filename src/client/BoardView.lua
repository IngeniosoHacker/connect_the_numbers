--[[
	Dibuja el tablero: números con forma y fondo personalizados,
	y líneas con efectos (sólido, puntitos, neón, arcoíris, serpiente, oruga).
	Todo en coordenadas 0..1; el tablero es cuadrado.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local UI = require(script.Parent.UI)

local BoardView = {}
BoardView.__index = BoardView

-------------------------------------------------------------------------------
-- LÍNEAS CON EFECTOS
-------------------------------------------------------------------------------
local LineRenderer = {}
LineRenderer.__index = LineRenderer

local function circle(parent, x, y, size, color, transparency)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(size, size)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	UI.round(f)
	f.Parent = parent
	return f
end

local function segment(parent, x1, y1, x2, y2, w, color, transparency)
	local dx, dy = x2 - x1, y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-6 then
		return
	end
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale((x1 + x2) / 2, (y1 + y2) / 2)
	f.Size = UDim2.fromScale(len + w * 0.9, w)
	f.Rotation = math.deg(math.atan2(dy, dx))
	f.Parent = parent
	UI.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	return f
end

-- opts: { color, w, effect, transparency, head = bool }
function LineRenderer.new(parent: Instance, opts)
	local self = setmetatable({}, LineRenderer)
	self.parent = parent
	self.color = opts.color
	self.w = opts.w
	self.effect = opts.effect or "solid"
	local effectItem = Catalog.get("effect", self.effect)
	self.gradient = effectItem and effectItem.gradient -- efectos de degradado (premium)
	self.transparency = opts.transparency or 0
	self.arc = 0
	self.nextBead = 0
	self.last = nil
	if opts.head and (self.effect == "snake" or self.effect == "caterpillar") then
		local shape = Catalog.get("shape", self.effect)
		local image = shape and shape.image or ""
		if image ~= "" then
			self.head = UI.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromScale(self.w * 3, self.w * 3),
				BackgroundTransparency = 1,
				Image = image,
				ImageColor3 = self.color,
				ZIndex = 5,
				Parent = parent,
			})
		else
			self.head = circle(parent, 0, 0, self.w * 2.4, self.color:Lerp(Color3.new(0, 0, 0), 0.2))
			self.head.ZIndex = 5
			-- ojitos
			for _, ox in ipairs({ 0.3, 0.7 }) do
				local eye = circle(self.head, ox, 0.35, 0.28, Color3.new(1, 1, 1))
				circle(eye, 0.5, 0.55, 0.5, Color3.new(0, 0, 0))
			end
		end
		self.head.Visible = false
	end
	return self
end

function LineRenderer:add(x: number, y: number)
	local last = self.last
	self.last = { x, y }
	if self.head then
		self.head.Visible = true
		self.head.Position = UDim2.fromScale(x, y)
	end
	if not last then
		if self.effect == "dots" or self.effect == "caterpillar" then
			self:_bead(x, y)
		end
		return
	end
	local dx, dy = x - last[1], y - last[2]
	local len = math.sqrt(dx * dx + dy * dy)
	local arcStart = self.arc
	self.arc += len
	local w, c, t = self.w, self.color, self.transparency
	local e = self.effect

	if self.gradient then
		-- Degradado que va y viene entre sus dos colores a lo largo de la línea
		local phase = (arcStart / (w * 30)) % 2
		local k = if phase < 1 then phase else 2 - phase
		segment(self.parent, last[1], last[2], x, y, w, self.gradient[1]:Lerp(self.gradient[2], k), t)
	elseif e == "solid" then
		segment(self.parent, last[1], last[2], x, y, w, c, t)
	elseif e == "neon" then
		segment(self.parent, last[1], last[2], x, y, w * 2.4, c, 0.7)
		segment(self.parent, last[1], last[2], x, y, w, c:Lerp(Color3.new(1, 1, 1), 0.55), t)
	elseif e == "rainbow" then
		local hue = (arcStart * 3) % 1
		segment(self.parent, last[1], last[2], x, y, w, Color3.fromHSV(hue, 0.85, 1), t)
	elseif e == "snake" then
		local band = math.floor(arcStart / (w * 3)) % 2
		local col = band == 0 and c or c:Lerp(Color3.new(0, 0, 0), 0.35)
		segment(self.parent, last[1], last[2], x, y, w * 1.2, col, t)
	elseif e == "dots" or e == "caterpillar" then
		local spacing = e == "dots" and w * 2 or w * 1.1
		while self.nextBead <= self.arc do
			local k = (self.nextBead - arcStart) / math.max(len, 1e-6)
			k = math.clamp(k, 0, 1)
			self:_bead(last[1] + dx * k, last[2] + dy * k)
			self.nextBead += spacing
		end
	else
		segment(self.parent, last[1], last[2], x, y, w, c, t)
	end
end

function LineRenderer:_bead(x: number, y: number)
	if self.effect == "dots" then
		circle(self.parent, x, y, self.w * 1.1, self.color, self.transparency)
	else
		self.beads = (self.beads or 0) + 1
		local col = (self.beads % 2 == 0) and self.color or self.color:Lerp(Color3.new(1, 1, 1), 0.3)
		circle(self.parent, x, y, self.w * 1.7, col, self.transparency)
	end
	if self.nextBead == 0 then
		self.nextBead = self.effect == "dots" and self.w * 2 or self.w * 1.1
	end
end

function LineRenderer:hideHead()
	if self.head then
		self.head.Visible = false
	end
end

BoardView.LineRenderer = LineRenderer

-------------------------------------------------------------------------------
-- NÚMEROS CON FORMA Y FONDO
-------------------------------------------------------------------------------
function BoardView.makeDot(parent: Instance, x: number, y: number, size: number, number: string, color: Color3, shapeId: string, bgId: string, opts)
	opts = opts or {}
	local shape = Catalog.get("shape", shapeId) or Catalog.get("shape", "circle")
	local bg = Catalog.get("bg", bgId) or Catalog.get("bg", "white")
	local image = shape and shape.image or ""

	local holder = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	})
	UI.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = holder })

	local outer, inner
	if image ~= "" then
		outer = UI.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = image,
			ImageColor3 = color, ZIndex = 3, Parent = holder,
		})
		inner = UI.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.78, 0.78), BackgroundTransparency = 1, Image = image,
			ImageColor3 = bg.gradient and Color3.new(1, 1, 1) or bg.color, ZIndex = 3, Parent = outer,
		})
	else
		outer = UI.new("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 3, Parent = holder,
		})
		UI.round(outer)
		inner = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.8, 0.8), BackgroundColor3 = bg.gradient and Color3.new(1, 1, 1) or bg.color,
			BorderSizePixel = 0, ZIndex = 3, Parent = outer,
		})
		UI.round(inner)
	end
	-- Manzana sin imagen todavía: círculo + tallo y hoja dibujados con marcos
	if shape and shape.id == "apple" and image == "" then
		local stem = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.1), Size = UDim2.fromScale(0.09, 0.2),
			BackgroundColor3 = Color3.fromRGB(125, 80, 50), BorderSizePixel = 0, ZIndex = 4, Parent = holder,
		})
		UI.corner(stem, 3)
		local leaf = UI.new("Frame", {
			AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0.53, 0.08), Size = UDim2.fromScale(0.32, 0.16),
			Rotation = -25, BackgroundColor3 = Color3.fromRGB(90, 195, 85), BorderSizePixel = 0, ZIndex = 4, Parent = holder,
		})
		UI.round(leaf)
	end
	if bg.gradient then
		UI.gradient(inner, bg.gradient)
	end

	local text = UI.label({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.6, 0.6), Text = number, TextColor3 = color,
		Font = Enum.Font.GothamBlack, ZIndex = 4, Parent = holder,
	})
	if bgId == "black" then
		UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Parent = text })
	end

	if opts.connected then
		outer.Size = UDim2.fromScale(0.9, 0.9)
		outer.AnchorPoint = Vector2.new(0.5, 0.5)
		outer.Position = UDim2.fromScale(0.5, 0.5)
		text.TextTransparency = 0.35
	end
	if opts.highlight then
		holder.Size = UDim2.fromScale(size * 1.2, size * 1.2)
		local glow = UI.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.35, 1.35), BackgroundColor3 = color, BackgroundTransparency = 0.7,
			ZIndex = 2, Parent = holder,
		})
		UI.round(glow)
	end
	return holder
end

-------------------------------------------------------------------------------
-- TABLERO
-------------------------------------------------------------------------------
function BoardView.new(parent: Instance)
	local self = setmetatable({}, BoardView)
	self.frame = UI.new("Frame", {
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UI.THEME.board,
		BorderSizePixel = 0,
		Active = true,
		Parent = parent,
	})
	UI.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = self.frame })
	UI.new("UIStroke", { Thickness = 3, Color = Color3.fromRGB(90, 90, 100), Parent = self.frame })
	local function layer(name, z)
		return UI.new("Frame", {
			Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z, Parent = self.frame,
		})
	end
	self.linesLayer = layer("Lines", 1)
	self.pendingLayer = layer("Pending", 2)
	self.liveLayer = layer("Live", 3)
	self.dotsLayer = layer("Dots", 4)
	self.renderedLines = 0
	self.state = nil
	return self
end

function BoardView:toBoard(pos: Vector2 | Vector3): (number, number)
	local ap, as = self.frame.AbsolutePosition, self.frame.AbsoluteSize
	return (pos.X - ap.X) / as.X, (pos.Y - ap.Y) / as.Y
end

function BoardView:_playerOpts(ownerIndex: number, transparency: number?, head: boolean?)
	local p = self.state and self.state.players and self.state.players[ownerIndex]
	return {
		color = p and p.color or Color3.new(0, 0, 0),
		w = p and p.w or 0.012,
		effect = p and p.effect or "solid",
		transparency = transparency,
		head = head,
	}
end

function BoardView:setState(state, myUserId: number)
	self.state = state
	if not state.players then
		UI.clear(self.linesLayer)
		UI.clear(self.pendingLayer)
		UI.clear(self.dotsLayer)
		self.renderedLines = 0
		return
	end

	-- Líneas: solo se dibujan las nuevas (son acumulativas durante la partida)
	local committed = {}
	local pending = {}
	for _, l in ipairs(state.lines) do
		if l.pending then
			table.insert(pending, l)
		else
			table.insert(committed, l)
		end
	end
	if #committed < self.renderedLines then
		UI.clear(self.linesLayer)
		self.renderedLines = 0
	end
	for k = self.renderedLines + 1, #committed do
		local l = committed[k]
		local r = LineRenderer.new(self.linesLayer, self:_playerOpts(l.owner))
		for _, pt in ipairs(l.points) do
			r:add(pt[1], pt[2])
		end
	end
	self.renderedLines = #committed

	UI.clear(self.pendingLayer)
	for _, l in ipairs(pending) do
		local r = LineRenderer.new(self.pendingLayer, self:_playerOpts(l.owner, 0.5))
		for _, pt in ipairs(l.points) do
			r:add(pt[1], pt[2])
		end
	end

	-- Números
	UI.clear(self.dotsLayer)
	local myIndex
	for i, p in ipairs(state.players) do
		if p.userId == myUserId then
			myIndex = i
		end
	end
	local myTurn = state.phase == "playing" and state.turnUserId == myUserId
	for _, d in ipairs(state.dots) do
		local p = state.players[d.owner]
		BoardView.makeDot(
			self.dotsLayer, d.x, d.y, state.R * 2, tostring(d.number), p.color, p.shape, p.bg,
			{ connected = d.connected, highlight = myTurn and d.owner == myIndex and not d.connected }
		)
	end
end

function BoardView:liveStart(x: number, y: number, ownerIndex: number)
	UI.clear(self.liveLayer)
	self.live = LineRenderer.new(self.liveLayer, self:_playerOpts(ownerIndex, 0, true))
	self.live:add(x, y)
end

function BoardView:liveAdd(x: number, y: number)
	if self.live then
		self.live:add(x, y)
	end
end

function BoardView:liveClear()
	UI.clear(self.liveLayer)
	self.live = nil
end

return BoardView
