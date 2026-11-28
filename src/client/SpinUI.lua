-- Animación de la ruleta diaria (tira de premios que frena en el premio ganado)
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local UI = require(script.Parent.UI)
local L = require(script.Parent.Loc).T

local T = UI.THEME
local SpinUI = {}

local modal, window, strip, resultLabel
local CARD_W = 140
local CARDS = 45
local WIN_AT = 40

local COLORS = {
	coins = Color3.fromRGB(70, 140, 255),
	autoLine = Color3.fromRGB(255, 180, 40),
	revive = Color3.fromRGB(60, 200, 110),
	brush = Color3.fromRGB(200, 80, 255),
}

function SpinUI.init(gui: ScreenGui)
	modal = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(640, 300), BackgroundColor3 = T.bg, Visible = false, ZIndex = 60, Parent = gui,
	})
	UI.corner(modal, 18)
	UI.label({ Position = UDim2.fromOffset(20, 10), Size = UDim2.new(1, -40, 0, 40), Text = L("SPIN_TITLE"), ZIndex = 61, Parent = modal })
	window = UI.new("Frame", {
		Position = UDim2.fromOffset(20, 70), Size = UDim2.new(1, -40, 0, 130), BackgroundColor3 = T.panel,
		ClipsDescendants = true, ZIndex = 61, Parent = modal,
	})
	UI.corner(window, 12)
	strip = UI.new("Frame", { Size = UDim2.fromOffset(CARD_W * CARDS, 130), BackgroundTransparency = 1, ZIndex = 61, Parent = window })
	UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = T.gold, BorderSizePixel = 0, ZIndex = 65, Parent = window,
	})
	resultLabel = UI.label({ Position = UDim2.fromOffset(20, 210), Size = UDim2.new(1, -40, 0, 36), Text = "", TextColor3 = T.gold, ZIndex = 61, Parent = modal })
	UI.button({
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 252), Size = UDim2.fromOffset(160, 36),
		Text = L("CLOSE"), ZIndex = 61, Parent = modal,
	}, function()
		modal.Visible = false
	end)
end

local function randomReward()
	local total = 0
	for _, r in ipairs(Config.Spin.REWARDS) do
		total += r.weight
	end
	local roll = math.random() * total
	for i, r in ipairs(Config.Spin.REWARDS) do
		roll -= r.weight
		if roll <= 0 then
			return i
		end
	end
	return 1
end

-- text ya viene traducido (Loc.T)
function SpinUI.play(index: number, text: string, onDone: (() -> ())?)
	modal.Visible = true
	resultLabel.Text = ""
	UI.clear(strip)
	for i = 1, CARDS do
		local r = Config.Spin.REWARDS[i == WIN_AT and index or randomReward()]
		local card = UI.label({
			Position = UDim2.fromOffset((i - 1) * CARD_W + 5, 10), Size = UDim2.fromOffset(CARD_W - 10, 110),
			BackgroundTransparency = 0, BackgroundColor3 = COLORS[r.kind] or T.panel2, Text = L(r.label, { n = r.amount }), ZIndex = 62, Parent = strip,
		})
		UI.corner(card, 10)
	end
	local windowW = window.AbsoluteSize.X > 0 and window.AbsoluteSize.X or 600
	local jitter = math.random(-CARD_W * 0.35, CARD_W * 0.35)
	local target = -((WIN_AT - 0.5) * CARD_W - windowW / 2 + jitter)
	strip.Position = UDim2.fromOffset(0, 0)
	local tween = TweenService:Create(strip, TweenInfo.new(5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(target, 0),
	})
	tween:Play()
	tween.Completed:Connect(function()
		resultLabel.Text = text
		if onDone then
			onDone()
		end
	end)
end

return SpinUI
