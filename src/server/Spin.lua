-- Ruleta diaria: un giro gratis cada 24 h con premios que normalmente cuestan Robux
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Strings = require(Shared.Strings)
local Rules = require(Shared.Rules)
local PlayerData = require(script.Parent.PlayerData)
local Net = require(script.Parent.Net)
local Lobby = require(script.Parent.Lobby)
local Paper = require(script.Parent.Paper)

local Spin = {}
local busy: { [Player]: boolean } = {}

local function pickReward(): number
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

-- Entrega el premio y devuelve el texto del resultado (clave + parámetros)
local function grant(player: Player, d, reward): (string, { [string]: any }?)
	if reward.kind == "coins" then
		d.gems += reward.amount
	elseif reward.kind == "autoLine" then
		d.tokens.autoLine += reward.amount
	elseif reward.kind == "revive" then
		d.tokens.revive += reward.amount
	elseif reward.kind == "brush" then
		local nextBrush = Rules.nextBrush(d.brushTier, d.vip)
		if nextBrush then
			d.brushTier = nextBrush.tier
			return "SPIN_BRUSH_WON", { px = nextBrush.px }
		end
		d.gems += 500 -- ya tenía el más fino
		return "SPIN_BRUSH_MAXED", { coins = 500 }
	end
	return "SPIN_WON", { prize = { key = reward.label, params = { n = reward.amount } } }
end

local function trySpin(player: Player)
	local d = PlayerData.get(player)
	if not d or busy[player] then
		return
	end
	local nowT = os.time()
	local ready = d.lastSpin + Config.Spin.COOLDOWN
	if nowT < ready then
		Net.send(player, "spin:wait", ready)
		return
	end
	busy[player] = true
	d.lastSpin = nowT
	local index = pickReward()
	local key, params = grant(player, d, Config.Spin.REWARDS[index])
	Net.send(player, "spin:result", index, key, params)
	task.delay(6, function()
		-- El perfil se actualiza al terminar la animación
		PlayerData.changed(player)
		busy[player] = nil
	end)
	task.spawn(PlayerData.save, player)
end

function Spin.init()
	local folder = Lobby.folder()
	local wheel = folder:FindFirstChild("Ruleta")
	if not wheel then
		-- En su plaza del parque, de cara a la avenida
		-- Molinillo de papel (origami): cuatro aspas de colores con la punta
		-- doblada hacia delante, clavado con una chincheta en un lápiz
		local spot = Lobby.spot("wheel")
		local model = Instance.new("Model")
		model.Name = "RuletaModelo"
		local center = spot * CFrame.new(0, 9, 4.4) -- mira hacia la avenida (-Z local)
		local R = 6.5
		local function P(x: number, y: number, z: number): Vector3
			return (center * CFrame.new(x, y, z)).Position
		end
		local corners = { { R, R }, { -R, R }, { -R, -R }, { R, -R } }
		for k = 1, 4 do
			local c1, c2 = corners[k], corners[k % 4 + 1]
			local mid = { (c1[1] + c2[1]) / 2, (c1[2] + c2[2]) / 2 }
			local color = Paper.PAPERS[({ 1, 3, 5, 6 })[k]]
			-- aspa: centro → esquina (doblada hacia el jugador) → mitad del lado
			Paper.tri(P(0, 0, 0), P(c1[1], c1[2], -1.4), P(mid[1], mid[2], 0), color, model, 0.15, "Blade")
			Paper.tri(P(0, 0, 0), P(mid[1], mid[2], 0), P(mid[1] * 0.5 + c2[1] * 0.1, mid[2] * 0.5 + c2[2] * 0.1, 0.05),
				Paper.light(color, 0.35), model, 0.12, "BladeFold")
		end
		wheel = Paper.part({
			Name = "Ruleta", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 1.8, 1.8),
			CFrame = center * CFrame.new(0, 0, -0.6) * CFrame.Angles(0, math.rad(90), 0),
			Color = Color3.fromRGB(255, 90, 110), Parent = folder,
		})
		Paper.pencil((spot * CFrame.new(0, 0, 5.4)).Position, Vector3.new(0, 1, 0), 9.4, 1.2, nil, model, false)
		model.Parent = folder
		Lobby.billboard(wheel, Strings.SIGN_WHEEL, 8)
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Strings.WHEEL_PROMPT_ACTION
	prompt.ObjectText = Strings.WHEEL_PROMPT_OBJECT
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = wheel
	prompt.Triggered:Connect(trySpin)

	Net.on("spin:try", trySpin)
	game:GetService("Players").PlayerRemoving:Connect(function(p)
		busy[p] = nil
	end)
end

return Spin
