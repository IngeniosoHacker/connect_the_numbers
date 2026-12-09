--!strict
--[[
	Los precios de aquí son de respaldo: cuando el productId no es 0, la interfaz
	muestra el precio real configurado en Roblox (compatible con Price Optimization
	y Regional Pricing). Precios calculados en el análisis económico.

	CONFIGURACIÓN DEL JUEGO — todo lo ajustable está aquí.

	IDs de Roblox que DEBES rellenar (Creator Dashboard → tu experiencia → Monetization):
	  - Developer Products: uno por cada precio escalonado (pincel, revivir).
	  - Game Pass: VIP.
	  - Imágenes de formas: sube las PNG incluidas y pega su ID en Catalog.SHAPES.
	  - Sonidos: busca sonidos de memes en el Creator Store y pega sus IDs en Sounds.

	Mientras un productId sea 0, en Roblox Studio la compra se simula gratis
	(para que puedas probar todo). En el juego publicado, un ID 0 no se puede comprar.
]]

local Config = {}

Config.DATASTORE_NAME = "LineasNumeradas_v1"
Config.STUDIO_SIMULATE_PURCHASES = true -- solo afecta a productId = 0 dentro de Studio
Config.STUDIO_TEST_VIP = false          -- pon true para probar el VIP en Studio

-------------------------------------------------------------------------------
-- MESAS
-------------------------------------------------------------------------------
Config.Table = {
	MIN_PLAYERS = 2,    -- mínimo para empezar (en todas las zonas)
	COUNTDOWN = 12,     -- segundos de cuenta atrás cuando hay suficientes jugadores
	FULL_COUNTDOWN = 3, -- cuenta atrás corta cuando la mesa se llena

	-- Zonas del parque: una por JUEGO (los clásicos del colegio cuando no hay maestro).
	--   id      → nombre interno (el texto visible es la clave ZONE_<ID> de Strings)
	--   game    → "numbers" (conecta los números) · "dots" (puntos y cajas) ·
	--             "paint" (pintar cuadros)
	--   posts   → postes del arco de entrada: "markers" (rotuladores),
	--             "pens" (lapiceros) o "crayons" (crayones)
	--   tables  → una entrada por mesa = jugadores máximos de esa mesa
	--             (2 = mesa rectangular, 3+ = mesa redonda). Todas empiezan
	--             con 2; las de 4 esperan un poco más por si llegan más.
	--   color   → color del arco, del borde de las mesas, de los letreros y
	--             (en versión más clara) del suelo de la zona
	-- Las zonas se colocan en orden: norte, oeste, este, suroeste, sureste.
	ZONES = {
		{ id = "numbers", game = "numbers", posts = "markers", tables = { 2, 2, 4, 4 }, color = Color3.fromRGB(255, 140, 70) },
		{ id = "dots", game = "dots", posts = "pens", tables = { 2, 2, 4, 4 }, color = Color3.fromRGB(80, 140, 255) },
		{ id = "paint", game = "paint", posts = "crayons", tables = { 2, 2, 4, 4 }, color = Color3.fromRGB(235, 90, 160) },
	},
}

-------------------------------------------------------------------------------
-- PARTIDA
-------------------------------------------------------------------------------
Config.Match = {
	TURN_TIME = 25,          -- segundos por turno
	TIMEOUT_KILLS = true,    -- si se acaba el tiempo, muere (puede revivir)
	RELEASE_KILLS = false,   -- soltar la línea antes de llegar: false = se borra y pierde el turno
	REVIVE_WINDOW = 10,      -- segundos para decidir si revive
	REVIVE_RETRY_TURN = true,-- al revivir, repite su turno con la línea borrada
	RESULTS_TIME = 8,        -- segundos mostrando resultados

	BOARD_REF_PX = 1000,     -- el tablero mide "1000 px" de referencia: 12 px = 1.2% del ancho
	MIN_PAIR_DISTANCE = 0.35, -- distancia mínima entre los dos números de una pareja
	MARGIN = 0.07,
	MIN_POINT_SPACING = 0.004,
	SELF_SKIP_FACTOR = 2.5,  -- tramo propio reciente (en grosores) que no cuenta como choque
}

-------------------------------------------------------------------------------
-- NIVELES — los elige el primer jugador que se sienta en la mesa
--
-- Hay una pareja de cada número (dos 1, dos 2, …) y se reparten en orden de
-- llegada: el 1 al primero que se sentó, el 2 al segundo, … y vuelta a empezar.
-- «pairs» = parejas totales según cuántos juegan. Con 3 y 4 jugadores son
-- múltiplos del número de jugadores para que todos tengan las mismas parejas
-- (si no, el que tiene una más necesita un turno más y sale perdiendo).
--
-- Cada turno une una pareja: la partida dura como mucho «pairs» turnos.
-- Con turnos reales de unos 5–10 s:
--   normal    10–12 parejas → ~1–2 min
--   hard      15–16 parejas → ~1,5–2,5 min
--   difficult 18–20 parejas → ~2–3,5 min
-- Más parejas en el mismo tablero = menos hueco: por eso los números son más
-- pequeños y pueden estar más juntos en los niveles altos.
--   dotRadius       → radio del número (fracción del tablero)
--   minDotDistance  → distancia mínima entre dos números cualesquiera
-- El texto visible es la clave LEVEL_<ID> de Strings (con su emoji).
-------------------------------------------------------------------------------
Config.Levels = {
	DEFAULT = "normal",
	LIST = {
		{
			id = "normal", pairs = { [2] = 10, [3] = 12, [4] = 12 },
			dotRadius = 0.032, minDotDistance = 0.13, color = Color3.fromRGB(60, 190, 90),
		},
		{
			id = "hard", pairs = { [2] = 16, [3] = 15, [4] = 16 },
			dotRadius = 0.027, minDotDistance = 0.10, color = Color3.fromRGB(245, 150, 30),
		},
		{
			id = "difficult", pairs = { [2] = 20, [3] = 18, [4] = 20 },
			dotRadius = 0.024, minDotDistance = 0.09, color = Color3.fromRGB(225, 50, 50),
		},
	},
}

function Config.level(id: string?)
	for _, lv in ipairs(Config.Levels.LIST) do
		if lv.id == id then
			return lv
		end
	end
	return Config.Levels.LIST[1]
end

-- Parejas totales de un nivel para «players» jugadores (siempre un reparto igual)
function Config.levelPairs(level, players: number): number
	local n = level.pairs[players]
	if n then
		return n
	end
	-- Mesas de más de 4: lo más cerca de las parejas de 2 jugadores, en múltiplo exacto
	return math.max(players, math.floor(level.pairs[2] / players + 0.5) * players)
end

-------------------------------------------------------------------------------
-- ZOOM (lupa) — en móvil el dedo tapa la línea: mientras dibujas aparece una
-- lupa redonda encima del dedo con esa zona del tablero ampliada.
-------------------------------------------------------------------------------
Config.Zoom = {
	TOUCH = true,  -- lupa en pantallas táctiles
	MOUSE = false, -- pon true para verla también con ratón (probar en PC)
	FACTOR = 2.5,  -- aumento
	SIZE = 0.4,    -- diámetro de la lupa (fracción del tablero), entre 120 y 230 px
	OFFSET = 60,   -- px de separación entre el dedo y el borde de la lupa
}

-------------------------------------------------------------------------------
-- MÚSICA (IDs del Creator Store o de tus propios audios: "rbxassetid://123...")
-- Vacío = sin música. Suena solo en el cliente y en bucle.
-------------------------------------------------------------------------------
Config.Music = {
	LOBBY = "",   -- ambiental: en el parque y en la mesa antes de empezar
	GAME = "",    -- tensa: mientras se juega la partida
	VOLUME = 0.35,
	FADE = 1.5,   -- segundos de fundido al cambiar de música
}

-------------------------------------------------------------------------------
-- PINCEL (Robux) — cada nivel aparece solo cuando compraste el anterior
-------------------------------------------------------------------------------
-- Los niveles de pincel se ven en la partida como rotuladores (bandeja a la
-- derecha): el jugador cambia de grosor tocándolos. Nivel 1 = gratis.
--   nivel 2 → se desbloquea EN LA PARTIDA al unir la mitad de tus parejas,
--             o para siempre comprándolo con monedas (COINS)
--   nivel 3, 4 → para siempre con Robux (PRODUCTS)
-- Comprar un nivel desbloquea también los anteriores (se guarda el más fino).
Config.Brush = {
	SIZES = { 12, 10, 8, 6 }, -- px por nivel
	MATCH_UNLOCK_TIER = 2,     -- nivel que se gana a mitad de partida
	COINS = {                  -- [nivel] = precio en monedas (≈15–20 min de juego)
		[2] = 300,
	},
	PRODUCTS = {               -- [nivel] = Developer Product para comprarlo con Robux
		[3] = { price = 99, productId = 0 },
		[4] = { price = 199, productId = 0 },
	},
	VIP_TIER = 2,              -- el VIP empieza con el pincel de 10 px
}

-------------------------------------------------------------------------------
-- REVIVIR (Robux) — precio sube con cada compra dentro de la misma partida
-------------------------------------------------------------------------------
Config.Revive = {
	FREE_PER_MATCH = 1, -- el primer revivir de cada partida es gratis; los siguientes, con Robux
	PRODUCTS = {
		{ price = 15, productId = 0 },
		{ price = 29, productId = 0 },
		{ price = 49, productId = 0 },
		{ price = 99, productId = 0 },
	},
}

-------------------------------------------------------------------------------
-- VIP (Game Pass, de por vida)
-------------------------------------------------------------------------------
Config.VIP = {
	GAMEPASS_ID = 0,
	PRICE = 299, -- precio de respaldo: el juego muestra el precio real del Game Pass
}

-------------------------------------------------------------------------------
-- MONEDAS (antes "gemas"). En el DataStore se siguen guardando en el campo
-- "gems" para no perder lo que ya tienen los jugadores.
--
-- Se gana sobre todo GANANDO. Perder da poco (premio de consolación).
-- Bonus por conexión (se cobran al momento, también si luego pierdes):
--   ⚡ rápida → unir la pareja en FAST_SECONDS o menos desde que empieza el turno
--   dificultad del camino 1–3 (ver server/Difficulty.lua):
--      1 🧩 Tricky · 2 🧠 Hard path · 3 🔥 Epic path
--
-- Ritmo estimado (≈ 18–20 monedas/min para quien juega 2 contra 2, parecido a
-- las gemas de antes, así los precios de la tienda siguen valiendo lo mismo):
--   2 jugadores normal:   ganador ~48, perdedor ~15 por partida de ~1,5–2 min
--   2 jugadores difficult: ganador ~105, perdedor ~30 por partida de ~3,5 min
-------------------------------------------------------------------------------
Config.Coins = {
	WIN = { normal = 40, hard = 60, difficult = 85 },  -- por ganar, según el nivel
	PLAYER_FACTOR = { [2] = 1, [3] = 1.4, [4] = 1.75 }, -- ganar a más rivales vale más
	LOSE = 8,           -- consolación por jugar hasta el final
	LOSE_PER_PAIR = 1,  -- + 1 por cada pareja que unió el que pierde
	FAST_SECONDS = 6,
	FAST = 2,
	PATH = { 3, 6, 10 }, -- bonus por dificultad 1, 2 y 3
}

-------------------------------------------------------------------------------
-- RULETA (cada 24 h, premios que normalmente cuestan Robux)
-------------------------------------------------------------------------------
-- label = clave de Strings; {n} se sustituye por amount
Config.Spin = {
	COOLDOWN = 24 * 60 * 60,
	REWARDS = {
		{ kind = "coins", amount = 50, weight = 30, label = "SPIN_PRIZE_COINS" },
		{ kind = "revive", amount = 1, weight = 20, label = "SPIN_PRIZE_REVIVE_ONE" },
		{ kind = "coins", amount = 150, weight = 12, label = "SPIN_PRIZE_COINS" },
		{ kind = "revive", amount = 3, weight = 6, label = "SPIN_PRIZE_REVIVE_MANY" },
		{ kind = "coins", amount = 500, weight = 4, label = "SPIN_PRIZE_COINS" },
		{ kind = "brush", amount = 1, weight = 2, label = "SPIN_PRIZE_BRUSH" },
	},
}

-------------------------------------------------------------------------------
-- SONIDOS DE MEMES (IDs del Creator Store: "rbxassetid://123...")
-- Se elige uno al azar de cada lista. Vacío = sin sonido.
-------------------------------------------------------------------------------
Config.Sounds = {
	CONNECT = {} :: { string }, -- al unir una pareja
	DEATH = {} :: { string },   -- al morir
	WIN = {} :: { string },     -- al ganar
	SPIN = {} :: { string },    -- al girar la ruleta
	BONUS = {} :: { string },   -- al salir el aviso de bonus (rápida / camino difícil)
	COIN = {} :: { string },    -- cada moneda que llega al contador (suena más bajo)
	VOLUME = 0.8,
}

-------------------------------------------------------------------------------
-- LEADERBOARD Y PODIO
-------------------------------------------------------------------------------
Config.Leaderboard = {
	SIZE = 10,
	REFRESH = 120, -- segundos
	-- Bailes por defecto de Roblox (R15). Uno por puesto del podio.
	DANCES = {
		"rbxassetid://507771019",
		"rbxassetid://507776043",
		"rbxassetid://507777268",
	},
}

-------------------------------------------------------------------------------
-- PUNTOS Y CAJAS (lapiceros) — por turnos: cada uno traza una raya entre dos
-- puntos vecinos. Quien cierra una caja se la queda y vuelve a tirar.
-- Gana quien tenga más cajas al cerrarse todas.
-------------------------------------------------------------------------------
Config.Dots = {
	-- Tamaños que puede elegir el primer jugador sentado (cajas por lado:
	-- 5 = rejilla de 6×6 puntos). DEFAULT_SIZE = el que sale al abrir la mesa.
	SIZES = { 3, 4, 5, 6, 7 },
	DEFAULT_SIZE = 5,
	TURN_TIME = 15, -- si se acaba, se traza una raya al azar por el jugador
}

-------------------------------------------------------------------------------
-- PINTAR CUADROS (crayones) — todos a la vez. Cada jugador empieza con un
-- bloque pintado y solo puede pintar cuadros vacíos pegados a lo suyo.
-- ENCERRAR: cuando el hueco que le queda a un jugador se separa del de los
-- demás (paredes de pintura y bordes de la hoja), si su hueco final es más
-- pequeño que el de algún rival, queda ENCERRADO y pierde. Si nadie encierra
-- a nadie, al llenarse la hoja o acabarse el tiempo gana quien pintó más.
-------------------------------------------------------------------------------
Config.Paint = {
	SIZE = { [2] = 14, [3] = 16, [4] = 16 }, -- cuadros por lado
	START = 2,          -- el bloque inicial mide START × START
	INSET = 2,          -- cuadros entre la esquina de la hoja y el bloque inicial
	COOLDOWN = 0.16,    -- segundos mínimos entre dos cuadros del mismo jugador
	BURST = 3,          -- cuadros que se pueden encadenar de golpe (arrastrar)
	TIME = 90,          -- duración máxima de la partida
	FLUSH = 0.08,       -- cada cuánto se envían los cuadros nuevos a los clientes
}

-- Monedas de los juegos nuevos (mismo ritmo que «Conecta los números»)
Config.MiniCoins = {
	WIN = { dots = 40, paint = 40 },
	PLAYER_FACTOR = { [2] = 1, [3] = 1.4, [4] = 1.75 },
	LOSE = 8,
	PER_POINT = { dots = 1, paint = 0.1 }, -- + por caja (dots) o por cuadro pintado (paint)
	DRAW = 20,
}

-------------------------------------------------------------------------------
-- IMÁGENES — sube las PNG y pega aquí su ID ("rbxassetid://123...").
--   imagenes_ui/coin.png        → COIN (icono de monedas)
--   imagenes_ui/robux.png       → ROBUX (icono de Robux)
--   imagenes_ui/crayon_fill.png → CRAYON (textura de cera de «Pintar cuadros»)
-- Vacío = se usa el emoji 🪙 / el texto R$ / color liso.
-------------------------------------------------------------------------------
Config.Images = {
	COIN = "",
	ROBUX = "",
	CRAYON = "",
}

-------------------------------------------------------------------------------
-- NAVIDAD — adornos de papel (dibujos con crayón) colgados de lápices y
-- bastones de dulce junto a algunos lápices.
-- Sube las PNG de imagenes_navidad/ y pega cada ID. Vacío = la tarjeta de
-- papel muestra un emoji en su lugar.
-------------------------------------------------------------------------------
Config.Christmas = {
	ENABLED = true,
	ORNAMENTS = {
		{ id = "star", image = "", emoji = "⭐" },
		{ id = "tree", image = "", emoji = "🎄" },
		{ id = "candy_cane", image = "", emoji = "🍬" },
		{ id = "gift", image = "", emoji = "🎁" },
		{ id = "snowflake", image = "", emoji = "❄️" },
		{ id = "snowman", image = "", emoji = "⛄" },
		{ id = "bell", image = "", emoji = "🔔" },
		{ id = "stocking", image = "", emoji = "🧦" },
		{ id = "bauble", image = "", emoji = "🔮" },
	},
	CANDY_CANE_CHANCE = 0.45, -- probabilidad de bastón junto a un lápiz-árbol
}

return Config
