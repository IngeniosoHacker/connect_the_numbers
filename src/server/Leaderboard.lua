-- Tabla de victorias + podio con los 3 mejores bailando
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Strings = require(Shared.Strings)
local PlayerData = require(script.Parent.PlayerData)
local Lobby = require(script.Parent.Lobby)
local Clay = require(script.Parent.Clay)

local Leaderboard = {}

-- Posiciones relativas a la plaza del leaderboard (su CFrame mira hacia la avenida)
-- Tabla a la izquierda y podio a la derecha (vistos desde la avenida)
local BOARD_OFFSET = CFrame.new(-6, 9, 7) * CFrame.Angles(0, math.rad(-12), 0)
local PODIUM = {
	{ offset = Vector3.new(8, 0, 2), height = 6, color = Color3.fromRGB(255, 214, 90), medal = "🥇" },
	{ offset = Vector3.new(2.5, 0, 2.5), height = 4.5, color = Color3.fromRGB(215, 225, 245), medal = "🥈" },
	{ offset = Vector3.new(13.5, 0, 2.5), height = 3, color = Color3.fromRGB(240, 170, 120), medal = "🥉" },
}
local spot: CFrame = CFrame.new()

local nameCache: { [number]: string } = {}
local podiumModels: { [number]: { userId: number, model: Model } } = {}
local rows: { TextLabel } = {}

local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	nameCache[userId] = ok and name or ("#" .. userId)
	return nameCache[userId]
end

local function buildBoard(folder: Instance)
	-- Placa redondeada de plastilina (lila) con filas en "píldoras" suaves
	local board = Clay.plaque(spot * BOARD_OFFSET, 16, 14, 1.2, 1.5, Color3.fromRGB(120, 100, 215), folder, "Leaderboard")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(800, 700)
	gui.LightInfluence = 0.15
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 80)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 226, 110)
	title.TextStrokeColor3 = Clay.COLORS.ink
	title.TextStrokeTransparency = 0.4
	title.Text = Strings.LEADERBOARD_TITLE
	title.Parent = gui
	for i = 1, Config.Leaderboard.SIZE do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.new(0, 24, 0, 84 + (i - 1) * 60)
		row.Size = UDim2.new(1, -48, 0, 52)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BackgroundTransparency = (i % 2 == 1) and 0.82 or 0.9
		row.BorderSizePixel = 0
		row.Font = Enum.Font.FredokaOne
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.new(1, 1, 1)
		row.AutoLocalize = false -- solo nombres y números
		row.Text = ""
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = row
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 18)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.Parent = row
		row.Parent = gui
		rows[i] = row
	end
	-- Podio: columnas redondas con borde de color más intenso y cojín arriba
	for _, p in ipairs(PODIUM) do
		local base = (spot * CFrame.new(p.offset)).Position
		Clay.discTop(base, base.Y + 0.5, 0.5, 6, Clay.deep(p.color, 0.2), folder, "PodioBase")
		Clay.discTop(base, base.Y + p.height - 0.3, p.height - 0.3, 5, p.color, folder, "Podio")
		Clay.discTop(base, base.Y + p.height, 0.6, 4.4, Clay.light(p.color, 0.35), folder, "PodioTop")
	end
end

local function fetchTop(): { { userId: number, wins: number } }
	local list = {}
	local store = PlayerData.winsStore
	if store then
		local ok, pages = pcall(function()
			return store:GetSortedAsync(false, Config.Leaderboard.SIZE)
		end)
		if ok and pages then
			for _, entry in ipairs(pages:GetCurrentPage()) do
				table.insert(list, { userId = tonumber(entry.key) or 0, wins = entry.value })
			end
			return list
		end
	end
	-- Sin DataStore (p. ej. en Studio): usa los jugadores conectados
	for _, plr in ipairs(Players:GetPlayers()) do
		local d = PlayerData.get(plr)
		if d then
			table.insert(list, { userId = plr.UserId, wins = d.wins })
		end
	end
	table.sort(list, function(a, b)
		return a.wins > b.wins
	end)
	return list
end

local function placeDancer(rank: number, userId: number, wins: number, folder: Instance)
	local slot = podiumModels[rank]
	if slot and slot.userId == userId then
		return
	end
	if slot then
		slot.model:Destroy()
		podiumModels[rank] = nil
	end
	if userId <= 0 then
		return
	end
	local ok, model = pcall(function()
		local desc = Players:GetHumanoidDescriptionFromUserId(userId)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		return
	end
	local p = PODIUM[rank]
	model.Name = "Top" .. rank
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = true
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local hip = hum and hum.HipHeight or 2
	model:PivotTo(spot * CFrame.new(p.offset + Vector3.new(0, p.height + hip + 1, 0)))
	model.Parent = folder

	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = hum
		local anim = Instance.new("Animation")
		anim.AnimationId = Config.Leaderboard.DANCES[rank] or Config.Leaderboard.DANCES[1]
		local okAnim, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if okAnim and track then
			track.Looped = true
			track:Play()
		end
	end
	if root then
		Lobby.billboard(root, p.medal .. " " .. nameOf(userId) .. " · " .. wins, 4, UDim2.fromScale(8, 1.5), false)
	end
	podiumModels[rank] = { userId = userId, model = model }
end

local function refresh(folder: Instance)
	local top = fetchTop()
	for i, row in ipairs(rows) do
		local e = top[i]
		row.Text = e and string.format("%d. %s — %d", i, nameOf(e.userId), e.wins) or ""
	end
	for rank = 1, 3 do
		local e = top[rank]
		if e and e.wins > 0 then
			placeDancer(rank, e.userId, e.wins, folder)
		else
			placeDancer(rank, 0, 0, folder)
		end
	end
end

function Leaderboard.init()
	local folder = Lobby.folder()
	spot = Lobby.spot("leaderboard")
	buildBoard(folder)
	task.spawn(function()
		task.wait(5)
		while true do
			local ok, err = pcall(refresh, folder)
			if not ok then
				warn("[Leaderboard] " .. tostring(err))
			end
			task.wait(Config.Leaderboard.REFRESH)
		end
	end)
end

return Leaderboard
