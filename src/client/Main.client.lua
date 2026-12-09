-- Punto de entrada del cliente: HUD del lobby, avisos, sonidos y red
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Prices = require(Shared.Prices)
local Client = script.Parent
local Loc = require(Client.Loc)
local Music = require(Client.Music)
local UI = require(Client.UI)
local GameUI = require(Client.GameUI)
local MiniGameUI = require(Client.MiniGameUI)
local ShopUI = require(Client.ShopUI)
local SpinUI = require(Client.SpinUI)
local BonusFx = require(Client.BonusFx)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Net")
local T = UI.THEME

-- Traductor del jugador (antes de crear cualquier texto)
Loc.init()
local L = Loc.T

local profile = nil
local function send(kind: string, ...)
	remote:FireServer(kind, ...)
end
local function getProfile()
	return profile
end

local gui = UI.new("ScreenGui", {
	Name = "ConnectGui", ResetOnSpawn = false, IgnoreGuiInset = false, AutoLocalize = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
})

-------------------------------------------------------------------------------
-- SONIDOS
-------------------------------------------------------------------------------
local SOUND_LISTS = {
	connect = Config.Sounds.CONNECT,
	death = Config.Sounds.DEATH,
	win = Config.Sounds.WIN,
	spin = Config.Sounds.SPIN,
	bonus = Config.Sounds.BONUS,
	coin = Config.Sounds.COIN,
}
local function playSound(kind: string)
	local list = SOUND_LISTS[kind]
	if not list or #list == 0 then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = list[math.random(#list)]
	s.Volume = Config.Sounds.VOLUME * (kind == "coin" and 0.5 or 1)
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(15, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

-------------------------------------------------------------------------------
-- AVISOS
-------------------------------------------------------------------------------
local toast = UI.label({
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(0.5, 0, 0, 36),
	BackgroundTransparency = 0.25, BackgroundColor3 = Color3.new(0, 0, 0), Visible = false, ZIndex = 100,
	Font = Enum.Font.GothamMedium, Parent = gui,
})
UI.corner(toast, 10)
local toastToken = 0
local function showToast(text: string)
	toastToken += 1
	local tok = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(3.5, function()
		if toastToken == tok then
			toast.Visible = false
		end
	end)
end

-------------------------------------------------------------------------------
-- HUD DEL LOBBY
-------------------------------------------------------------------------------
local hud = UI.new("Frame", {
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(230, 250),
	BackgroundTransparency = 1, ZIndex = 40, Parent = gui,
})
UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = hud })
local function hudLabel(order: number, color: Color3?)
	local l = UI.label({
		LayoutOrder = order, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 0.3,
		BackgroundColor3 = T.bg, TextColor3 = color or T.text, Text = "", ZIndex = 40, Parent = hud,
	})
	UI.corner(l, 8)
	return l
end
local gemsLabel = hudLabel(1, T.gold)
local streakLabel = hudLabel(2)
local tokensLabel = hudLabel(3)
local spinLabel = hudLabel(4)
UI.button({ LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 40), Text = L("HUD_SHOP"), ZIndex = 40, Parent = hud }, function()
	ShopUI.open()
end)
local vipButton = UI.button({
	LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 40), Text = L("HUD_VIP", { price = Config.VIP.PRICE }),
	BackgroundColor3 = T.gold, TextColor3 = Color3.new(0, 0, 0), ZIndex = 40, Parent = hud,
}, function()
	ShopUI.open("vip")
end)

local function refreshHud()
	if not profile then
		return
	end
	UI.setMoney(gemsLabel, "🪙 " .. profile.gems)
	streakLabel.Text = L("HUD_STREAK", { streak = profile.streak, wins = profile.wins })
	tokensLabel.Text = L("HUD_TOKENS", { revive = profile.tokens.revive })
	vipButton.Visible = not profile.vip
	UI.setMoney(vipButton, L("HUD_VIP", { price = Prices.pass(Config.VIP.GAMEPASS_ID, Config.VIP.PRICE) }))
end

local function hoursMinutes(left: number)
	return { h = left // 3600, m = string.format("%02d", (left % 3600) // 60) }
end

-- El texto de la ruleta solo se recalcula cuando cambia el minuto
local lastSpinText = nil
RunService.Heartbeat:Connect(function()
	hud.Visible = not GameUI.isOpen() and not MiniGameUI.isOpen()
	if profile then
		local left = profile.nextSpin - workspace:GetServerTimeNow()
		local key = left <= 0 and "ready" or string.format("%d", left // 60)
		if key ~= lastSpinText then
			lastSpinText = key
			spinLabel.Text = left <= 0 and L("HUD_SPIN_READY") or L("HUD_SPIN_IN", hoursMinutes(left))
		end
	end
end)

-------------------------------------------------------------------------------
-- RED
-------------------------------------------------------------------------------
Music.init()
Music.set("lobby")

GameUI.init(gui, send, getProfile)
MiniGameUI.init(gui, send, getProfile)
ShopUI.init(gui, send, getProfile)
SpinUI.init(gui)
BonusFx.init(gui)

local spinning = false

remote.OnClientEvent:Connect(function(kind: string, a, b, c)
	if kind == "profile" then
		profile = a
		if not spinning then
			refreshHud()
		end
		ShopUI.refresh()
		GameUI.onProfile()
		MiniGameUI.onProfile()
	elseif kind == "toast" then
		-- a = clave de Strings, b = parámetros
		showToast(L(a, b))
	elseif kind == "sound" then
		playSound(a)
	elseif kind == "game:state" then
		-- Juegos de papel (puntos y cajas, pintar cuadros) o conecta los números
		if a.game == "dots" or a.game == "paint" then
			MiniGameUI.setState(a)
		else
			GameUI.setState(a)
		end
		Music.forPhase(a.phase)
	elseif kind == "game:cells" then
		MiniGameUI.cells(a, b)
	elseif kind == "game:close" then
		GameUI.close()
		MiniGameUI.close()
		Music.set("lobby")
	elseif kind == "game:strokeStart" then
		GameUI.strokeStart(a, b, c)
	elseif kind == "game:point" then
		GameUI.point(a, b)
	elseif kind == "game:strokeEnd" then
		GameUI.strokeEnd()
	elseif kind == "game:bonus" then
		playSound("bonus")
		GameUI.bonus(a, playSound)
	elseif kind == "game:reviveOffer" then
		GameUI.showRevive(a)
	elseif kind == "game:reviveClose" then
		GameUI.hideRevive()
	elseif kind == "game:results" then
		if a.game == "dots" or a.game == "paint" then
			MiniGameUI.showResults(a)
		else
			GameUI.showResults(a)
		end
	elseif kind == "spin:result" then
		spinning = true
		playSound("spin")
		-- a = índice del premio, b = clave del resultado, c = parámetros
		SpinUI.play(a, L(b, c), function()
			spinning = false
			refreshHud()
		end)
	elseif kind == "spin:wait" then
		local left = a - workspace:GetServerTimeNow()
		showToast(L("SPIN_COME_BACK", hoursMinutes(math.max(0, left))))
	end
end)

send("hello")
