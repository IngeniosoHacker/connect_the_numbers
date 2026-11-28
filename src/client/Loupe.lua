--[[
	LUPA PARA MÓVIL: en pantallas táctiles el dedo tapa la línea. Mientras
	dibujas aparece un círculo encima del dedo con esa zona del tablero
	ampliada (Config.Zoom). Si no cabe encima, se pone al lado.

	Por dentro es una segunda copia del tablero (BoardView), más grande, dentro
	de un CanvasGroup redondo (el CanvasGroup recorta bien los trazos girados;
	ClipsDescendants no). Para no duplicar trabajo en móviles lentos, la copia
	solo se actualiza durante tu turno o mientras la lupa está visible.
]]
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local UI = require(script.Parent.UI)
local BoardView = require(script.Parent.BoardView)

local Z = Config.Zoom

local Loupe = {}
Loupe.__index = Loupe

-- Se crea solo si hay pantalla táctil (o si Config.Zoom.MOUSE está activo)
function Loupe.new(root: GuiObject, board)
	local self = setmetatable({}, Loupe)
	self.enabled = (Z.TOUCH and UserInputService.TouchEnabled) or Z.MOUSE
	if not self.enabled then
		return self
	end
	self.root = root
	self.board = board
	self.container = UI.new("Frame", {
		Name = "Loupe", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(180, 180),
		BackgroundTransparency = 1, Visible = false, ZIndex = 60, Parent = root,
	})
	local group = UI.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = UI.THEME.board, BorderSizePixel = 0,
		ZIndex = 60, Parent = self.container,
	})
	UI.round(group)
	self.holder = UI.new("Frame", { BackgroundTransparency = 1, ZIndex = 60, Parent = group })
	self.view = BoardView.new(self.holder)
	-- Borde y punto central (dónde está el dedo)
	local ring = UI.new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 61, Parent = self.container,
	})
	UI.round(ring)
	UI.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4, Parent = ring })
	self.marker = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1, ZIndex = 62, Parent = self.container,
	})
	UI.round(self.marker)
	self.markerStroke = UI.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Parent = self.marker })
	self.pending = nil
	return self
end

-- ¿Debe usarse la lupa con este tipo de entrada?
function Loupe:wants(inputType: Enum.UserInputType): boolean
	if not self.enabled then
		return false
	end
	if inputType == Enum.UserInputType.Touch then
		return Z.TOUCH
	end
	return Z.MOUSE
end

-- active = es mi turno: solo entonces se dibuja la copia (si no, se guarda para luego)
function Loupe:setState(state, userId: number, active: boolean)
	if not self.enabled then
		return
	end
	if active or self.container.Visible then
		self.pending = nil
		self.view:setState(state, userId)
	else
		self.pending = { state = state, userId = userId }
	end
end

function Loupe:flush()
	if self.enabled and self.pending then
		local p = self.pending
		self.pending = nil
		self.view:setState(p.state, p.userId)
	end
end

-- screenPos: posición del dedo · bx, by: el mismo punto en el tablero (0..1)
function Loupe:show(screenPos: Vector2 | Vector3, bx: number, by: number, color: Color3?)
	if not self.enabled then
		return
	end
	self:flush()
	local boardSize = self.board.frame.AbsoluteSize.X
	local size = math.clamp(boardSize * Z.SIZE, 120, 230)
	local rootPos = self.root.AbsolutePosition
	local rootSize = self.root.AbsoluteSize
	-- Encima del dedo; si no cabe, al lado (hacia el centro de la pantalla)
	local cx, cy = screenPos.X, screenPos.Y - (size / 2 + Z.OFFSET)
	if cy - size / 2 < rootPos.Y then
		cy = screenPos.Y
		local side = (screenPos.X > rootPos.X + rootSize.X / 2) and -1 or 1
		cx = screenPos.X + side * (size / 2 + Z.OFFSET)
	end
	self.container.Size = UDim2.fromOffset(size, size)
	self.container.Position = UDim2.fromOffset(cx - rootPos.X, cy - rootPos.Y)
	local inner = boardSize * Z.FACTOR
	self.holder.Size = UDim2.fromOffset(inner, inner)
	self.holder.Position = UDim2.fromOffset(size / 2 - bx * inner, size / 2 - by * inner)
	if color then
		self.marker.BackgroundColor3 = color
		self.marker.BackgroundTransparency = 0.2
	end
	self.container.Visible = true
end

function Loupe:hide()
	if self.enabled then
		self.container.Visible = false
	end
end

function Loupe:liveStart(x: number, y: number, owner: number)
	if self.enabled then
		self:flush()
		self.view:liveStart(x, y, owner)
	end
end

function Loupe:liveAdd(x: number, y: number)
	if self.enabled then
		self.view:liveAdd(x, y)
	end
end

function Loupe:liveClear()
	if self.enabled then
		self.view:liveClear()
	end
end

return Loupe
