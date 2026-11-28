-- Pequeñas utilidades para crear interfaz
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

return UI
