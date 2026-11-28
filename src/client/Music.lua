--[[
	Música de fondo (solo en el cliente):
	  - "lobby": ambiental en el parque y en la mesa antes de empezar / resultados
	  - "game":  tensa mientras se juega la partida (turnos y ventana de revivir)
	Los IDs están en Config.Music. Si un ID está vacío, esa música no suena.
]]
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Music = {}

local tracks: { [string]: Sound } = {}
local current: string? = nil

local function makeTrack(name: string, id: string)
	if id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "Music_" .. name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.Parent = SoundService
	tracks[name] = s
end

function Music.init()
	makeTrack("lobby", Config.Music.LOBBY)
	makeTrack("game", Config.Music.GAME)
end

-- Cambia de música con un fundido. mode = "lobby" | "game"
function Music.set(mode: string)
	if mode == current then
		return
	end
	current = mode
	local fade = TweenInfo.new(Config.Music.FADE, Enum.EasingStyle.Sine)
	for name, s in pairs(tracks) do
		if name == mode then
			if not s.IsPlaying then
				s.TimePosition = 0
				s:Play()
			end
			TweenService:Create(s, fade, { Volume = Config.Music.VOLUME }):Play()
		else
			local t = TweenService:Create(s, fade, { Volume = 0 })
			t.Completed:Connect(function()
				if current ~= name then
					s:Stop()
				end
			end)
			t:Play()
		end
	end
end

-- La música tensa suena solo con la partida en marcha
function Music.forPhase(phase: string?)
	Music.set((phase == "playing" or phase == "revive") and "game" or "lobby")
end

return Music
