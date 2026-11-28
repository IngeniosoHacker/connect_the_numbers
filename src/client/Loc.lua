--[[
	Traducción en el cliente: Loc.T("TURN_OF", { name = "Ana" }) → "Turno de Ana".

	Usa el Translator del jugador (LocalizationService, tabla GameStrings + tabla
	en la nube) y, ante cualquier error o clave sin traducir, el inglés de Strings.

	Parámetros especiales:
	  - un valor { key = "CLAVE", params = {...} } se traduce antes de insertarlo
	    (p. ej. el nombre de un objeto o de una zona);
	  - el parámetro "reason" es un código de muerte ("HIT_LINE") y se traduce
	    con la clave REASON_<código>.
]]
local Players = game:GetService("Players")
local LocalizationService = game:GetService("LocalizationService")

local Strings = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Strings"))

local Loc = {}

local translator: Translator? = nil

-- Llamar una vez al arrancar el cliente (puede esperar unos instantes)
function Loc.init()
	local ok, result = pcall(function()
		return LocalizationService:GetTranslatorForPlayerAsync(Players.LocalPlayer)
	end)
	if ok then
		translator = result
	else
		warn("[Loc] No se pudo obtener el Translator, se usará inglés: " .. tostring(result))
	end
end

local function english(key: string, args: { [string]: string }): string
	local text = Strings[key]
	if not text then
		return key
	end
	return (string.gsub(text, "{(%w+)}", function(name)
		return args[name] or ("{" .. name .. "}")
	end))
end

function Loc.T(key: string, params: { [string]: any }?): string
	local args: { [string]: string } = {}
	if params then
		for name, value in pairs(params) do
			if type(value) == "table" and type(value.key) == "string" then
				args[name] = Loc.T(value.key, value.params)
			elseif name == "reason" and type(value) == "string" then
				args[name] = Loc.T("REASON_" .. value)
			else
				args[name] = tostring(value)
			end
		end
	end
	if translator then
		local ok, text = pcall(function()
			return (translator :: Translator):FormatByKey(key, args)
		end)
		if ok and type(text) == "string" and text ~= "" then
			return text
		end
	end
	return english(key, args)
end

-- Mensaje enviado por el servidor: { key = "...", params = {...} } (o nil)
function Loc.message(msg: any): string
	if type(msg) == "table" and type(msg.key) == "string" then
		return Loc.T(msg.key, msg.params)
	end
	return ""
end

return Loc
