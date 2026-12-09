--[[
	AVISO DE BONUS + MONEDAS VOLANDO

	Cuando el jugador une una pareja con bonus (⚡ rápida y/o 🧩🧠🔥 camino difícil):
	  1) Aparece una tarjeta de papel que "salta" con el nombre del bonus y +N 🪙.
	     Cuanto más difícil, más grande y vistosa (la 🔥 épica tiembla y suelta chispas).
	  2) Salen monedas del final de la línea, se esparcen un poco y vuelan en curva
	     hasta el contador de monedas. Cada moneda que llega suma su parte al contador
	     (onCoin) y le da un pequeño "bote".
]]
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UI)

local BonusFx = {}

local layer: Frame

-- Estilo por nivel de dificultad (0 = solo rápida)
local STYLES = {
	[0] = { color = Color3.fromRGB(60, 140, 255), size = 0.8, hold = 1.1 },
	[1] = { color = Color3.fromRGB(40, 170, 90), size = 0.9, hold = 1.2 },
	[2] = { color = Color3.fromRGB(150, 80, 230), size = 1.0, hold = 1.4 },
	[3] = { color = Color3.fromRGB(255, 90, 30), size = 1.2, hold = 1.8 },
}
local PAPER = Color3.fromRGB(255, 250, 238)
local GOLD = Color3.fromRGB(255, 190, 30)
local MAX_COINS = 10

local function tween(obj: Instance, t: number, props, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

function BonusFx.init(gui: ScreenGui)
	layer = UI.new("Frame", {
		Name = "BonusFx", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 90, Parent = gui,
	})
end

local function center(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

-- Bote del contador cuando llega una moneda
local function pulse(target: GuiObject)
	local scale = target:FindFirstChild("PulseScale") :: UIScale?
	if not scale then
		local s = Instance.new("UIScale")
		s.Name = "PulseScale"
		s.Parent = target
		scale = s
	end
	local sc = scale :: UIScale
	sc.Scale = 1.18
	tween(sc, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Chispas que salen disparadas desde un punto (solo en la 🔥 épica)
local function sparkBurst(at: Vector2, color: Color3)
	local n = 12
	for k = 1, n do
		local ang = (k / n) * math.pi * 2 + math.random() * 0.4
		local dist = 110 + math.random() * 70
		local s = UI.label({
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y),
			Size = UDim2.fromOffset(26, 26), Text = if k % 2 == 0 then "✨" else "⭐",
			TextColor3 = color, Rotation = math.random(-40, 40), ZIndex = 92, Parent = layer,
		})
		local target = at + Vector2.new(math.cos(ang), math.sin(ang)) * dist
		tween(s, 0.6, { Position = UDim2.fromOffset(target.X, target.Y), Rotation = s.Rotation + 180 })
		task.delay(0.35, function()
			tween(s, 0.3, { TextTransparency = 1 })
		end)
		task.delay(0.7, function()
			s:Destroy()
		end)
	end
end

local function showCard(at: Vector2, title: string, subtitle: string?, coins: number, level: number)
	local st = STYLES[level] or STYLES[0]
	local w, h = 300 * st.size, (subtitle and 130 or 108) * st.size
	local card = UI.new("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(w, h), BackgroundColor3 = PAPER, Rotation = -4, ZIndex = 91, Parent = layer,
	})
	UI.corner(card, 14)
	UI.new("UIStroke", { Color = st.color, Thickness = 4, Parent = card })
	local scale = UI.new("UIScale", { Scale = 0, Parent = card })
	-- Cinta de color arriba, como un post-it
	UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = st.color, BorderSizePixel = 0, ZIndex = 92, Parent = card,
	})
	local rows = { { title, st.color, Enum.Font.GothamBlack, 0.42 } }
	if subtitle then
		table.insert(rows, { subtitle, Color3.fromRGB(80, 70, 130), Enum.Font.GothamBold, 0.2 })
	end
	table.insert(rows, { "+" .. coins .. " 🪙", GOLD, Enum.Font.GothamBlack, subtitle and 0.3 or 0.38 })
	local y = 0.1
	for _, r in ipairs(rows) do
		local lbl = UI.label({
			Position = UDim2.fromScale(0.06, y), Size = UDim2.fromScale(0.88, r[4]),
			Text = r[1], TextColor3 = r[2], Font = r[3], ZIndex = 93, Parent = card,
		})
		UI.currency(lbl)
		UI.new("UIStroke", { Color = Color3.fromRGB(60, 50, 40), Thickness = 1.5, Transparency = 0.4, Parent = lbl })
		y += r[4] + 0.02
	end

	-- Entrada: salta desde 0 con rebote
	tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(card, 0.35, { Rotation = 3 }, Enum.EasingStyle.Back)
	if level >= 3 then
		task.delay(0.15, function()
			sparkBurst(at, st.color)
		end)
		-- Temblor
		task.delay(0.35, function()
			for k = 1, 6 do
				if not card.Parent then
					break
				end
				card.Rotation = 3 + (k % 2 == 0 and 5 or -5) * (1 - k / 7)
				task.wait(0.05)
			end
			card.Rotation = 3
		end)
	end
	-- Salida: sube y se desvanece
	task.delay(0.35 + st.hold, function()
		tween(card, 0.4, { Position = UDim2.fromOffset(at.X, at.Y - 50), GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.45, function()
			card:Destroy()
		end)
	end)
end

local function bezier(a: Vector2, c: Vector2, b: Vector2, t: number): Vector2
	local u = 1 - t
	return a * (u * u) + c * (2 * u * t) + b * (t * t)
end

local function flyCoins(from: Vector2, target: GuiObject, coins: number, onCoin: (number) -> ())
	local n = math.clamp(coins, 1, MAX_COINS)
	local base, extra = coins // n, coins % n
	for k = 1, n do
		local share = base + (k <= extra and 1 or 0)
		local coin = UI.coin({
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y),
			Size = UDim2.fromOffset(30, 30), ZIndex = 94, Parent = layer,
		})
		-- 1) Se esparcen alrededor del final de la línea
		local ang = math.random() * math.pi * 2
		local spread = from + Vector2.new(math.cos(ang), math.sin(ang)) * (25 + math.random() * 45)
		tween(coin, 0.25, { Position = UDim2.fromOffset(spread.X, spread.Y) })
		-- 2) Vuelan en curva al contador, una detrás de otra
		task.delay(0.45 + (k - 1) * 0.07, function()
			local start = spread
			local dur = 0.55
			local t0 = os.clock()
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local t = math.min(1, (os.clock() - t0) / dur)
				local e = t * t -- acelera al final
				local goal = center(target) -- por si el contador se mueve
				local ctrl = Vector2.new((start.X + goal.X) / 2, math.min(start.Y, goal.Y) - 120)
				local p = bezier(start, ctrl, goal, e)
				coin.Position = UDim2.fromOffset(p.X, p.Y)
				coin.Size = UDim2.fromOffset(30 - 10 * e, 30 - 10 * e)
				if t >= 1 then
					conn:Disconnect()
					coin:Destroy()
					pulse(target)
					onCoin(share)
				end
			end)
		end)
	end
end

--[[
	opts = {
		title, subtitle?, coins, level (0..3),
		from: Vector2      -- de dónde salen las monedas (final de la línea)
		cardAt: Vector2    -- dónde aparece la tarjeta
		target: GuiObject  -- contador de monedas
		onCoin(n)          -- se llama al llegar cada moneda con su parte
	}
]]
function BonusFx.play(opts)
	showCard(opts.cardAt, opts.title, opts.subtitle, opts.coins, opts.level)
	if opts.target and opts.target.Visible then
		flyCoins(opts.from, opts.target, opts.coins, opts.onCoin)
	else
		opts.onCoin(opts.coins)
	end
end

return BonusFx
