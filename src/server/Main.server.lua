-- Punto de entrada del servidor
local Server = script.Parent

require(Server.PlayerData).init()
require(Server.Monetization).init()
require(Server.Shop).init()
require(Server.Lobby).init()
require(Server.Spin).init()
require(Server.Leaderboard).init()

print("[Notebook Games] servidor listo")
