--[[
	Construye el lobby por código: un "mundo de papel" de ~300×300 studs, como
	si vivieras dentro de un cuaderno escolar. El suelo es una hoja de cuaderno
	(renglones azules, margen rojo, agujeros y espiral), los caminos son reglas
	y cinta washi, y la plaza es un pósit gigante. Hay montañas y árboles de
	origami, lápices y ceras clavados en el suelo, farolas-fluorescente, bancos
	de goma de borrar, grullas, aviones y barquitos de papel. Hay una zona por
	JUEGO (Config.Table.ZONES): conecta los números (arco de rotuladores),
	puntos y cajas (lapiceros) y pintar cuadros (crayones), y plazas para la
	ruleta (molinillo de papel) y el leaderboard (pizarra). En Navidad
	(Config.Christmas) hay guirnaldas con dibujos de papel colgadas de lápices
	sobre los caminos, adornos en los pinos de origami y bastones de dulce.
	Todo son Parts (ver Paper.lua).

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
local MiniGame = require(script.Parent.MiniGame)
local DotsGame = require(script.Parent.DotsGame)
local PaintGame = require(script.Parent.PaintGame)
local Net = require(script.Parent.Net)
local Paper = require(script.Parent.Paper)

local C = Paper.COLORS
local FONT_TITLE = Enum.Font.PermanentMarker -- rotulador
local FONT_HAND = Enum.Font.PatrickHand -- letra a mano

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
	wheel = Color3.fromRGB(255, 160, 190),
	leaderboard = Color3.fromRGB(130, 190, 245),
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
	local n = math.max(1, #zone.tables)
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
-- TEXTOS EN EL MAPA (letra de rotulador / a mano)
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
	label.Font = FONT_TITLE
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = C.ink
	label.TextStrokeTransparency = 0.1
	label.AutoLocalize = autoLocalize ~= false
	label.Text = text
	label.Parent = bb
	bb.Parent = parent
	return label
end

-- Ficha (index card) con renglones: título (texto fijo) + subtítulo opcional
local function surfaceSign(board: BasePart, face: Enum.NormalId, title: string, subtitle: string?, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	-- Renglones de ficha: línea roja arriba y azules debajo
	local function rule(y: number, c: Color3, h: number)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = c
		f.Position = UDim2.fromScale(0, y)
		f.Size = UDim2.new(1, 0, 0, h)
		f.Parent = gui
	end
	rule(0.2, C.margin, 4)
	for k = 1, 4 do
		rule(0.2 + k * 0.18, C.line, 3)
	end
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.03, 0.04)
	titleLabel.Size = subtitle and UDim2.fromScale(0.94, 0.6) or UDim2.fromScale(0.94, 0.92)
	titleLabel.Font = FONT_TITLE
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = Paper.shade(color, 0.25)
	titleLabel.Text = title
	titleLabel.ZIndex = 2
	titleLabel.Parent = gui
	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromScale(0, 0.62)
		sub.Size = UDim2.fromScale(1, 0.34)
		sub.Font = FONT_HAND
		sub.TextScaled = true
		sub.TextColor3 = C.ink
		sub.AutoLocalize = false -- solo emoji + número
		sub.Text = subtitle
		sub.ZIndex = 2
		sub.Parent = gui
	end
	gui.Parent = board
end

-- Arco de entrada: postes de material escolar y una ficha clavada con
-- chinchetas, con texto por ambos lados. cf mira hacia donde vienen los jugadores.
-- posts: "crayons" / "markers" / "pens" = cada poste es un manojo de tres
-- (crayones, rotuladores o lapiceros); nil = una cera sola por lado.
local POST_BUILDERS = {
	crayons = Paper.crayon,
	markers = Paper.marker,
	pens = Paper.pen,
}
local function arch(cf: CFrame, width: number, height: number, color: Color3, title: string, subtitle: string?, posts: string?)
	local model = Instance.new("Model")
	model.Name = "Arch"
	local half = width / 2 + 1.5
	local up = Vector3.new(0, 1, 0)
	local build = posts and POST_BUILDERS[posts]
	for _, side in ipairs({ -1, 1 }) do
		local base = (cf * CFrame.new(side * half, 0, 0)).Position
		if build then
			-- Manojo: el del color de la zona en medio, dos más bajos a los lados
			local others = { Paper.PAPERS[side < 0 and 2 or 4], Paper.PAPERS[side < 0 and 5 or 7] }
			for k, off in ipairs({ { 0, 0 }, { -1.35, 0.6 }, { 1.35, -0.6 } }) do
				local p = (cf * CFrame.new(side * half + off[1], 0, off[2])).Position
				local h = (k == 1) and height + 3 or height - 2.5 - k
				local col = (k == 1) and color or others[k - 1]
				build(p, up, h, (k == 1) and 2.2 or 1.6, col, model)
			end
		else
			Paper.crayon(base, up, height + 3, 2.2, color, model)
		end
	end
	local signH = subtitle and 5 or 3.5
	local card = Paper.part({
		Name = "Sign", Size = Vector3.new(width + 5, signH, 0.3),
		CFrame = cf * CFrame.new(0, height - signH / 2 - 0.3, 0), Color = C.white, Parent = model,
	})
	surfaceSign(card, Enum.NormalId.Front, title, subtitle, color)
	surfaceSign(card, Enum.NormalId.Back, title, subtitle, color)
	for _, side in ipairs({ -1, 1 }) do
		Paper.pushPin((card.CFrame * CFrame.new(side * (card.Size.X / 2 - 0.8), signH / 2 - 0.6, -0.15)).Position,
			Paper.PAPERS[side < 0 and 1 or 5], model, cf.LookVector)
	end
	model.Parent = folder
	return model
end

-------------------------------------------------------------------------------
-- SUELO: una hoja de cuaderno gigante (y caminos de regla y cinta washi)
-------------------------------------------------------------------------------
local MARGIN_X = -128 -- margen rojo del cuaderno
local SPIRAL_X = -146 -- agujeros de la espiral

-- Montañas de origami (pirámides de papel con pliegues de dos tonos)
local MOUNTAINS = {
	{ pos = Vector3.new(-112, 0, -112), half = 28, h = 22, rot = 0.3, color = Color3.fromRGB(130, 205, 140) },
	{ pos = Vector3.new(112, 0, -110), half = 26, h = 26, rot = 0.9, color = Color3.fromRGB(120, 180, 235) },
	{ pos = Vector3.new(-110, 0, 112), half = 26, h = 20, rot = 0.6, color = Color3.fromRGB(175, 150, 235) },
	{ pos = Vector3.new(112, 0, 112), half = 28, h = 24, rot = 0.1, color = Color3.fromRGB(140, 210, 125) },
}

-- Regla de madera como camino, con marcas y números dibujados encima
local function rulerPath(a: Vector3, b: Vector3, width: number, top: number)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude + 4
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	local ruler = Paper.sheet(cf, top, width, len, 0.6, C.ruler, ground, "Ruler")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 10
	gui.LightInfluence = 0.6
	local ink = Color3.fromRGB(90, 70, 50)
	for i = 0, math.floor(len) do
		local big = i % 5 == 0
		for _, side in ipairs({ 0, 1 }) do
			local t = Instance.new("Frame")
			t.BorderSizePixel = 0
			t.BackgroundColor3 = ink
			t.AnchorPoint = Vector2.new(side, 0.5)
			t.Position = UDim2.fromScale(side, i / len)
			t.Size = UDim2.new(big and 0.2 or 0.1, 0, 0, 3)
			t.Parent = gui
		end
		if big and i > 0 then
			local n = Instance.new("TextLabel")
			n.BackgroundTransparency = 1
			n.AnchorPoint = Vector2.new(0, 0.5)
			n.Position = UDim2.fromScale(0.22, i / len)
			n.Size = UDim2.new(0.2, 0, 0, 22)
			n.Font = FONT_HAND
			n.TextScaled = true
			n.TextColor3 = ink
			n.AutoLocalize = false
			n.Text = tostring(i // 5)
			n.Parent = gui
		end
	end
	gui.Parent = ruler
end

-- Cinta washi (semitransparente, con rayas)
local function washiPath(a: Vector3, b: Vector3, width: number, top: number, color: Color3)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude + 3
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	local tape = Paper.sheet(cf, top, width, len, 0.4, color, ground, "Washi")
	tape.Transparency = 0.08
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 8
	for i = 0, math.floor(len / 3) do
		local s = Instance.new("Frame")
		s.BorderSizePixel = 0
		s.BackgroundColor3 = Color3.new(1, 1, 1)
		s.BackgroundTransparency = 0.45
		s.Position = UDim2.fromScale(0, i * 3 / len)
		s.Size = UDim2.new(1, 0, 1 / len, 0)
		s.Parent = gui
	end
	gui.Parent = tape
end

-- Círculo de cartulina (plazas pequeñas)
local function paperCircle(pos: Vector3, r: number, color: Color3, top: number)
	Paper.disc(pos, top - 0.15, 0.4, r * 2 + 2, Paper.shade(color, 0.12), ground, "CircleEdge")
	Paper.disc(pos, top, 0.4, r * 2, color, ground, "Circle")
end

local function buildGround(layouts: { ZoneLayout })
	ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = folder

	-- Tapa de cartón, taco de hojas y la hoja de arriba
	Paper.sheet(CFrame.new(), -4, PARK_HALF * 2 + 6, PARK_HALF * 2 + 6, 1.2, C.kraft, ground, "Cover", Enum.Material.Cardboard)
	Paper.sheet(CFrame.new(), -0.4, PARK_HALF * 2, PARK_HALF * 2, 3.6, C.pageEdge, ground, "Pages")
	Paper.sheet(CFrame.new(), 0, PARK_HALF * 2, PARK_HALF * 2, 0.4, C.page, ground, "Page")

	-- Renglones azules y margen rojo
	local lines = Instance.new("Folder")
	lines.Name = "Lines"
	lines.Parent = ground
	for z = -PARK_HALF + 10, PARK_HALF - 4, 8 do
		Paper.part({
			Name = "Rule", Size = Vector3.new(PARK_HALF * 2, 0.04, 0.35), Position = Vector3.new(0, 0.02, z),
			Color = C.line, CanCollide = false, CanQuery = false, CastShadow = false, Parent = lines,
		})
	end
	for _, dx in ipairs({ 0, 1.2 }) do
		Paper.part({
			Name = "Margin", Size = Vector3.new(0.35, 0.05, PARK_HALF * 2), Position = Vector3.new(MARGIN_X + dx, 0.03, 0),
			Color = C.margin, CanCollide = false, CanQuery = false, CastShadow = false, Parent = lines,
		})
	end
	-- Espiral: agujeros + anillas metálicas que salen por el borde
	for z = -PARK_HALF + 8, PARK_HALF - 8, 11 do
		local hole = Vector3.new(SPIRAL_X, 0, z)
		Paper.disc(hole, 0.05, 0.1, 2.4, Color3.fromRGB(120, 110, 100), lines, "Hole")
		local peak = Vector3.new(SPIRAL_X - 3.5, 4, z + 0.8)
		local outside = Vector3.new(-PARK_HALF - 2.5, -2, z + 1.6)
		Paper.rod(hole, peak, 0.45, C.metal, lines, "Spiral", Enum.Material.Metal)
		Paper.rod(peak, outside, 0.45, C.metal, lines, "Spiral", Enum.Material.Metal)
		Paper.ball(peak, 0.45, C.metal, lines, "Spiral", Enum.Material.Metal)
	end

	-- Montañas de origami (doble pico: una pirámide grande y otra pequeña al lado)
	for _, m in ipairs(MOUNTAINS) do
		local light, dark = Paper.light(m.color, 0.15), Paper.shade(m.color, 0.12)
		Paper.pyramid(m.pos, m.half, m.h, m.rot, light, dark, ground, 0.6)
		local side = m.pos + Vector3.new(math.cos(m.rot + 0.8), 0, math.sin(m.rot + 0.8)) * m.half * 0.8
		Paper.pyramid(side, m.half * 0.55, m.h * 0.6, m.rot + 0.4, dark, light, ground, 0.5)
		-- pico de papel blanco
		Paper.pyramid(m.pos + Vector3.new(0, m.h * 0.72, 0), m.half * 0.3, m.h * 0.3, m.rot, C.white, C.pageEdge, ground, 0.3)
	end

	-- Zonas: cartulina del color de la zona, un poco torcida, con la esquina doblada
	for i, L in ipairs(layouts) do
		local col = Paper.light(L.zone.color, 0.45)
		local tilt = CFrame.Angles(0, math.rad((i % 2 == 0) and 2.5 or -2), 0)
		local sheet = Paper.sheet(L.cf * tilt, TOP_PLAZA, L.size.X + 4, L.size.Z + 4, 0.5, col, ground, "ZoneSheet", Enum.Material.Cardboard)
		Paper.foldedCorner(sheet, 7, col, ground)
	end

	-- Caminos: reglas a las zonas; cinta washi a la ruleta, al leaderboard y al estanque
	for _, L in ipairs(layouts) do
		rulerPath(L.dir * (PLAZA_R - 4), L.entry + L.dir * 1, PATH_W, TOP_PATH)
	end
	for key, spot in pairs(SPOTS) do
		washiPath(Vector3.new(0, 0, SPUR_Z), spot.Position, SPUR_W, TOP_SPUR, SPOT_COLORS[key])
		paperCircle(spot.Position, SPOT_R, Paper.light(SPOT_COLORS[key], 0.3), TOP_PLAZA)
	end
	washiPath(Vector3.new(0, 0, PLAZA_R - 4), POND_POS + Vector3.new(0, 0, -POND_R - 2), PATH_W - 2, TOP_SPUR, Paper.PAPERS[5])

	-- Plaza central: un pósit gigante, torcido y con la esquina doblada
	local sticky = Paper.sheet(CFrame.Angles(0, math.rad(7), 0), TOP_PLAZA, PLAZA_R * 2 + 4, PLAZA_R * 2 + 4, 0.5, C.sticky, ground, "StickyNote")
	Paper.foldedCorner(sticky, 9, C.sticky, ground)
	-- Círculo hecho a compás + "estás aquí" (donde aparecen los jugadores)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.LightInfluence = 0.5
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.26, 0.26)
	ring.BackgroundTransparency = 1
	ring.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.ink
	stroke.Thickness = 10
	stroke.Parent = ring
	local here = Instance.new("TextLabel")
	here.BackgroundTransparency = 1
	here.AnchorPoint = Vector2.new(0.5, 0)
	here.Position = UDim2.fromScale(0.5, 0.64)
	here.Size = UDim2.fromScale(0.6, 0.1)
	here.Font = FONT_TITLE
	here.TextScaled = true
	here.TextColor3 = C.ink
	here.Text = Strings.SPAWN_HERE
	here.Parent = gui
	gui.Parent = sticky

	-- Estanque de acuarela con barquitos de papel
	Paper.disc(POND_POS, 0.3, 0.3, (POND_R + 4) * 2, Color3.fromRGB(190, 220, 250), ground, "WetPaper")
	local water = Paper.disc(POND_POS, 0.45, 0.4, POND_R * 2, C.water, ground, "Water")
	water.Transparency = 0.05
	local boatRng = Random.new(7)
	for k = 1, 4 do
		local a = k / 4 * math.pi * 2 + 0.4
		local p = POND_POS + Vector3.new(math.cos(a), 0, math.sin(a)) * boatRng:NextNumber(5, 14) + Vector3.new(0, 0.45, 0)
		Paper.boat(CFrame.new(p) * CFrame.Angles(0, boatRng:NextNumber(0, math.pi * 2), 0), 1.4, Paper.PAPERS[k + 1], ground)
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
-- UTILIDADES DE DECORACIÓN
-------------------------------------------------------------------------------
local rng = Random.new(20240601)

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-------------------------------------------------------------------------------
-- NAVIDAD: dibujos de papel (crayón) colgados y bastones de dulce
-------------------------------------------------------------------------------
local XMAS = Config.Christmas

local function ornamentImage(id: string): string
	for _, o in ipairs(XMAS.ORNAMENTS) do
		if o.id == id then
			return o.image
		end
	end
	return ""
end

-- Cuelga un dibujo al azar de «hook» (con hilo de largo «drop»)
local function hangOrnament(hook: Vector3, drop: number, size: number, parent: Instance)
	local o = pick(XMAS.ORNAMENTS)
	Paper.ornament(hook, drop, size, o.image, o.emoji, rng:NextNumber(0, math.pi), parent)
end

-- Bastón de dulce clavado junto a algo (a «gap» studs de «pos»)
local function candyCaneNear(pos: Vector3, gap: number, height: number, parent: Instance)
	local a = rng:NextNumber(0, math.pi * 2)
	local p = pos + Vector3.new(math.cos(a) * gap, -0.3, math.sin(a) * gap)
	Paper.candyCane(p, height, math.max(0.35, height * 0.09), a + math.pi + rng:NextNumber(-0.6, 0.6), parent)
end

-- Guirnalda sobre un camino: dos lápices altos clavados a los lados, un hilo
-- de lana roja que cuelga en curva y dibujos de papel colgados del hilo.
-- a y b = pies de los lápices.
local function garland(a: Vector3, b: Vector3, height: number)
	local model = Instance.new("Model")
	model.Name = "Garland"
	local up = Vector3.new(0, 1, 0)
	for _, base in ipairs({ a, b }) do
		Paper.pencil(base - up * 1, up, height + 3, 1.2, pick(Paper.PAPERS), model, true)
		candyCaneNear(base, 1.6, 4.5, model)
	end
	local ta, tb = a + up * height, b + up * height
	local sag = 2.2
	local segs = 14
	local prev = ta
	local points = {}
	for k = 1, segs do
		local t = k / segs
		local p = ta:Lerp(tb, t) - up * (sag * 4 * t * (1 - t))
		Paper.rod(prev, p, 0.16, Color3.fromRGB(205, 35, 50), model, "Yarn").CanCollide = false
		table.insert(points, p)
		prev = p
	end
	local yaw = math.atan2(-(tb - ta).Z, (tb - ta).X)
	for k = 2, segs - 2, 2 do
		local o = pick(XMAS.ORNAMENTS)
		Paper.ornament(points[k], rng:NextNumber(0.3, 1.2), 2.6, o.image, o.emoji, yaw + rng:NextNumber(-0.25, 0.25), model)
	end
	model.Parent = decor
end

-------------------------------------------------------------------------------
-- DECORACIÓN (origami y material escolar)
-------------------------------------------------------------------------------
-- Árbol: pino de origami (pirámides apiladas) o un lápiz / cera clavado en el suelo
local function tree(pos: Vector3)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local kind = rng:NextNumber()
	if kind < 0.62 then
		local green = pick(Paper.GREENS)
		local trunkH = rng:NextNumber(2.5, 4)
		Paper.rod(pos - Vector3.new(0, 0.5, 0), pos + Vector3.new(0, trunkH, 0), 1.4, C.kraft, model, "Trunk", Enum.Material.Cardboard)
		local half = rng:NextNumber(4, 5.5)
		local y = trunkH
		local rot = rng:NextNumber(0, math.pi)
		local festive = XMAS.ENABLED and rng:NextNumber() < 0.65
		for level = 1, 3 do
			local h = half * 1.5
			local r = rot + level * 0.4
			Paper.pyramid(pos + Vector3.new(0, y, 0), half, h, r, Paper.light(green, 0.12), Paper.shade(green, 0.1), model, 0.3)
			if festive and level <= 2 then
				-- Un dibujo de papel colgando de dos esquinas de cada piso
				for k = 0, 3, 2 do
					local a = r + (k + level % 2) * math.pi / 2 + math.pi / 4
					local corner = pos + Vector3.new(math.cos(a) * half * math.sqrt(2) * 0.97, y, math.sin(a) * half * math.sqrt(2) * 0.97)
					hangOrnament(corner, 0.5, 1.7, model)
				end
			end
			y += h * 0.5
			half *= 0.72
		end
		if festive then
			-- Estrella de papel en la punta
			Paper.ornament(pos + Vector3.new(0, y + 2.6, 0), 0, 2.4, ornamentImage("star"), "⭐", rng:NextNumber(0, math.pi), model)
		end
	elseif kind < 0.85 then
		local tilt = rng:NextNumber(0.05, 0.2)
		local ang = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.sin(tilt) * math.cos(ang), math.cos(tilt), math.sin(tilt) * math.sin(ang))
		Paper.pencil(pos - Vector3.new(0, 1.5, 0), dir, rng:NextNumber(13, 18), 1.8, pick(Paper.PAPERS), model, false)
		if XMAS.ENABLED and rng:NextNumber() < XMAS.CANDY_CANE_CHANCE then
			candyCaneNear(pos, 2.2, rng:NextNumber(5, 8), model)
		end
	else
		local tilt = rng:NextNumber(0.05, 0.18)
		local ang = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.sin(tilt) * math.cos(ang), math.cos(tilt), math.sin(tilt) * math.sin(ang))
		Paper.crayon(pos - Vector3.new(0, 0.5, 0), dir, rng:NextNumber(10, 14), 2.2, pick(Paper.PAPERS), model)
	end
	model.Parent = decor
end

-- Arbusto: bolas de papel arrugado
local function bush(pos: Vector3)
	local d = rng:NextNumber(2.6, 4)
	local color = if rng:NextNumber() < 0.7 then pick(Paper.GREENS) else pick(Paper.PAPERS)
	Paper.crumple(pos + Vector3.new(0, d * 0.35, 0), d, color, decor)
	if rng:NextNumber() < 0.5 then
		Paper.crumple(pos + Vector3.new(d * 0.5, d * 0.25, rng:NextNumber(-1, 1)), d * 0.7, Paper.light(color, 0.15), decor)
	end
end

local function flowerBed(center: Vector3, count: number)
	local color = pick(Paper.PAPERS)
	for _ = 1, count do
		local a = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(0, 2.6)
		local p = center + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		Paper.flower(p, rng:NextNumber(1, 1.7), if rng:NextNumber() < 0.3 then pick(Paper.PAPERS) else color, decor)
	end
end

-- Banco: una goma de borrar gigante (el Seat es la propia goma)
local function bench(cf: CFrame)
	local color = pick({ C.eraser, Color3.fromRGB(140, 200, 255), Color3.fromRGB(255, 210, 120) })
	local seat = Instance.new("Seat")
	seat.Name = "Bench"
	seat.Anchored = true
	seat.Size = Vector3.new(5.5, 1.6, 2.2)
	seat.CFrame = cf * CFrame.new(0, 0.8, 0)
	seat.Color = color
	seat.Material = Enum.Material.Rubber
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = decor
	Paper.part({
		Name = "EraserSleeve", Size = Vector3.new(2.4, 1.66, 2.26), CFrame = cf * CFrame.new(1.4, 0.8, 0),
		Color = Color3.fromRGB(70, 120, 210), CanCollide = false, Parent = decor,
	})
end

-- Farola: rotulador fluorescente con la punta encendida
local function lamp(pos: Vector3)
	local color = pick(Paper.HIGHLIGHTERS)
	local up = Vector3.new(0, 1, 0)
	Paper.rod(pos, pos + up * 6.5, 1.6, color, decor, "HighlighterBody")
	Paper.rod(pos + up * 3.8, pos + up * 5.6, 1.7, Paper.shade(color, 0.18), decor, "HighlighterGrip")
	Paper.rod(pos + up * 6.5, pos + up * 8.6, 1.75, Paper.shade(color, 0.08), decor, "HighlighterCap")
	local tip = Paper.part({
		Name = "HighlighterTip", Size = Vector3.new(0.9, 0.8, 0.5), Position = pos + up * 9,
		Color = color, Material = Enum.Material.Neon, CastShadow = false, Parent = decor,
	})
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 16
	light.Brightness = 1.1
	light.Parent = tip
end

-- Valla: lápices cortos de postes y una regla de travesaño
local function fence(a: Vector3, b: Vector3)
	local len = (b - a).Magnitude
	if len < 2 then
		return
	end
	local cf = CFrame.lookAt(a, b)
	local posts = math.max(1, math.floor(len / 8))
	for k = 0, posts do
		local p = (cf * CFrame.new(0, 0, -len * k / posts)).Position
		Paper.pencil(p, Vector3.new(0, 1, 0), 3, 0.6, nil, decor, true)
		if XMAS.ENABLED and k > 0 and k < posts and rng:NextNumber() < 0.2 then
			candyCaneNear(p, 0.8, 3.6, decor)
		end
	end
	local mid = (a + b) / 2 + Vector3.new(0, 1.7, 0)
	Paper.part({
		Name = "RulerRail", Size = Vector3.new(0.2, 0.7, len), CFrame = CFrame.lookAt(mid, b + Vector3.new(0, 1.7, 0)),
		Color = C.ruler, Parent = decor,
	})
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

	-- Plaza central: bancos-goma, farolas-fluorescente y flores en las diagonales
	for k = 0, 3 do
		local ang = math.rad(45 + k * 90)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		bench(CFrame.lookAt(dir * (PLAZA_R - 5) + Vector3.new(0, TOP_PLAZA, 0), Vector3.new(0, TOP_PLAZA, 0)))
		lamp(dir * (PLAZA_R - 1.5) + Vector3.new(0, TOP_PLAZA, 0))
		flowerBed(dir * (PLAZA_R + 6), 6)
	end
	-- Cubilete con lápices y ceras detrás del spawn (sur)
	local cup = Vector3.new(0, TOP_PLAZA, 11)
	Paper.disc(cup, TOP_PLAZA + 4.5, 4.5, 6, Paper.PAPERS[6], decor, "PencilCup")
	Paper.disc(cup, TOP_PLAZA + 4.6, 0.2, 5.2, Paper.shade(Paper.PAPERS[6], 0.35), decor, "PencilCupInside")
	for k = 1, 5 do
		local a = k / 5 * math.pi * 2
		local dir = Vector3.new(math.cos(a) * 0.25, 1, math.sin(a) * 0.25).Unit
		local base = cup + Vector3.new(math.cos(a) * 1.2, 1, math.sin(a) * 1.2)
		if k % 2 == 0 then
			Paper.crayon(base, dir, 8, 0.9, Paper.PAPERS[k], decor)
		else
			Paper.pencil(base, dir, 9, 0.8, nil, decor, true)
		end
	end
	if XMAS.ENABLED then
		-- Dos bastones de dulce asomando del cubilete
		Paper.candyCane(cup + Vector3.new(-1.4, 1, -0.6), 8.5, 0.8, math.rad(200), decor)
		Paper.candyCane(cup + Vector3.new(1.2, 1, 0.9), 7.5, 0.8, math.rad(-20), decor)
	end

	-- Caminos a las zonas (la avenida norte tiene huecos para los ramales)
	for _, L in ipairs(layouts) do
		local a = L.dir * (PLAZA_R + 2)
		local b = L.entry - L.dir * 4
		local gaps = nil
		if L.index == 1 then
			gaps = { { at = math.abs(SPUR_Z) - (PLAZA_R + 2), half = SPUR_W / 2 + 1.5 } }
		end
		dressPath(a, b, PATH_W, gaps)
		-- Farolas en las esquinas de la cartulina y arbustos en el borde
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				lamp((L.cf * CFrame.new(sx * (L.size.X / 2 - 2.5), TOP_PLAZA, sz * (L.size.Z / 2 - 2.5))).Position)
			end
			for k = 1, 3 do
				bush((L.cf * CFrame.new(sx * (L.size.X / 2 + 5), 0, (k - 2) * L.size.Z / 3)).Position)
			end
		end
	end
	dressPath(Vector3.new(0, 0, PLAZA_R + 2), POND_POS + Vector3.new(0, 0, -POND_R - 6), PATH_W - 2)

	-- Navidad: guirnaldas de dibujos de papel cruzando los caminos
	if XMAS.ENABLED then
		local function across(a: Vector3, b: Vector3, width: number, d: number)
			local cf = CFrame.lookAt(a, b) * CFrame.new(0, 0, -d)
			local off = width / 2 + 1.6
			garland((cf * CFrame.new(-off, 0, 0)).Position, (cf * CFrame.new(off, 0, 0)).Position, 12)
		end
		for _, L in ipairs(layouts) do
			local a = L.dir * (PLAZA_R + 2)
			local b = L.entry - L.dir * 4
			for _, d in ipairs({ 14, 38 }) do
				if d < (b - a).Magnitude - 2 then
					across(a, b, PATH_W, d)
				end
			end
		end
		across(Vector3.new(0, 0, PLAZA_R + 2), POND_POS, PATH_W - 2, 19)
	end

	-- Estanque: bancos mirando al agua, flores y grullas en la orilla
	for _, deg in ipairs({ 0, 90, 180 }) do
		local ang = math.rad(deg)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		bench(CFrame.lookAt(POND_POS + dir * (POND_R + 7), POND_POS))
	end
	for k = 0, 5 do
		local ang = math.rad(20 + k * 60)
		local p = POND_POS + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (POND_R + 10)
		if k % 2 == 0 then
			flowerBed(p, 6)
		else
			Paper.crane(CFrame.lookAt(p, POND_POS) * CFrame.Angles(0, math.rad(90), 0), 1.6, pick(Paper.PAPERS), decor)
		end
	end

	-- Plazas de la ruleta y el leaderboard: farolas y flores alrededor
	for _, spot in pairs(SPOTS) do
		for _, deg in ipairs({ 60, 120, 240, 300 }) do
			local ang = math.rad(deg)
			local p = spot * Vector3.new(math.cos(ang) * (SPOT_R + 3.5), 0, math.sin(ang) * (SPOT_R + 3.5))
			if deg == 120 or deg == 240 then
				lamp(p)
			else
				flowerBed(p, 6)
			end
		end
	end

	-- Aviones y grullas de papel volando por el cielo
	for k = 1, 8 do
		local a = k / 8 * math.pi * 2
		local r = rng:NextNumber(40, 110)
		local p = Vector3.new(math.cos(a) * r, rng:NextNumber(22, 38), math.sin(a) * r)
		local heading = CFrame.new(p) * CFrame.Angles(0, a + math.pi / 2, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.15, 0.15))
		if k % 2 == 0 then
			Paper.plane(heading, 2.5, pick(Paper.PAPERS), decor)
		else
			Paper.crane(heading, 2.2, pick(Paper.PAPERS), decor)
		end
	end

	-- Árboles, arbustos, flores, grullas y pilas de libros al azar en la hoja
	local counts = { tree = 0, bush = 0, bed = 0, crane = 0, books = 0 }
	local goals = { tree = 45, bush = 40, bed = 16, crane = 10, books = 6 }
	local order = { "tree", "bush", "bed", "crane", "books" }
	for _ = 1, 2000 do
		local kind = nil
		for _, k in ipairs(order) do
			if counts[k] < goals[k] then
				kind = k
				break
			end
		end
		if not kind then
			break
		end
		local x = rng:NextNumber(-PARK_HALF + 8, PARK_HALF - 8)
		local z = rng:NextNumber(-PARK_HALF + 8, PARK_HALF - 8)
		local margin = (kind == "tree" or kind == "books") and 7 or 3
		local p = Vector3.new(x, 0, z)
		if x > SPIRAL_X + 6 and isFree(p, margin) then
			local g = groundAt(x, z)
			if g and (kind == "tree" or g.Y < 0.5) then
				if kind == "tree" then
					tree(g)
					reserveCircle(g, 4) -- separa los árboles entre sí
				elseif kind == "bush" then
					bush(g)
				elseif kind == "bed" then
					flowerBed(g, 5)
				elseif kind == "crane" then
					Paper.crane(CFrame.new(g) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), 1.5, pick(Paper.PAPERS), decor)
				else
					Paper.bookStack(CFrame.new(g) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), rng:NextInteger(2, 4), 7, rng, decor)
					reserveCircle(g, 5)
				end
				counts[kind] += 1
			end
		end
	end
end

-------------------------------------------------------------------------------
-- MESAS (material escolar): duelos = tablilla con pinza sobre patas-lápiz;
-- redondas = rollo de cinta washi con tapa de cartón sobre una barra de
-- pegamento. Asientos = gomas de borrar. Vistas desde arriba: cartón con borde
-- del color de la zona (igual que la pantalla de juego 2D).
-------------------------------------------------------------------------------
local SEAT_COLORS = {
	Color3.fromRGB(110, 150, 255),
	Color3.fromRGB(255, 120, 190),
	Color3.fromRGB(90, 215, 140),
	Color3.fromRGB(255, 170, 80),
	Color3.fromRGB(255, 110, 115),
	Color3.fromRGB(90, 210, 230),
}

-- El Seat es invisible; encima va una goma de borrar decorativa
local function addSeat(model: Model, index: number, pos: Vector3, center: Vector3): Seat
	local color = SEAT_COLORS[(index - 1) % #SEAT_COLORS + 1]
	local seat = Instance.new("Seat")
	seat.Name = "Seat" .. index
	seat.Anchored = true
	seat.Size = Vector3.new(2.5, 1, 2.5)
	seat.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
	seat.Transparency = 1
	seat.Parent = model
	local floorY = pos.Y - 1.2
	local cf = CFrame.lookAt(Vector3.new(pos.X, floorY + 0.85, pos.Z), Vector3.new(center.X, floorY + 0.85, center.Z))
		* CFrame.Angles(0, math.rad(90), 0)
	Paper.part({
		Name = "EraserSeat", Size = Vector3.new(3, 1.7, 2.4), CFrame = cf, Color = color,
		Material = Enum.Material.Rubber, CanCollide = false, Parent = model,
	})
	Paper.part({
		Name = "EraserSleeve", Size = Vector3.new(1.3, 1.76, 2.46), CFrame = cf * CFrame.new(0.9, 0, 0),
		Color = C.white, CanCollide = false, Parent = model,
	})
	return seat
end

-- Detalle decorativo: la hoja (mismo gris que el tablero 2D) con unos puntos y
-- una línea, y un rotulador por asiento (del color del asiento) junto a la hoja.
local PAPER_COLOR = Color3.fromRGB(216, 216, 216) -- = UI.THEME.board del cliente
local PAPER = 3.6

local function marker(model: Model, from: Vector3, to: Vector3, color: Color3)
	Paper.rod(from, to, 0.34, color, model, "Marker").CanCollide = false
	Paper.ball(from, 0.34, color, model, "Marker").CanCollide = false
	Paper.rod(from:Lerp(to, 0.8), to, 0.4, C.white, model, "MarkerCap").CanCollide = false
end

-- Lapicero tumbado (puntos y cajas)
local function smallPen(model: Model, from: Vector3, to: Vector3, color: Color3)
	local body = Paper.rod(from, from:Lerp(to, 0.8), 0.3, Color3.fromRGB(235, 240, 248), model, "Pen")
	body.Transparency = 0.4
	body.CanCollide = false
	Paper.rod(from, from:Lerp(to, 0.85), 0.1, color, model, "PenInk").CanCollide = false
	Paper.rod(from:Lerp(to, 0.8), to, 0.16, C.white, model, "PenTip").CanCollide = false
	Paper.rod(from, from:Lerp(to, 0.08), 0.32, color, model, "PenPlug").CanCollide = false
end

-- Crayón tumbado (pintar cuadros)
local function smallCrayon(model: Model, from: Vector3, to: Vector3, color: Color3)
	Paper.rod(from, from:Lerp(to, 0.85), 0.38, color, model, "Crayon").CanCollide = false
	Paper.rod(from:Lerp(to, 0.2), from:Lerp(to, 0.7), 0.4, Paper.light(color, 0.35), model, "CrayonWrapper").CanCollide = false
	Paper.rod(from:Lerp(to, 0.85), to, 0.22, color, model, "CrayonTip").CanCollide = false
end

local TOOLS = { numbers = marker, dots = smallPen, paint = smallCrayon }

-- Hoja de puntos y cajas: rejilla de puntos, unas rayas y una caja ganada
local function dotsSheet(model: Model, base: CFrame)
	local n, step = 5, 0.72
	local function at(r, c)
		return base * CFrame.new((c - (n - 1) / 2) * step, 0.08, (r - (n - 1) / 2) * step)
	end
	for r = 0, n - 1 do
		for c = 0, n - 1 do
			Paper.part({
				Name = "PaperDot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.2, 0.2),
				CFrame = at(r, c) * CFrame.Angles(0, 0, math.rad(90)),
				Color = C.ink, CanCollide = false, CastShadow = false, Parent = model,
			})
		end
	end
	local lines = {
		{ 1, 1, 1, 2, 1 }, { 1, 2, 2, 2, 1 }, { 2, 2, 2, 1, 1 }, { 2, 1, 1, 1, 2 },
		{ 3, 3, 3, 4, 2 }, { 0, 0, 0, 1, 2 }, { 3, 0, 4, 0, 1 }, { 2, 3, 2, 4, 3 },
	}
	for _, l in ipairs(lines) do
		local a, b = at(l[1], l[2]).Position, at(l[3], l[4]).Position
		Paper.part({
			Name = "PaperLine", Size = Vector3.new(0.08, 0.03, (b - a).Magnitude),
			CFrame = CFrame.lookAt((a + b) / 2, b), Color = SEAT_COLORS[l[5]], CanCollide = false, CastShadow = false, Parent = model,
		})
	end
	-- Caja cerrada (la 1,1 → 2,2), rellena del color del que la ganó
	Paper.part({
		Name = "PaperBox", Size = Vector3.new(step * 0.8, 0.02, step * 0.8),
		CFrame = base * CFrame.new((1.5 - (n - 1) / 2) * step, 0.07, (1.5 - (n - 1) / 2) * step),
		Color = Paper.light(SEAT_COLORS[1], 0.4), CanCollide = false, CastShadow = false, Parent = model,
	})
end

-- Hoja de pintar cuadros: cuadrícula con dos manchas de crayón que se persiguen
local function paintSheet(model: Model, base: CFrame)
	local n = 8
	local step = PAPER * 0.9 / n
	local pattern = {
		"11100000",
		"11110000",
		"01110000",
		"00110022",
		"00000222",
		"00002222",
		"00000220",
		"00000000",
	}
	for r = 1, n do
		for c = 1, n do
			local v = tonumber(string.sub(pattern[r], c, c))
			if v and v > 0 then
				Paper.part({
					Name = "PaperCell", Size = Vector3.new(step * 0.94, 0.03, step * 0.94),
					CFrame = base * CFrame.new((c - 0.5 - n / 2) * step, 0.075, (r - 0.5 - n / 2) * step),
					Color = SEAT_COLORS[v], Material = Enum.Material.Sand, CanCollide = false, CastShadow = false, Parent = model,
				})
			end
		end
	end
end

local function decorateTop(model: Model, origin: CFrame, topY: number, seatsCount: number, gameId: string)
	local base = CFrame.new(origin.Position.X, topY, origin.Position.Z) * origin.Rotation
	Paper.part({
		Name = "Paper", Size = Vector3.new(PAPER, 0.06, PAPER), CFrame = base * CFrame.new(0, 0.03, 0),
		Color = PAPER_COLOR, CanCollide = false, CastShadow = false, Parent = model,
	})
	local tool = TOOLS[gameId] or marker
	if gameId == "dots" then
		dotsSheet(model, base)
	elseif gameId == "paint" then
		paintSheet(model, base)
	end
	-- Tres parejas de puntos y una línea ya unida, como en una partida
	local dots = gameId ~= "numbers" and {} or {
		{ -1.1, -1.2, 1 }, { 0.9, 0.6, 1 }, { -0.9, 1.1, 2 }, { 1.2, -0.9, 2 }, { 0.1, -0.3, 3 }, { -0.4, 0.4, 3 },
	}
	for _, d in ipairs(dots) do
		Paper.part({
			Name = "PaperDot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.42, 0.42),
			CFrame = base * CFrame.new(d[1], 0.085, d[2]) * CFrame.Angles(0, 0, math.rad(90)),
			Color = SEAT_COLORS[d[3]], CanCollide = false, CastShadow = false, Parent = model,
		})
	end
	if gameId == "numbers" then
		local a, b = (base * CFrame.new(-1.1, 0.08, -1.2)).Position, (base * CFrame.new(0.9, 0.08, 0.6)).Position
		Paper.part({
			Name = "PaperLine", Size = Vector3.new(0.1, 0.04, (b - a).Magnitude),
			CFrame = CFrame.lookAt((a + b) / 2, b), Color = SEAT_COLORS[1], CanCollide = false, CastShadow = false, Parent = model,
		})
	end
	-- Rotuladores: tumbados junto a la hoja, delante de cada asiento
	local y = 0.17
	if seatsCount <= 2 then
		for s = 1, seatsCount do
			local side = (s == 1) and 1 or -1
			tool(model, (base * CFrame.new(side * 2.5, y, side * 0.1)).Position, (base * CFrame.new(side * 2.5, y, side * 1.5)).Position, SEAT_COLORS[s])
		end
	else
		for s = 1, seatsCount do
			local angle = (s - 1) / seatsCount * math.pi * 2
			local radial = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local tangent = Vector3.new(math.cos(angle), 0, -math.sin(angle))
			local c = radial * 3.25
			tool(model, (base * CFrame.new(c - tangent * 0.7 + Vector3.new(0, y, 0))).Position, (base * CFrame.new(c + tangent * 0.7 + Vector3.new(0, y, 0))).Position, SEAT_COLORS[s])
		end
	end
end

-- 2 asientos: tablilla rectangular, jugadores frente a frente.
-- 3 o más: rollo de cinta redondo con los asientos repartidos alrededor.
local function buildTable(name: string, origin: CFrame, seatsCount: number, zoneColor: Color3, gameId: string)
	local model = Instance.new("Model")
	model.Name = name
	local center = origin.Position
	local y0 = center.Y -- suelo bajo la mesa
	local top
	local seats = {}
	local up = Vector3.new(0, 1, 0)
	if seatsCount <= 2 then
		-- Tablilla (clipboard): cartón con borde de color y pinza metálica
		top = Paper.sheet(origin, y0 + 3.4, 6.4, 4.4, 0.4, C.kraft, model, "Top", Enum.Material.Cardboard)
		Paper.sheet(origin, y0 + 3.25, 6.9, 4.9, 0.3, zoneColor, model, "Rim")
		Paper.part({
			Name = "Clip", Size = Vector3.new(0.6, 0.35, 2.4), CFrame = origin * CFrame.new(-2.75, 3.55, 0),
			Color = C.metal, Material = Enum.Material.Metal, Parent = model,
		})
		Paper.rod((origin * CFrame.new(-2.75, 3.8, -1)).Position, (origin * CFrame.new(-2.75, 3.8, 1)).Position, 0.35, C.metal, model, "ClipRoll", Enum.Material.Metal)
		for _, x in ipairs({ -2.4, 2.4 }) do
			for _, z in ipairs({ -1.4, 1.4 }) do
				Paper.pencil((origin * CFrame.new(x, 0, z)).Position, up, 3.1, 0.7, nil, model, false)
			end
		end
		for s = 1, seatsCount do
			local z = (s == 1) and 4.6 or -4.6
			table.insert(seats, addSeat(model, s, (origin * CFrame.new(0, 1.2, z)).Position, center))
		end
	else
		-- Rollo de cinta washi (borde del color de la zona) con tapa de cartón
		local diameter = 6 + seatsCount * 0.75
		Paper.disc(center, y0 + 3.3, 1, diameter + 0.6, zoneColor, model, "Rim")
		top = Paper.disc(center, y0 + 3.4, 0.4, diameter - 0.8, C.kraft, model, "Top", Enum.Material.Cardboard)
		-- Pie: barra de pegamento
		Paper.rod(Vector3.new(center.X, y0, center.Z), Vector3.new(center.X, y0 + 2.8, center.Z), 1.8, Color3.fromRGB(165, 125, 235), model, "GlueStick")
		Paper.rod(Vector3.new(center.X, y0 + 1, center.Z), Vector3.new(center.X, y0 + 2, center.Z), 1.85, C.white, model, "GlueLabel")
		Paper.disc(center, y0 + 0.3, 0.3, 4, C.kraft, model, "Foot", Enum.Material.Cardboard)
		local radius = diameter / 2 + 2.4
		for s = 1, seatsCount do
			local angle = (s - 1) / seatsCount * math.pi * 2
			local p = origin * CFrame.new(math.sin(angle) * radius, 1.2, math.cos(angle) * radius)
			table.insert(seats, addSeat(model, s, p.Position, center))
		end
	end
	decorateTop(model, origin, y0 + 3.4, seatsCount, gameId)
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
	local function line(name: string, y: number, h: number, text: string, textColor: Color3, auto: boolean, font: Enum.Font)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.Font = font
		l.TextScaled = true
		l.TextColor3 = textColor
		l.TextStrokeColor3 = C.ink
		l.TextStrokeTransparency = 0.15
		l.AutoLocalize = auto
		l.Text = text
		l.Parent = bb
		return l
	end
	line("Zone", 0, 0.27, zoneName, Paper.light(color, 0.35), true, FONT_TITLE)
	local level = line("Level", 0.27, 0.24, "", Color3.new(1, 1, 1), true, FONT_HAND)
	local count = line("Count", 0.51, 0.24, "", Color3.new(1, 1, 1), false, FONT_HAND)
	local status = line("Status", 0.75, 0.25, "", Color3.new(1, 1, 1), true, FONT_HAND)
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
	if tg.size then
		labels.count.Text ..= string.format("  ·  📐 %d×%d", tg.size, tg.size)
	end
	if tg.levelId then
		local level = Config.level(tg.levelId)
		labels.level.Text = Strings["LEVEL_" .. string.upper(level.id)] or level.id
		labels.level.TextColor3 = Paper.light(level.color, 0.3)
	else
		labels.level.Text = Strings["HINT_" .. string.upper(tg.gameId)] or ""
		labels.level.TextColor3 = Color3.new(1, 1, 1)
	end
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

-- Luz de "mesa de estudio": día claro, sombras nítidas de papel recortado,
-- colores limpios. (Lighting.Technology = Future se fija en default.project.json.)
local function setupLighting()
	Lighting.ClockTime = 14
	Lighting.GeographicLatitude = 30
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(150, 150, 160)
	Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 192)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 248, 235)
	Lighting.ShadowSoftness = 0.35
	Lighting.EnvironmentDiffuseScale = 0.9
	Lighting.EnvironmentSpecularScale = 0.1
	if not Lighting:FindFirstChildOfClass("Sky") then
		Instance.new("Sky").Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atm = Instance.new("Atmosphere")
		atm.Density = 0.2
		atm.Offset = 0.1
		atm.Haze = 0.4
		atm.Glare = 0
		atm.Color = Color3.fromRGB(240, 242, 252)
		atm.Decay = Color3.fromRGB(205, 220, 245)
		atm.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Saturation = 0.12
		cc.Contrast = 0.05
		cc.Brightness = 0.02
		cc.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.25
		bloom.Size = 20
		bloom.Threshold = 1.8
		bloom.Parent = Lighting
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
	local title = Paper.part({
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
		local lo, hi = math.huge, 0
		for _, n in ipairs(L.zone.tables) do
			lo, hi = math.min(lo, n), math.max(hi, n)
		end
		local players = (lo == hi) and tostring(lo) or (lo .. "–" .. hi)
		arch(CFrame.lookAt(p, p - L.dir), PATH_W, 15, L.zone.color, zoneName(L.zone), "👥 " .. players, L.zone.posts)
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
				seats, top = buildTable(name, origin * CFrame.new(0, TOP_PLAZA, 0), zone.tables[k], zone.color, zone.game)
			end
			if #seats == 0 or not top then
				warn("[Lobby] La mesa '" .. name .. "' no tiene asientos (Seat) o piezas; se ignora")
				continue
			end
			local labels = tableBillboard(top, zoneName(zone), zone.color)
			local capacity = math.min(zone.tables[k] or #seats, #seats)
			local onStatus = function(g)
				showStatus(labels, g)
			end
			local tg
			if zone.game == "dots" then
				tg = MiniGame.new("dots", DotsGame, nextId, zone.id, k, capacity, seats, onStatus)
			elseif zone.game == "paint" then
				tg = MiniGame.new("paint", PaintGame, nextId, zone.id, k, capacity, seats, onStatus)
			else
				tg = TableGame.new(nextId, zone.id, k, capacity, seats, onStatus)
			end
			showStatus(labels, tg)
			for _, seat in ipairs(seats) do
				hookSeat(seat, tg)
			end
		end
	end

	for _, kind in ipairs({ "start", "point", "release", "revive", "color", "level", "brush", "move", "paint", "size" }) do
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

Lobby.part = Paper.part
Lobby.billboard = billboard

return Lobby
