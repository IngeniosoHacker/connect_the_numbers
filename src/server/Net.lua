-- Un solo RemoteEvent para todo: Net.send(player, "tipo", ...) / Net.on("tipo", fn)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remote = ReplicatedStorage:FindFirstChild("Net")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "Net"
	remote.Parent = ReplicatedStorage
end

local Net = {}
local handlers: { [string]: (Player, ...any) -> () } = {}

function Net.send(player: Player, kind: string, ...)
	if player.Parent then
		remote:FireClient(player, kind, ...)
	end
end

function Net.sendMany(players: { Player }, kind: string, ...)
	for _, p in ipairs(players) do
		Net.send(p, kind, ...)
	end
end

function Net.sendAll(kind: string, ...)
	remote:FireAllClients(kind, ...)
end

function Net.on(kind: string, fn: (Player, ...any) -> ())
	handlers[kind] = fn
end

remote.OnServerEvent:Connect(function(player, kind, ...)
	if type(kind) ~= "string" then
		return
	end
	local fn = handlers[kind]
	if fn then
		local ok, err = pcall(fn, player, ...)
		if not ok then
			warn("[Net] error en '" .. kind .. "': " .. tostring(err))
		end
	end
end)

return Net
