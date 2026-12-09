-- Pequeñas utilidades para crear interfaz
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local UI = {}

UI.THEME = {
	bg = Color3.fromRGB(28, 28, 38),
	panel = Color3.fromRGB(44, 44, 60),
	panel2 = Color3.fromRGB(60, 60, 80),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(170, 170, 190),
	accent = Color3.fromRGB(90, 120, 255),
	good = Color3.fromRGB(40, 190, 90),
	gold = Color3.fromRGB(255, 195, 40),
	bad = Color3.fromRGB(220, 60, 60),
	board = Color3.fromRGB(216, 216, 216),
}

function UI.new(class: string, props: { [string]: any }?, children: { Instance }?)
	local inst = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in ipairs(children) do
			c.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UI.corner(parent: Instance, radius: number?)
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius or 10), Parent = parent })
end

function UI.round(parent: Instance)
	return UI.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = parent })
end

-- Los textos de la interfaz ya llegan traducidos con Loc.T (o son nombres y
-- números), así que se desactiva la traducción automática: ahorra cuota y evita
-- que la captura de texto registre frases con nombres de jugadores.
function UI.label(props)
	local defaults = {
		AutoLocalize = false,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = UI.THEME.text,
		TextScaled = true,
	}
	for k, v in pairs(props) do
		defaults[k] = v
	end
	return UI.new("TextLabel", defaults)
end

function UI.button(props, onClick: (() -> ())?)
	local defaults = {
		AutoLocalize = false,
		BackgroundColor3 = UI.THEME.accent,
		Font = Enum.Font.GothamBlack,
		TextColor3 = UI.THEME.text,
		TextScaled = true,
		AutoButtonColor = true,
		BorderSizePixel = 0,
	}
	for k, v in pairs(props) do
		defaults[k] = v
	end
	local b = UI.new("TextButton", defaults)
	UI.corner(b, 10)
	UI.new("UIPadding", {
		PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6),
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = b,
	})
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

function UI.clear(parent: Instance, keep: { Instance }?)
	for _, c in ipairs(parent:GetChildren()) do
		if not (keep and table.find(keep, c)) then
			c:Destroy()
		end
	end
end

function UI.gradient(parent: Instance, colors: { Color3 }, rotation: number?)
	local kps = {}
	for i, c in ipairs(colors) do
		table.insert(kps, ColorSequenceKeypoint.new((i - 1) / math.max(1, #colors - 1), c))
	end
	if #kps == 1 then
		table.insert(kps, ColorSequenceKeypoint.new(1, colors[1]))
	end
	return UI.new("UIGradient", { Color = ColorSequence.new(kps), Rotation = rotation or 45, Parent = parent })
end

-------------------------------------------------------------------------------
-- MONEDAS Y ROBUX CON IMAGEN (Config.Images.COIN / ROBUX)
-- Si hay imagen, se quita el emoji 🪙 (o "⭐ R$") del texto y se pone el
-- icono justo a la izquierda del texto. Sin imagen, el texto queda igual.
-------------------------------------------------------------------------------
local function placeIcon(obj: any, icon: ImageLabel)
	local h = obj.AbsoluteSize.Y * 0.72
	local w = obj.TextBounds.X
	local x = obj.AbsoluteSize.X / 2 - w / 2 - h - 3
	if obj.TextXAlignment == Enum.TextXAlignment.Left then
		x = 0
	end
	icon.Size = UDim2.fromOffset(h, h)
	icon.Position = UDim2.new(0, math.max(0, x), 0.5, 0)
end

function UI.currency(obj: any)
	local text = obj.Text
	local image
	if Config.Images.ROBUX ~= "" and string.find(text, "R$", 1, true) then
		image = Config.Images.ROBUX
		text = string.gsub(string.gsub(text, "⭐%s*", ""), "R%$%s*", "")
	elseif Config.Images.COIN ~= "" and string.find(text, "🪙", 1, true) then
		image = Config.Images.COIN
		text = string.gsub(string.gsub(text, "%s*🪙%s*", " "), "^%s+", "")
	end
	local icon = obj:FindFirstChild("CurrencyIcon") :: ImageLabel?
	if not image then
		if icon then
			icon.Visible = false
		end
		return
	end
	obj.Text = text
	if not icon then
		local newIcon = UI.new("ImageLabel", {
			Name = "CurrencyIcon", AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1,
			ZIndex = obj.ZIndex + 1, Parent = obj,
		}) :: ImageLabel
		icon = newIcon
		obj:GetPropertyChangedSignal("TextBounds"):Connect(function()
			placeIcon(obj, newIcon)
		end)
		obj:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			placeIcon(obj, newIcon)
		end)
	end
	local ic = icon :: ImageLabel
	ic.Image = image
	ic.Visible = true
	placeIcon(obj, ic)
end

-- Pone el texto y el icono de moneda / Robux si corresponde
function UI.setMoney(obj: any, text: string)
	obj.Text = text
	UI.currency(obj)
end

-- Moneda suelta (las que vuelan al contador): imagen si hay, si no el emoji
function UI.coin(props)
	if Config.Images.COIN ~= "" then
		props.Image = Config.Images.COIN
		props.BackgroundTransparency = 1
		return UI.new("ImageLabel", props)
	end
	props.Text = "🪙"
	return UI.label(props)
end

return UI
