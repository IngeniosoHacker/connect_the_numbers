-- Tabla de victorias + podio con los 3 mejores bailando
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Strings = require(Shared.Strings)
local PlayerData = require(script.Parent.PlayerData)
local Lobby = require(script.Parent.Lobby)
local Paper = require(script.Parent.Paper)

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
	-- Pizarra verde con marco de madera, repisa con tizas y patas de lápiz
	local cf = spot * BOARD_OFFSET
	local board = Paper.part({
		Name = "Leaderboard", Size = Vector3.new(16, 14, 0.6), CFrame = cf,
		Color = Paper.COLORS.chalkboard, Parent = folder,
	})
	local wood = Color3.fromRGB(190, 135, 80)
	for _, f in ipairs({ { 0, 7.5, 18, 1 }, { 0, -7.5, 18, 1 }, { -8.5, 0, 1, 16 }, { 8.5, 0, 1, 16 } }) do
		Paper.part({
			Name = "BoardFrame", Size = Vector3.new(f[3], f[4], 0.9), CFrame = cf * CFrame.new(f[1], f[2], 0),
			Color = wood, Material = Enum.Material.Wood, Parent = folder,
		})
	end
	Paper.part({
		Name = "ChalkTray", Size = Vector3.new(16, 0.3, 1.4), CFrame = cf * CFrame.new(0, -7.9, -0.8),
		Color = wood, Material = Enum.Material.Wood, Parent = folder,
	})
	Paper.rod((cf * CFrame.new(-4, -7.55, -1)).Position, (cf * CFrame.new(-2.4, -7.55, -1)).Position, 0.4, Paper.COLORS.white, folder, "Chalk")
	Paper.rod((cf * CFrame.new(3, -7.55, -1)).Position, (cf * CFrame.new(4.3, -7.55, -1)).Position, 0.4, Color3.fromRGB(255, 180, 200), folder, "Chalk")
	-- Patas: dos lápices apoyados por detrás, como un caballete
	for _, x in ipairs({ -6, 6 }) do
		local foot = (cf * CFrame.new(x, -9, 5)).Position
		local top = (cf * CFrame.new(x, 4, 0.5)).Position
		Paper.pencil(foot, (top - foot).Unit, (top - foot).Magnitude, 0.9, nil, folder, true)
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(800, 700)
	gui.LightInfluence = 0.3
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 80)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.PermanentMarker
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 240, 170) -- tiza amarilla
	title.Text = Strings.LEADERBOARD_TITLE
	title.Parent = gui
	local underline = Instance.new("Frame")
	underline.BorderSizePixel = 0
	underline.BackgroundColor3 = Color3.fromRGB(240, 240, 235)
	underline.BackgroundTransparency = 0.3
	underline.Position = UDim2.new(0.15, 0, 0, 80)
	underline.Size = UDim2.new(0.7, 0, 0, 4)
	underline.Parent = gui
	for i = 1, Config.Leaderboard.SIZE do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.new(0, 40, 0, 92 + (i - 1) * 59)
		row.Size = UDim2.new(1, -80, 0, 52)
		row.BackgroundTransparency = 1
		row.Font = Enum.Font.PatrickHand
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.fromRGB(245, 245, 240) -- tiza blanca
		row.AutoLocalize = false -- solo nombres y números
		row.Text = ""
		row.Parent = gui
		rows[i] = row
	end
	-- Podio: pilas de libros (el libro de arriba, del color de la medalla)
	for idx, p in ipairs(PODIUM) do
		local base = spot * CFrame.new(p.offset)
		local count = ({ 4, 3, 2 })[idx] or 2
		local h = p.height / count
		for k = 1, count do
			local bcf = base * CFrame.new(0, (k - 0.5) * h, 0) * CFrame.Angles(0, (k % 2 == 0) and 0.12 or -0.08, 0)
			local color = (k == count) and p.color or Paper.PAPERS[(k + idx) % #Paper.PAPERS + 1]
			Paper.book(bcf, 5.2, h, 4.2, color, folder)
		end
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
