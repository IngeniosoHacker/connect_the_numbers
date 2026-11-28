-- Ruleta diaria: un giro gratis cada 24 h con premios que normalmente cuestan Robux
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Strings = require(Shared.Strings)
local Rules = require(Shared.Rules)
local PlayerData = require(script.Parent.PlayerData)
local Net = require(script.Parent.Net)
local Lobby = require(script.Parent.Lobby)
local Clay = require(script.Parent.Clay)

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
		-- Estilo plastilina: aro coral, cara crema con "caramelos" de colores
		-- alrededor, botón central, aguja arriba y pie redondeado
		local spot = Lobby.spot("wheel")
		local model = Instance.new("Model")
		model.Name = "RuletaModelo"
		local axis = CFrame.Angles(0, math.rad(90), 0) -- eje del cilindro hacia la avenida
		local center = spot * CFrame.new(0, 8.5, 5)
		wheel = Clay.part({
			Name = "Ruleta", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 12.6, 12.6),
			CFrame = center * axis, Color = Color3.fromRGB(255, 120, 130), Parent = folder,
		})
		Clay.part({
			Name = "RuletaCara", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 11, 11),
			CFrame = center * axis, Color = Clay.COLORS.cream, Parent = model,
		})
		for k = 0, 7 do
			local a = k / 8 * math.pi * 2
			local p = (center * CFrame.new(math.cos(a) * 3.9, math.sin(a) * 3.9, -0.7)).Position
			Clay.ball(p, 2, Clay.CANDY[k % #Clay.CANDY + 1], model, "RuletaCaramelo")
		end
		Clay.ball((center * CFrame.new(0, 0, -0.8)).Position, 2.4, Clay.COLORS.white, model, "RuletaBoton")
		Clay.capsule((center * CFrame.new(0, 7.2, -0.8)).Position, (center * CFrame.new(0, 5.6, -0.8)).Position, 0.9, Color3.fromRGB(255, 90, 110), model, "RuletaAguja")
		Clay.post((spot * CFrame.new(0, 0, 6)).Position, 8.5, 1.8, Clay.COLORS.ink, model, "RuletaPoste")
		Clay.discTop((spot * CFrame.new(0, 0, 6)).Position, spot.Y + 0.6, 0.6, 6, Clay.COLORS.ink, model, "RuletaBase")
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
