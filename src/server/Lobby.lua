--[[
	Construye el lobby por código: un parque de ~300×300 studs en estilo
	"claymorphism" (formas redondeadas, colores vivos y mate, sombras suaves):
	césped con capa de tierra, colinas, estanque, caminos y una plaza central,
	una zona por tamaño de mesa (Config.Table.ZONES), plazas para la ruleta y
	el leaderboard, y decoración. Todo son Parts (ver Clay.lua); no se usa
	Terrain porque sus materiales siempre tienen textura realista.

	Si prefieres modelar el mapa a mano, crea una carpeta "Lobby" en Workspace:
	entonces no se genera el parque y se usan tus mesas si se llaman
	"<zona>_<n>" (p. ej. "duels_1", "trios_2") y contienen asientos (Seat).
	Las mesas que falten se crean en su sitio.
]]
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Strings = require(Shared.Strings)
local TableGame = require(script.Parent.TableGame)
local Net = require(script.Parent.Net)
local Clay = require(script.Parent.Clay)

local C = Clay.COLORS
local FONT = Enum.Font.FredokaOne -- letra redondeada, a juego con el estilo

local Lobby = {}

local tableOf: { [Player]: any } = {}
local seatPlayer: { [Seat]: Player } = {}

local folder: Folder
local ground: Folder
local decor: Folder

-------------------------------------------------------------------------------
-- DISTRIBUCIÓN DEL PARQUE (en studs; el césped está en y = 0)
-------------------------------------------------------------------------------
local PARK_HALF = 150 -- el parque mide 300×300
local PLAZA_R = 22 -- plaza central (spawn)
local PATH_W = 12 -- ancho de los caminos principales
local SPUR_W = 10 -- ancho de los caminos a la ruleta y al leaderboard
local ZONE_GAP = 72 -- distancia del centro al borde de cada zona
local TABLE_SPACING = 22
local POND_POS = Vector3.new(0, 0, 88)
local POND_R = 20

-- Alturas de las caras de arriba (distintas para que no parpadeen al solaparse)
local TOP_SPUR = 0.2
local TOP_PATH = 0.3
local TOP_PLAZA = 0.5

-- Direcciones de las zonas, en orden: norte, oeste, este, suroeste, sureste
local ZONE_DIRS = {
	Vector3.new(0, 0, -1),
	Vector3.new(-1, 0, 0),
	Vector3.new(1, 0, 0),
	Vector3.new(-1, 0, 1).Unit,
	Vector3.new(1, 0, 1).Unit,
}

-- Plazas de la ruleta y del leaderboard, a los lados de la avenida norte.
-- El CFrame mira hacia la avenida (por donde llegan los jugadores).
local SPUR_Z = -50
local SPOTS = {
	wheel = CFrame.lookAt(Vector3.new(-42, 0, SPUR_Z), Vector3.new(0, 0, SPUR_Z)),
	leaderboard = CFrame.lookAt(Vector3.new(42, 0, SPUR_Z), Vector3.new(0, 0, SPUR_Z)),
}
local SPOT_R = 15
local SPOT_COLORS = {
	wheel = Color3.fromRGB(255, 222, 130),
	leaderboard = Color3.fromRGB(212, 190, 255),
}

type ZoneLayout = {
	zone: any,
	index: number,
	dir: Vector3,
	cf: CFrame, -- centro del claro, mirando hacia fuera de la plaza
	size: Vector3, -- X = ancho, Z = fondo
	entry: Vector3, -- borde del claro más cercano a la plaza
	tables: { CFrame },
}

local function zoneLayout(zone, index: number): ZoneLayout
	local dir = ZONE_DIRS[(index - 1) % #ZONE_DIRS + 1]
	local n = math.max(1, zone.tables)
	local rows = math.max(1, math.floor(math.sqrt(n)))
	local cols = math.ceil(n / rows)
	local across = cols * TABLE_SPACING + 14
	local along = rows * TABLE_SPACING + 14
	local center = dir * (ZONE_GAP + along / 2)
	local cf = CFrame.lookAt(center, center + dir)
	local tables = {}
	for k = 1, n do
		local r = (k - 1) // cols
		local c = (k - 1) % cols
		local x = (c - (cols - 1) / 2) * TABLE_SPACING
		local z = (r - (rows - 1) / 2) * TABLE_SPACING
		table.insert(tables, cf * CFrame.new(x, 0, z))
	end
	return {
		zone = zone,
		index = index,
		dir = dir,
		cf = cf,
		size = Vector3.new(across, 0, along),
		entry = dir * ZONE_GAP,
		tables = tables,
	}
end

-------------------------------------------------------------------------------
-- TEXTOS EN EL MAPA
-------------------------------------------------------------------------------
-- autoLocalize = false para textos que solo llevan nombres o números
local function billboard(parent: Instance, text: string, height: number, size: UDim2?, autoLocalize: boolean?)
	local bb = Instance.new("BillboardGui")
	bb.Size = size or UDim2.fromScale(10, 3)
	bb.StudsOffset = Vector3.new(0, height, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 120
	bb.AutoLocalize = autoLocalize ~= false
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = C.ink
	label.TextStrokeTransparency = 0.35
	label.AutoLocalize = autoLocalize ~= false
	label.Text = text
	label.Parent = bb
	bb.Parent = parent
	return label
end

-- Letrero en una cara de una pieza: título (texto fijo) + subtítulo opcional
local function surfaceSign(board: BasePart, face: Enum.NormalId, title: string, subtitle: string?, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.15
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = subtitle and UDim2.fromScale(1, 0.62) or UDim2.fromScale(1, 1)
	titleLabel.Font = FONT
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.TextStrokeColor3 = Clay.deep(color, 0.35)
	titleLabel.TextStrokeTransparency = 0
	titleLabel.Text = title
	titleLabel.Parent = gui
	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromScale(0, 0.6)
		sub.Size = UDim2.fromScale(1, 0.38)
		sub.Font = FONT
		sub.TextScaled = true
		sub.TextColor3 = Color3.new(1, 1, 1)
		sub.AutoLocalize = false -- solo emoji + número
		sub.Text = subtitle
		sub.Parent = gui
	end
	gui.Parent = board
end

-- Arco de entrada: dos pilares-cápsula con bolas arriba y una placa redondeada
-- con texto por ambos lados. cf mira hacia donde vienen los jugadores.
local function arch(cf: CFrame, width: number, height: number, color: Color3, title: string, subtitle: string?)
	local model = Instance.new("Model")
	model.Name = "Arch"
	local half = width / 2 + 1.5
	for _, side in ipairs({ -1, 1 }) do
		local base = (cf * CFrame.new(side * half, 0, 0)).Position
		Clay.discTop(base, 0.8, 0.8, 4, Clay.deep(color), model, "PillarFoot")
		Clay.post(base, height, 2.4, color, model, "Pillar")
		Clay.ball(base + Vector3.new(0, height + 1, 0), 3.4, Clay.light(color, 0.5), model, "Cap")
	end
	local signH = subtitle and 5 or 3.5
	local face = Clay.plaque(cf * CFrame.new(0, height - signH / 2 - 0.6, 0), width + 4, signH, 1.2, 1, color, model, "Sign")
	surfaceSign(face, Enum.NormalId.Front, title, subtitle, color)
	surfaceSign(face, Enum.NormalId.Back, title, subtitle, color)
	model.Parent = folder
	return model
end

-------------------------------------------------------------------------------
-- SUELO (Parts redondeadas en capas, como una maqueta de plastilina)
-------------------------------------------------------------------------------
-- Bolas de 80 studs enterradas: asoman ~10 studs y no salen por los lados del parque
local HILLS = {
	{ pos = Vector3.new(-112, -30, -112), color = Color3.fromRGB(110, 210, 105) },
	{ pos = Vector3.new(112, -31, -110), color = Color3.fromRGB(140, 225, 110) },
	{ pos = Vector3.new(-110, -30, 112), color = Color3.fromRGB(95, 200, 125) },
	{ pos = Vector3.new(112, -29, 112), color = Color3.fromRGB(125, 218, 100) },
}

local function buildGround(layouts: { ZoneLayout })
	ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = folder

	-- Capa de tierra (asoma por el borde) y césped encima
	Clay.slabTop(CFrame.new(), -0.6, 8, PARK_HALF * 2 + 4, PARK_HALF * 2 + 4, 26, C.soil, ground, "Soil")
	Clay.slabTop(CFrame.new(), 0, 2, PARK_HALF * 2, PARK_HALF * 2, 24, C.grass, ground, "Grass")

	-- Colinas suaves: bolas grandes medio enterradas
	for _, h in ipairs(HILLS) do
		Clay.ball(h.pos, 80, h.color, ground, "Hill")
	end

	-- Claros de las zonas: borde del color de la zona + suelo más claro
	for _, L in ipairs(layouts) do
		local col = L.zone.color
		Clay.slabTop(L.cf, TOP_PLAZA - 0.25, 1, L.size.X + 3, L.size.Z + 3, 5, Clay.light(col, 0.2), ground, "ZoneLip")
		Clay.slabTop(L.cf, TOP_PLAZA, 1, L.size.X, L.size.Z, 4, Clay.light(col, 0.62), ground, "ZoneFloor")
	end

	-- Caminos (píldoras) de la plaza a cada zona
	for _, L in ipairs(layouts) do
		Clay.pathPill(L.dir * (PLAZA_R - 4), L.entry + L.dir * 1, PATH_W, TOP_PATH, C.path, ground)
	end
	-- Ramales a la ruleta y al leaderboard + sus plazas redondas
	for key, spot in pairs(SPOTS) do
		Clay.pathPill(Vector3.new(0, 0, SPUR_Z), spot.Position, SPUR_W, TOP_SPUR, C.pathAlt, ground, "Spur")
		Clay.discTop(spot.Position, TOP_PLAZA - 0.25, 1, (SPOT_R + 1.5) * 2, Clay.deep(SPOT_COLORS[key], 0.2), ground, "SpotLip")
		Clay.discTop(spot.Position, TOP_PLAZA, 1, SPOT_R * 2, SPOT_COLORS[key], ground, "Spot")
	end
	-- Camino al estanque
	Clay.pathPill(Vector3.new(0, 0, PLAZA_R - 4), POND_POS + Vector3.new(0, 0, -POND_R - 2), PATH_W - 2, TOP_SPUR, C.pathAlt, ground)

	-- Plaza central con borde y círculo del spawn
	Clay.discTop(Vector3.zero, TOP_PLAZA - 0.25, 1, (PLAZA_R + 1.5) * 2, C.plazaLip, ground, "PlazaLip")
	Clay.discTop(Vector3.zero, TOP_PLAZA, 1, PLAZA_R * 2, C.plaza, ground, "Plaza")
	Clay.discTop(Vector3.zero, TOP_PLAZA + 0.15, 0.4, 10, C.white, ground, "SpawnPad")
	Clay.discTop(Vector3.zero, TOP_PLAZA + 0.25, 0.4, 7, Clay.CANDY[1], ground, "SpawnPadInner")

	-- Estanque: orilla de arena, agua "de plastilina" y nenúfares
	Clay.discTop(POND_POS, 0.4, 1, (POND_R + 4) * 2, C.sand, ground, "Shore")
	local water = Clay.discTop(POND_POS, 0.55, 1, POND_R * 2, C.water, ground, "Water")
	water.Transparency = 0.08
	water.Reflectance = 0.05
	local pads = {
		{ Vector3.new(-8, 0, -5), 4 }, { Vector3.new(6, 0, -9), 3.2 }, { Vector3.new(10, 0, 6), 4.5 },
		{ Vector3.new(-5, 0, 10), 3.5 }, { Vector3.new(-12, 0, 4), 3 },
	}
	for i, pad in ipairs(pads) do
		local p = POND_POS + pad[1]
		Clay.discTop(p, 0.75, 0.25, pad[2], Color3.fromRGB(95, 200, 110), ground, "LilyPad")
		if i % 2 == 1 then
			Clay.ball(p + Vector3.new(0.4, 1, 0.3), 1.2, Clay.CANDY[1], ground, "LilyFlower")
		end
	end
end

-------------------------------------------------------------------------------
-- ZONAS DONDE NO SE PONE DECORACIÓN ALEATORIA
-------------------------------------------------------------------------------
type Reserved = { kind: string, a: Vector3, b: Vector3?, r: number?, cf: CFrame?, size: Vector3? }
local reserved: { Reserved } = {}

local function reserveCircle(c: Vector3, r: number)
	table.insert(reserved, { kind = "circle", a = c, r = r })
end
local function reserveSegment(a: Vector3, b: Vector3, r: number)
	table.insert(reserved, { kind = "seg", a = a, b = b, r = r })
end
local function reserveRect(cf: CFrame, size: Vector3)
	table.insert(reserved, { kind = "rect", a = cf.Position, cf = cf, size = size })
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function isFree(p: Vector3, margin: number): boolean
	p = flat(p)
	if math.abs(p.X) > PARK_HALF - 6 or math.abs(p.Z) > PARK_HALF - 6 then
		return false
	end
	for _, r in ipairs(reserved) do
		if r.kind == "circle" then
			if (p - flat(r.a)).Magnitude < (r.r :: number) + margin then
				return false
			end
		elseif r.kind == "seg" then
			local a, b = flat(r.a), flat(r.b :: Vector3)
			local ab = b - a
			local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
			if (p - (a + ab * t)).Magnitude < (r.r :: number) + margin then
				return false
			end
		else
			local lp = (r.cf :: CFrame):PointToObjectSpace(p)
			local s = r.size :: Vector3
			if math.abs(lp.X) < s.X / 2 + margin and math.abs(lp.Z) < s.Z / 2 + margin then
				return false
			end
		end
	end
	return true
end

-- Altura del suelo en (x, z) (césped, colinas…), o nil si es agua
local function groundAt(x: number, z: number): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { ground }
	local hit = workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -120, 0), params)
	if not hit or hit.Instance.Name == "Water" then
		return nil
	end
	return hit.Position
end

-------------------------------------------------------------------------------
-- DECORACIÓN (Parts redondeadas)
-------------------------------------------------------------------------------
local rng = Random.new(20240601)

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-- Tres tipos de árbol de juguete: piruleta, nube y "pino" de bolas
local function tree(pos: Vector3)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local h = rng:NextNumber(5, 8)
	local base = pos - Vector3.new(0, 0.5, 0)
	Clay.post(base, h + 1, 1.8, C.trunk, model, "Trunk")
	local leaves = pick(Clay.LEAVES)
	local d = rng:NextNumber(8, 11)
	local top = base + Vector3.new(0, h + d * 0.3, 0)
	local kind = rng:NextInteger(1, 3)
	if kind == 1 then
		Clay.ball(top, d, leaves, model, "Canopy")
	elseif kind == 2 then
		Clay.ball(top, d, leaves, model, "Canopy")
		for k = 0, 2 do
			local a = k * math.pi * 2 / 3 + rng:NextNumber(0, 1)
			Clay.ball(top + Vector3.new(math.cos(a) * d * 0.38, -d * 0.12, math.sin(a) * d * 0.38), d * 0.68, Clay.light(leaves, 0.12), model, "Canopy")
		end
	else
		Clay.ball(top, d, leaves, model, "Canopy")
		Clay.ball(top + Vector3.new(0, d * 0.5, 0), d * 0.72, Clay.light(leaves, 0.1), model, "Canopy")
		Clay.ball(top + Vector3.new(0, d * 0.88, 0), d * 0.45, Clay.light(leaves, 0.2), model, "Canopy")
	end
	model.Parent = decor
end

local function bush(pos: Vector3)
	local d = rng:NextNumber(3, 5)
	local color = pick(Clay.LEAVES)
	local c = pos + Vector3.new(0, d * 0.3, 0)
	Clay.ball(c, d, color, decor, "Bush")
	if rng:NextNumber() < 0.5 then
		Clay.ball(c + Vector3.new(d * 0.45, -d * 0.1, rng:NextNumber(-1, 1)), d * 0.7, Clay.light(color, 0.1), decor, "Bush")
	end
	if rng:NextNumber() < 0.4 then
		local berry = pick(Clay.CANDY)
		for _ = 1, 3 do
			local a = rng:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(a), rng:NextNumber(0.2, 0.8), math.sin(a)).Unit
			local b = Clay.ball(c + dir * d * 0.5, 0.6, berry, decor, "Berry")
			b.CanCollide = false
		end
	end
end

local function flowerBed(center: Vector3, count: number)
	local color = pick(Clay.CANDY)
	for _ = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(0, 2.6)
		local p = center + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		local h = rng:NextNumber(0.9, 1.6)
		Clay.part({
			Name = "Stem", Size = Vector3.new(0.25, h, 0.25), Position = p + Vector3.new(0, h / 2, 0),
			Color = Color3.fromRGB(90, 190, 90), CanCollide = false, CastShadow = false, Parent = decor,
		})
		local head = Clay.ball(p + Vector3.new(0, h, 0), 1.1, if rng:NextNumber() < 0.3 then pick(Clay.CANDY) else color, decor, "Flower")
		head.CanCollide = false
	end
end

-- Banco mirando en la dirección de cf.LookVector
local function bench(cf: CFrame)
	local color = pick(Clay.CANDY)
	local seat = Instance.new("Seat")
	seat.Name = "Bench"
	seat.Anchored = true
	seat.Size = Vector3.new(5, 0.7, 1.8)
	seat.CFrame = cf * CFrame.new(0, 1.5, 0)
	seat.Color = color
	seat.Material = Clay.MATERIAL
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = decor
	for _, x in ipairs({ -2.5, 2.5 }) do
		Clay.capsule((cf * CFrame.new(x, 1.5, -0.55)).Position, (cf * CFrame.new(x, 1.5, 0.55)).Position, 0.7, color, decor, "BenchEdge")
		Clay.post((cf * CFrame.new(x * 0.75, 0, 0)).Position, 1.5, 0.7, C.ink, decor, "BenchLeg")
	end
	Clay.capsule((cf * CFrame.new(-2.2, 2.9, 0.75)).Position, (cf * CFrame.new(2.2, 2.9, 0.75)).Position, 1, Clay.light(color, 0.25), decor, "Backrest")
	for _, x in ipairs({ -1.6, 1.6 }) do
		Clay.capsule((cf * CFrame.new(x, 1.7, 0.75)).Position, (cf * CFrame.new(x, 2.9, 0.75)).Position, 0.45, Clay.light(color, 0.25), decor, "BackPost")
	end
end

local function lamp(pos: Vector3)
	Clay.discTop(pos, pos.Y + 0.5, 0.8, 2.2, C.ink, decor, "LampBase")
	Clay.post(pos, 9, 0.7, Color3.fromRGB(150, 130, 230), decor, "LampPole")
	local bulb = Clay.ball(pos + Vector3.new(0, 9.8, 0), 2.2, C.bulb, decor, "LampBulb")
	bulb.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 225, 170)
	light.Range = 18
	light.Brightness = 1.2
	light.Parent = bulb
end

-- Valla baja de a hasta b (postes redondos + dos travesaños-cápsula)
local function fence(a: Vector3, b: Vector3)
	local len = (b - a).Magnitude
	if len < 2 then
		return
	end
	local cf = CFrame.lookAt(a, b)
	local posts = math.max(1, math.floor(len / 8))
	for k = 0, posts do
		Clay.post((cf * CFrame.new(0, 0, -len * k / posts)).Position, 2.4, 0.7, C.fence, decor, "FencePost")
	end
	for _, y in ipairs({ 0.9, 1.8 }) do
		Clay.capsule(a + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0), 0.4, C.fence, decor, "FenceRail")
	end
end

-- Vallas, farolas y arbustos a lo largo de un camino recto.
-- gaps = distancias (desde a) donde se abre la valla, con su medio ancho.
local function dressPath(a: Vector3, b: Vector3, width: number, gaps: { { at: number, half: number } }?)
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt(a, b)
	local spans = { { 0, len } }
	for _, g in ipairs(gaps or {}) do
		local nextSpans = {}
		for _, s in ipairs(spans) do
			if g.at + g.half <= s[1] or g.at - g.half >= s[2] then
				table.insert(nextSpans, s)
			else
				table.insert(nextSpans, { s[1], g.at - g.half })
				table.insert(nextSpans, { g.at + g.half, s[2] })
			end
		end
		spans = nextSpans
	end
	local off = width / 2 + 0.8
	for _, s in ipairs(spans) do
		for _, side in ipairs({ -1, 1 }) do
			fence((cf * CFrame.new(side * off, 0, -s[1])).Position, (cf * CFrame.new(side * off, 0, -s[2])).Position)
		end
	end
	local function inGap(d: number): boolean
		for _, g in ipairs(gaps or {}) do
			if math.abs(d - g.at) < g.half + 3 then
				return true
			end
		end
		return false
	end
	local side = 1
	for d = 10, len - 6, 18 do
		if not inGap(d) then
			lamp((cf * CFrame.new(side * (width / 2 + 2.4), 0, -d)).Position)
			bush((cf * CFrame.new(-side * (width / 2 + 3.8), 0, -d - 6)).Position)
		end
		side = -side
	end
end

local function buildDecoration(layouts: { ZoneLayout })
	decor = Instance.new("Folder")
	decor.Name = "Decoration"
	decor.Parent = folder

	-- Plaza central: bancos, farolas y flores en las diagonales
	for k = 0, 3 do
		local ang = math.rad(45 + k * 90)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		bench(CFrame.lookAt(dir * (PLAZA_R - 5) + Vector3.new(0, TOP_PLAZA, 0), Vector3.new(0, TOP_PLAZA, 0)))
		lamp(dir * (PLAZA_R - 1.5) + Vector3.new(0, TOP_PLAZA, 0))
		flowerBed(dir * (PLAZA_R + 5), 8)
	end
	-- Fuente redonda detrás del spawn (sur)
	local fp = Vector3.new(0, TOP_PLAZA, 11)
	Clay.discTop(fp, 1.8, 1.8, 9.5, Color3.fromRGB(200, 185, 255), decor, "Fountain")
	Clay.discTop(fp, 2.0, 0.4, 7.8, C.water, decor, "FountainWater")
	Clay.post(fp + Vector3.new(0, 1.8, 0), 3, 1.4, Color3.fromRGB(200, 185, 255), decor, "FountainColumn")
	Clay.ball(fp + Vector3.new(0, 5.6, 0), 2.6, C.water, decor, "FountainTop")

	-- Caminos a las zonas (la avenida norte tiene huecos para los ramales)
	for _, L in ipairs(layouts) do
		local a = L.dir * (PLAZA_R + 2)
		local b = L.entry - L.dir * 4
		local gaps = nil
		if L.index == 1 then
			gaps = { { at = math.abs(SPUR_Z) - (PLAZA_R + 2), half = SPUR_W / 2 + 1.5 } }
		end
		dressPath(a, b, PATH_W, gaps)
		-- Farolas en las esquinas del claro y arbustos en el borde
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				lamp((L.cf * CFrame.new(sx * (L.size.X / 2 - 2.5), TOP_PLAZA, sz * (L.size.Z / 2 - 2.5))).Position)
			end
			for k = 1, 3 do
				bush((L.cf * CFrame.new(sx * (L.size.X / 2 + 4), 0, (k - 2) * L.size.Z / 3)).Position)
			end
		end
	end
	dressPath(Vector3.new(0, 0, PLAZA_R + 2), POND_POS + Vector3.new(0, 0, -POND_R - 6), PATH_W - 2)

	-- Estanque: bancos mirando al agua y flores en la orilla
	for _, deg in ipairs({ 0, 90, 180 }) do
		local ang = math.rad(deg)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		bench(CFrame.lookAt(POND_POS + dir * (POND_R + 7), POND_POS))
	end
	for k = 0, 5 do
		local ang = math.rad(20 + k * 60)
		flowerBed(POND_POS + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (POND_R + 10), 7)
	end

	-- Plazas de la ruleta y el leaderboard: farolas y flores alrededor
	for _, spot in pairs(SPOTS) do
		for _, deg in ipairs({ 60, 120, 240, 300 }) do
			local ang = math.rad(deg)
			local p = spot * Vector3.new(math.cos(ang) * (SPOT_R + 3.5), 0, math.sin(ang) * (SPOT_R + 3.5))
			if deg == 120 or deg == 240 then
				lamp(p)
			else
				flowerBed(p, 7)
			end
		end
	end

	-- Árboles, arbustos y flores al azar en el césped libre (también en las colinas)
	local trees, bushes, beds = 0, 0, 0
	for _ = 1, 1500 do
		if trees >= 55 and bushes >= 45 and beds >= 18 then
			break
		end
		local x = rng:NextNumber(-PARK_HALF + 8, PARK_HALF - 8)
		local z = rng:NextNumber(-PARK_HALF + 8, PARK_HALF - 8)
		local kind = if trees < 55 then "tree" elseif bushes < 45 then "bush" else "bed"
		local margin = if kind == "tree" then 7 else 3
		local p = Vector3.new(x, 0, z)
		if isFree(p, margin) then
			local g = groundAt(x, z)
			if g then
				if kind == "tree" then
					tree(g)
					trees += 1
					reserveCircle(g, 4) -- separa los árboles entre sí
				elseif kind == "bush" then
					bush(g)
					bushes += 1
				else
					flowerBed(g, 6)
					beds += 1
				end
			end
		end
	end
end

-------------------------------------------------------------------------------
-- MESAS (de plastilina: tablero redondeado, borde del color de la zona,
-- patas-cápsula y pufs como asientos)
-------------------------------------------------------------------------------
local SEAT_COLORS = {
	Color3.fromRGB(110, 150, 255),
	Color3.fromRGB(255, 120, 190),
	Color3.fromRGB(90, 215, 140),
	Color3.fromRGB(255, 170, 80),
	Color3.fromRGB(255, 110, 115),
	Color3.fromRGB(90, 210, 230),
}

-- El Seat es invisible y lleva encima un puf redondo (solo decorativo)
local function addSeat(model: Model, index: number, pos: Vector3, center: Vector3): Seat
	local color = SEAT_COLORS[(index - 1) % #SEAT_COLORS + 1]
	local seat = Instance.new("Seat")
	seat.Name = "Seat" .. index
	seat.Anchored = true
	seat.Size = Vector3.new(2.5, 1, 2.5)
	seat.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
	seat.Transparency = 1
	seat.Parent = model
	-- Puf: pie redondo + cojín cilíndrico con una cúpula suave encima.
	-- Nada de esto choca: el que se sienta es el Seat invisible.
	local floorY = pos.Y - 1.2
	local base = Vector3.new(pos.X, floorY, pos.Z)
	Clay.post(base, 1.2, 1.4, C.ink, model, "SeatStem").CanCollide = false
	Clay.discTop(base, floorY + 1.7, 0.9, 3.2, color, model, "Cushion").CanCollide = false
	Clay.ball(Vector3.new(pos.X, floorY + 0.35, pos.Z), 3, Clay.light(color, 0.15), model, "CushionTop").CanCollide = false
	return seat
end

-- Detalle decorativo: la hoja (mismo gris que el tablero 2D) con unos puntos y
-- una línea, y un rotulador por asiento (del color del asiento) junto a la hoja.
local PAPER_COLOR = Color3.fromRGB(216, 216, 216) -- = UI.THEME.board del cliente
local PAPER = 3.6

local function marker(model: Model, from: Vector3, to: Vector3, color: Color3)
	Clay.capsule(from, to, 0.34, color, model, "Marker").CanCollide = false
	-- capuchón blanco en un extremo
	local capEnd = from:Lerp(to, 0.82)
	Clay.capsule(capEnd, to, 0.4, Clay.COLORS.white, model, "MarkerCap").CanCollide = false
end

local function decorateTop(model: Model, origin: CFrame, topY: number, seatsCount: number)
	local base = CFrame.new(origin.Position.X, topY, origin.Position.Z) * origin.Rotation
	Clay.part({
		Name = "Paper", Size = Vector3.new(PAPER, 0.06, PAPER), CFrame = base * CFrame.new(0, 0.03, 0),
		Color = PAPER_COLOR, CanCollide = false, CastShadow = false, Parent = model,
	})
	-- Tres parejas de puntos y una línea ya unida, como en una partida
	local dots = {
		{ -1.1, -1.2, 1 }, { 0.9, 0.6, 1 }, { -0.9, 1.1, 2 }, { 1.2, -0.9, 2 }, { 0.1, -0.3, 3 }, { -0.4, 0.4, 3 },
	}
	for _, d in ipairs(dots) do
		Clay.part({
			Name = "PaperDot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.42, 0.42),
			CFrame = base * CFrame.new(d[1], 0.085, d[2]) * CFrame.Angles(0, 0, math.rad(90)),
			Color = SEAT_COLORS[d[3]], CanCollide = false, CastShadow = false, Parent = model,
		})
	end
	local a, b = (base * CFrame.new(-1.1, 0.08, -1.2)).Position, (base * CFrame.new(0.9, 0.08, 0.6)).Position
	Clay.part({
		Name = "PaperLine", Size = Vector3.new(0.1, 0.04, (b - a).Magnitude),
		CFrame = CFrame.lookAt((a + b) / 2, b), Color = SEAT_COLORS[1], CanCollide = false, CastShadow = false, Parent = model,
	})
	-- Rotuladores: tumbados junto a la hoja, delante de cada asiento
	local y = 0.17
	if seatsCount <= 2 then
		for s = 1, seatsCount do
			local side = (s == 1) and 1 or -1
			marker(model, (base * CFrame.new(side * 2.5, y, side * 0.1)).Position, (base * CFrame.new(side * 2.5, y, side * 1.5)).Position, SEAT_COLORS[s])
		end
	else
		for s = 1, seatsCount do
			local angle = (s - 1) / seatsCount * math.pi * 2
			local radial = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local tangent = Vector3.new(math.cos(angle), 0, -math.sin(angle))
			local c = radial * 3.25
			marker(model, (base * CFrame.new(c - tangent * 0.7 + Vector3.new(0, y, 0))).Position, (base * CFrame.new(c + tangent * 0.7 + Vector3.new(0, y, 0))).Position, SEAT_COLORS[s])
		end
	end
end

-- 2 asientos: mesa rectangular, jugadores frente a frente.
-- 3 o más: mesa redonda con los asientos repartidos alrededor.
local function buildTable(name: string, origin: CFrame, seatsCount: number, zoneColor: Color3)
	local model = Instance.new("Model")
	model.Name = name
	local center = origin.Position
	local y0 = center.Y -- suelo bajo la mesa
	local legColor = Clay.deep(zoneColor, 0.1)
	local top
	local seats = {}
	if seatsCount <= 2 then
		top = Clay.slabTop(origin, y0 + 3.4, 0.9, 6.4, 4.4, 1.2, C.cream, model, "Top")
		Clay.slabTop(origin, y0 + 2.6, 0.6, 6.9, 4.9, 1.4, zoneColor, model, "Rim")
		for _, x in ipairs({ -2.2, 2.2 }) do
			for _, z in ipairs({ -1.2, 1.2 }) do
				Clay.post((origin * CFrame.new(x, 0, z)).Position, 2.6, 0.8, legColor, model, "Leg")
			end
		end
		for s = 1, seatsCount do
			local z = (s == 1) and 4.6 or -4.6
			table.insert(seats, addSeat(model, s, (origin * CFrame.new(0, 1.2, z)).Position, center))
		end
	else
		local diameter = 6 + seatsCount * 0.75
		top = Clay.discTop(center, y0 + 3.4, 0.9, diameter, C.cream, model, "Top")
		Clay.discTop(center, y0 + 2.6, 0.6, diameter + 0.8, zoneColor, model, "Rim")
		Clay.post(center, 2.6, 1.8, legColor, model, "Leg")
		Clay.discTop(center, y0 + 0.4, 0.4, 4, legColor, model, "Foot")
		local radius = diameter / 2 + 2.4
		for s = 1, seatsCount do
			local angle = (s - 1) / seatsCount * math.pi * 2
			local p = origin * CFrame.new(math.sin(angle) * radius, 1.2, math.cos(angle) * radius)
			table.insert(seats, addSeat(model, s, p.Position, center))
		end
	end
	decorateTop(model, origin, y0 + 3.4, seatsCount)
	model.PrimaryPart = top
	model.Parent = folder
	return seats, top
end

-- Cartel sobre la mesa: zona (fijo) + nivel (fijo) + "n/m" (número) + estado (fijo)
type TableLabels = { level: TextLabel, count: TextLabel, status: TextLabel }
local function tableBillboard(top: BasePart, zoneName: string, color: Color3): TableLabels
	local bb = Instance.new("BillboardGui")
	bb.Name = "TableSign"
	bb.Size = UDim2.fromScale(9, 5.2)
	bb.StudsOffset = Vector3.new(0, 5.5, 0)
	bb.MaxDistance = 120
	local function line(name: string, y: number, h: number, text: string, textColor: Color3, auto: boolean)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.Font = FONT
		l.TextScaled = true
		l.TextColor3 = textColor
		l.TextStrokeColor3 = C.ink
		l.TextStrokeTransparency = 0.3
		l.AutoLocalize = auto
		l.Text = text
		l.Parent = bb
		return l
	end
	line("Zone", 0, 0.27, zoneName, Clay.light(color, 0.35), true)
	local level = line("Level", 0.27, 0.24, "", Color3.new(1, 1, 1), true)
	local count = line("Count", 0.51, 0.24, "", Color3.new(1, 1, 1), false)
	local status = line("Status", 0.75, 0.25, "", Color3.new(1, 1, 1), true)
	bb.Parent = top
	return { level = level, count = count, status = status }
end

-- Los carteles del mapa usan el texto inglés FIJO de Strings (sin nombres ni
-- números): la traducción automática lo encuentra en la tabla GameStrings por
-- su texto fuente, y la captura de texto lo registra una sola vez.
-- Los números van en etiquetas aparte con AutoLocalize = false.
local function showStatus(labels: TableLabels, tg)
	local n = #tg.seated
	labels.count.Text = string.format("👥 %d/%d", n, tg.capacity)
	local level = Config.level(tg.levelId)
	labels.level.Text = Strings["LEVEL_" .. string.upper(level.id)] or level.id
	labels.level.TextColor3 = Clay.light(level.color, 0.3)
	if tg.phase == "waiting" then
		labels.status.Text = Strings.TABLE_SIT
	elseif tg.phase == "countdown" then
		labels.status.Text = Strings.TABLE_STARTING
	else
		labels.status.Text = Strings.TABLE_IN_GAME
	end
end

-------------------------------------------------------------------------------
-- PARQUE COMPLETO
-------------------------------------------------------------------------------
-- Nombre visible de la zona: clave ZONE_<ID> de Strings (inglés fijo)
local function zoneName(zone): string
	return Strings["ZONE_" .. string.upper(zone.id)] or zone.id
end

-- Luz de "maqueta de plastilina": mucha luz ambiente, sombras muy suaves,
-- casi sin brillos (mate), colores saturados y un poco de desenfoque lejano.
-- (Lighting.Technology = Future se fija en default.project.json.)
local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 25
	Lighting.Brightness = 3
	Lighting.Ambient = Color3.fromRGB(150, 140, 165)
	Lighting.OutdoorAmbient = Color3.fromRGB(190, 180, 205)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 225)
	Lighting.ShadowSoftness = 0.8
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.15
	if not Lighting:FindFirstChildOfClass("Sky") then
		Instance.new("Sky").Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atm = Instance.new("Atmosphere")
		atm.Density = 0.22
		atm.Offset = 0.15
		atm.Haze = 0.6
		atm.Glare = 0
		atm.Color = Color3.fromRGB(235, 225, 255)
		atm.Decay = Color3.fromRGB(255, 205, 230)
		atm.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Saturation = 0.22
		cc.Contrast = -0.04
		cc.Brightness = 0.03
		cc.TintColor = Color3.fromRGB(255, 250, 246)
		cc.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.35
		bloom.Size = 24
		bloom.Threshold = 1.6
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("DepthOfFieldEffect") then
		-- Desenfoque muy suave a lo lejos: efecto "maqueta en miniatura"
		local dof = Instance.new("DepthOfFieldEffect")
		dof.FarIntensity = 0.12
		dof.NearIntensity = 0
		dof.FocusDistance = 60
		dof.InFocusRadius = 70
		dof.Parent = Lighting
	end
end

local function buildPark(layouts: { ZoneLayout })
	-- Zonas reservadas (sin árboles al azar)
	reserveCircle(Vector3.zero, PLAZA_R + 6)
	reserveCircle(POND_POS, POND_R + 8)
	for _, spot in pairs(SPOTS) do
		reserveCircle(spot.Position, SPOT_R + 5)
		reserveSegment(Vector3.new(0, 0, SPUR_Z), spot.Position, SPUR_W / 2 + 4)
	end
	reserveSegment(Vector3.zero, POND_POS, PATH_W / 2 + 5)
	for _, L in ipairs(layouts) do
		reserveRect(L.cf, L.size + Vector3.new(12, 0, 12))
		reserveSegment(Vector3.zero, L.entry, PATH_W / 2 + 6)
	end

	buildGround(layouts)
	setupLighting()

	if not workspace:FindFirstChildOfClass("SpawnLocation") then
		-- Invisible: lo que se ve es el círculo de la plaza (SpawnPad)
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.CFrame = CFrame.new(0, TOP_PLAZA + 0.75, 0) -- mirando al norte (hacia las zonas)
		spawn.Transparency = 1
		spawn.Duration = 0
		spawn.Parent = folder
	end
	local title = Clay.part({
		Name = "Title",
		Size = Vector3.new(1, 1, 1),
		Position = Vector3.new(0, 16, -18),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = folder,
	})
	billboard(title, Strings.GAME_TITLE, 0, UDim2.fromScale(40, 6))

	-- Arcos de cada zona, mirando hacia la plaza
	for _, L in ipairs(layouts) do
		local p = L.entry - L.dir * 1
		arch(CFrame.lookAt(p, p - L.dir), PATH_W, 15, L.zone.color, zoneName(L.zone), "👥 " .. L.zone.seats)
	end
	-- Letreros de los ramales (ruleta y leaderboard)
	local signs = {
		wheel = { text = Strings.SIGN_WHEEL, color = Color3.fromRGB(255, 185, 50) },
		leaderboard = { text = Strings.SIGN_LEADERBOARD, color = Color3.fromRGB(245, 95, 140) },
	}
	for key, spot in pairs(SPOTS) do
		local dirToSpot = (spot.Position - Vector3.new(0, 0, SPUR_Z)).Unit
		local p = Vector3.new(0, 0, SPUR_Z) + dirToSpot * (PATH_W / 2 + 6)
		arch(CFrame.lookAt(p, p - dirToSpot), SPUR_W, 11, signs[key].color, signs[key].text, nil)
	end

	buildDecoration(layouts)
end

-------------------------------------------------------------------------------
-- ASIENTOS ↔ PARTIDAS
-------------------------------------------------------------------------------
local function hookSeat(seat: Seat, tg)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local hum = seat.Occupant
		local prev = seatPlayer[seat]
		local plr = hum and Players:GetPlayerFromCharacter(hum.Parent)
		if prev and prev ~= plr then
			seatPlayer[seat] = nil
			if tableOf[prev] == tg then
				tableOf[prev] = nil
				tg:leave(prev)
			end
		end
		if plr and hum and not tableOf[plr] then
			local busy = tg.phase ~= "waiting" and tg.phase ~= "countdown"
			if busy then
				hum.Sit = false
				Net.send(plr, "toast", "TABLE_BUSY")
				return
			end
			seatPlayer[seat] = plr
			tableOf[plr] = tg
			tg:join(plr)
		end
	end)
end

local function findSeats(model: Instance): { Seat }
	local seats = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Seat") then
			table.insert(seats, d)
		end
	end
	table.sort(seats, function(a, b)
		return a.Name < b.Name
	end)
	return seats
end

function Lobby.init()
	local existingFolder = workspace:FindFirstChild("Lobby")
	local layouts = {}
	for i, zone in ipairs(Config.Table.ZONES) do
		table.insert(layouts, zoneLayout(zone, i))
	end

	if existingFolder then
		folder = existingFolder :: Folder
	else
		folder = Instance.new("Folder")
		folder.Name = "Lobby"
		folder.Parent = workspace
		buildPark(layouts)
	end

	local nextId = 0
	for _, L in ipairs(layouts) do
		local zone = L.zone
		for k, origin in ipairs(L.tables) do
			nextId += 1
			local name = zone.id .. "_" .. k
			local existing = folder:FindFirstChild(name)
			local seats, top
			if existing then
				seats = findSeats(existing)
				top = existing:FindFirstChild("Top") or existing:FindFirstChildWhichIsA("BasePart")
			else
				seats, top = buildTable(name, origin * CFrame.new(0, TOP_PLAZA, 0), zone.seats, zone.color)
			end
			if #seats == 0 or not top then
				warn("[Lobby] La mesa '" .. name .. "' no tiene asientos (Seat) o piezas; se ignora")
				continue
			end
			local labels = tableBillboard(top, zoneName(zone), zone.color)
			local capacity = math.min(zone.seats, #seats)
			local tg = TableGame.new(nextId, zone.id, k, capacity, seats, function(g)
				showStatus(labels, g)
			end)
			showStatus(labels, tg)
			for _, seat in ipairs(seats) do
				hookSeat(seat, tg)
			end
		end
	end

	for _, kind in ipairs({ "start", "point", "release", "auto", "revive", "color", "level", "brush" }) do
		Net.on("game:" .. kind, function(player, a, b)
			local tg = tableOf[player]
			if tg then
				tg:handle(player, kind, a, b)
			end
		end)
	end

	-- Botón "salir de la mesa": el servidor levanta al jugador del asiento y lo
	-- aparta un poco para que no se vuelva a sentar sin querer. Al quedar el
	-- asiento libre, hookSeat lo saca de la partida (si estaba jugando, cuenta
	-- como eliminado).
	Net.on("game:leave", function(player)
		for seat, p in pairs(seatPlayer) do
			if p == player then
				local weld = seat:FindFirstChild("SeatWeld")
				if weld then
					weld:Destroy()
				end
				local character = player.Character
				local hum = character and character:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Sit = false
				end
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					root.CFrame = seat.CFrame * CFrame.new(0, 3, 4.5) -- detrás del asiento, de espaldas a la mesa
				end
				return
			end
		end
		local tg = tableOf[player]
		if tg then
			tableOf[player] = nil
			tg:leave(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local tg = tableOf[player]
		if tg then
			tableOf[player] = nil
			tg:leave(player)
		end
		for seat, p in pairs(seatPlayer) do
			if p == player then
				seatPlayer[seat] = nil
			end
		end
	end)
end

-- Para que otros módulos (ruleta, leaderboard) se coloquen en el mismo mapa
function Lobby.folder(): Folder
	return folder
end

-- CFrame de la plaza de "wheel" o "leaderboard" (mira hacia la avenida),
-- ya a la altura del suelo de la plaza
function Lobby.spot(name: string): CFrame
	return SPOTS[name] + Vector3.new(0, TOP_PLAZA, 0)
end

Lobby.part = Clay.part
Lobby.billboard = billboard

return Lobby
