--[[
	PAPER — piezas para el estilo "mundo de papel": origami y material escolar.
	Todo con Parts normales (sin modelos ni texturas externas):
	  - Paper.tri: cualquier triángulo con dos WedgeParts → pliegues de origami
	    (montañas, árboles, grullas, aviones, barcos, molinillo)
	  - lápices, ceras, rotuladores fluorescentes, gomas, libros, chinchetas…
	Cada cara de un pliegue lleva un tono un poco distinto para que se lea
	como papel doblado.
]]
local Paper = {}

Paper.COLORS = {
	page = Color3.fromRGB(248, 246, 238),     -- hoja de cuaderno
	pageEdge = Color3.fromRGB(232, 228, 216), -- canto de las hojas
	line = Color3.fromRGB(160, 198, 236),     -- renglones azules
	margin = Color3.fromRGB(236, 112, 112),   -- margen rojo
	kraft = Color3.fromRGB(200, 156, 106),    -- cartón
	pencil = Color3.fromRGB(255, 203, 60),
	pencilWood = Color3.fromRGB(240, 205, 155),
	graphite = Color3.fromRGB(70, 70, 82),
	ferrule = Color3.fromRGB(205, 208, 218),
	eraser = Color3.fromRGB(255, 150, 170),
	ruler = Color3.fromRGB(242, 208, 145),
	sticky = Color3.fromRGB(255, 236, 120),
	water = Color3.fromRGB(110, 178, 240),
	ink = Color3.fromRGB(55, 65, 120),
	chalkboard = Color3.fromRGB(46, 92, 72),
	white = Color3.fromRGB(255, 255, 255),
	metal = Color3.fromRGB(190, 195, 205),
}

-- Papeles de colores (origami, cartulinas, washi)
Paper.PAPERS = {
	Color3.fromRGB(255, 140, 150),
	Color3.fromRGB(255, 190, 110),
	Color3.fromRGB(255, 225, 110),
	Color3.fromRGB(140, 215, 140),
	Color3.fromRGB(110, 190, 240),
	Color3.fromRGB(175, 145, 240),
	Color3.fromRGB(255, 160, 210),
}
Paper.GREENS = {
	Color3.fromRGB(120, 205, 120),
	Color3.fromRGB(90, 185, 130),
	Color3.fromRGB(150, 215, 110),
	Color3.fromRGB(80, 170, 150),
}
Paper.HIGHLIGHTERS = {
	Color3.fromRGB(255, 240, 80),
	Color3.fromRGB(120, 255, 150),
	Color3.fromRGB(255, 120, 200),
	Color3.fromRGB(110, 215, 255),
	Color3.fromRGB(255, 170, 70),
}

local UP = Vector3.new(0, 1, 0)

function Paper.shade(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), k)
end

function Paper.light(c: Color3, k: number?): Color3
	return c:Lerp(Color3.new(1, 1, 1), k or 0.4)
end

function Paper.part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(p :: any)[k] = v
	end
	return p
end

local function wedge(parent: Instance, color: Color3, name: string?): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name or "Fold"
	w.Anchored = true
	w.Material = Enum.Material.SmoothPlastic
	w.Color = color
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

-- Triángulo a-b-c (cualquier orientación) hecho con dos WedgeParts
function Paper.tri(a: Vector3, b: Vector3, c: Vector3, color: Color3, parent: Instance, thickness: number?, name: string?)
	local t = thickness or 0.15
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	-- El lado más largo pasa a ser b-c
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local cross = ac:Cross(ab)
	if cross.Magnitude < 1e-6 then
		return -- triángulo degenerado
	end
	local right = cross.Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local w1 = wedge(parent, color, name)
	w1.Size = Vector3.new(t, height, math.abs(ab:Dot(back)))
	w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
	local w2 = wedge(parent, color, name)
	w2.Size = Vector3.new(t, height, math.abs(ac:Dot(back)))
	w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
end

-- Pirámide de papel: base cuadrada (centro, medio lado, giro) y vértice.
-- Caras alternando dos tonos, como un pliegue de origami.
function Paper.pyramid(center: Vector3, half: number, height: number, rot: number, colorA: Color3, colorB: Color3, parent: Instance, thickness: number?)
	local apex = center + Vector3.new(0, height, 0)
	local corners = {}
	for k = 0, 3 do
		local a = rot + k * math.pi / 2 + math.pi / 4
		table.insert(corners, center + Vector3.new(math.cos(a), 0, math.sin(a)) * half * math.sqrt(2))
	end
	for k = 1, 4 do
		local c1, c2 = corners[k], corners[k % 4 + 1]
		Paper.tri(c1, c2, apex, (k % 2 == 0) and colorA or colorB, parent, thickness or 0.3, "Origami")
	end
end

-- Cilindro de a a b (sin tapas redondeadas)
function Paper.rod(a: Vector3, b: Vector3, d: number, color: Color3, parent: Instance, name: string?, material: Enum.Material?): Part
	local mid = (a + b) / 2
	local dir = b - a
	local upv = if math.abs(dir.Unit:Dot(UP)) > 0.999 then Vector3.new(1, 0, 0) else UP
	return Paper.part({
		Name = name or "Rod", Shape = Enum.PartType.Cylinder, Size = Vector3.new(dir.Magnitude, d, d),
		CFrame = CFrame.lookAt(mid, b, upv) * CFrame.Angles(0, math.rad(90), 0),
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

function Paper.ball(pos: Vector3, d: number, color: Color3, parent: Instance, name: string?, material: Enum.Material?): Part
	return Paper.part({
		Name = name or "Ball", Shape = Enum.PartType.Ball, Size = Vector3.new(d, d, d), Position = pos,
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

-- Disco vertical con la cara de arriba a la altura «top»
function Paper.disc(center: Vector3, top: number, height: number, d: number, color: Color3, parent: Instance, name: string?, material: Enum.Material?): Part
	return Paper.part({
		Name = name or "Disc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, d, d),
		CFrame = CFrame.new(center.X, top - height / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

-- Hoja plana (bloque fino) con la cara de arriba a «top»; cf da X/Z y giro
function Paper.sheet(cf: CFrame, top: number, sx: number, sz: number, thickness: number, color: Color3, parent: Instance, name: string?, material: Enum.Material?): Part
	local p = cf.Position
	return Paper.part({
		Name = name or "Sheet", Size = Vector3.new(sx, thickness, sz),
		CFrame = CFrame.new(p.X, top - thickness / 2, p.Z) * cf.Rotation,
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

-- Esquina doblada: solapa triangular más clara sobre una esquina de la hoja
function Paper.foldedCorner(sheet: BasePart, size: number, color: Color3, parent: Instance)
	local cf = sheet.CFrame
	local hx, hy, hz = sheet.Size.X / 2, sheet.Size.Y / 2, sheet.Size.Z / 2
	local y = hy + 0.06
	local corner = (cf * CFrame.new(hx, y, hz)).Position
	local p1 = (cf * CFrame.new(hx - size, y, hz)).Position
	local p2 = (cf * CFrame.new(hx, y, hz - size)).Position
	local tip = (cf * CFrame.new(hx - size, y + 0.05, hz - size)).Position
	Paper.tri(p1, p2, tip, Paper.light(color, 0.45), parent, 0.08, "FoldFlap")
	-- sombrita bajo la solapa: el hueco de la esquina se ve más oscuro
	Paper.tri(p1, p2, corner, Paper.shade(color, 0.2), parent, 0.06, "FoldShadow")
end

-- Lápiz de «base» hacia «dir» (unitario). tipUp = punta arriba.
function Paper.pencil(base: Vector3, dir: Vector3, length: number, d: number, color: Color3?, parent: Instance, tipUp: boolean?)
	local L = length
	local function at(k: number): Vector3
		return if tipUp then base + dir * (L * k) else base + dir * (L * (1 - k))
	end
	-- k = 0 en la goma, k = 1 en la punta
	Paper.rod(at(0), at(0.07), d * 0.97, Paper.COLORS.eraser, parent, "PencilEraser", Enum.Material.Rubber)
	Paper.rod(at(0.07), at(0.12), d * 1.03, Paper.COLORS.ferrule, parent, "PencilFerrule", Enum.Material.Metal)
	Paper.rod(at(0.12), at(0.86), d, color or Paper.COLORS.pencil, parent, "PencilBody")
	Paper.rod(at(0.86), at(0.95), d * 0.55, Paper.COLORS.pencilWood, parent, "PencilWood")
	Paper.ball(at(0.96), d * 0.32, Paper.COLORS.graphite, parent, "PencilTip")
end

-- Cera de colores (punta arriba)
function Paper.crayon(base: Vector3, dir: Vector3, length: number, d: number, color: Color3, parent: Instance)
	local function at(k: number): Vector3
		return base + dir * (length * k)
	end
	Paper.rod(at(0), at(0.8), d, color, parent, "CrayonBody")
	Paper.rod(at(0.18), at(0.68), d * 1.06, Paper.light(color, 0.35), parent, "CrayonWrapper")
	Paper.rod(at(0.22), at(0.25), d * 1.08, Paper.shade(color, 0.25), parent, "CrayonStripe")
	Paper.rod(at(0.61), at(0.64), d * 1.08, Paper.shade(color, 0.25), parent, "CrayonStripe")
	Paper.rod(at(0.8), at(0.92), d * 0.7, color, parent, "CrayonTip")
	Paper.ball(at(0.93), d * 0.5, color, parent, "CrayonTip")
end

-- Rotulador gigante (punta arriba): cuerpo de color, etiqueta blanca y capuchón
function Paper.marker(base: Vector3, dir: Vector3, length: number, d: number, color: Color3, parent: Instance)
	local function at(k: number): Vector3
		return base + dir * (length * k)
	end
	Paper.rod(at(0), at(0.04), d * 0.9, Paper.shade(color, 0.3), parent, "MarkerPlug")
	Paper.rod(at(0.04), at(0.7), d, color, parent, "MarkerBody")
	Paper.rod(at(0.22), at(0.52), d * 1.03, Paper.COLORS.white, parent, "MarkerLabel")
	Paper.rod(at(0.3), at(0.33), d * 1.05, color, parent, "MarkerLabelStripe")
	Paper.rod(at(0.41), at(0.44), d * 1.05, color, parent, "MarkerLabelStripe")
	Paper.rod(at(0.68), at(0.95), d * 1.08, Paper.shade(color, 0.12), parent, "MarkerCap")
	Paper.ball(at(0.95), d * 1.08, Paper.shade(color, 0.12), parent, "MarkerCapTop")
	-- Clip del capuchón
	local side = dir:Cross(Vector3.new(0, 0, 1))
	if side.Magnitude < 0.1 then
		side = dir:Cross(Vector3.new(1, 0, 0))
	end
	side = side.Unit
	Paper.rod(at(0.72) + side * d * 0.6, at(0.92) + side * d * 0.6, d * 0.18, Paper.shade(color, 0.25), parent, "MarkerClip")
end

-- Lapicero (bolígrafo) gigante, punta arriba: cuerpo transparente con el tubo
-- de tinta dentro, grip de goma, cono blanco y punta metálica
function Paper.pen(base: Vector3, dir: Vector3, length: number, d: number, color: Color3, parent: Instance)
	local function at(k: number): Vector3
		return base + dir * (length * k)
	end
	Paper.rod(at(0), at(0.05), d * 0.95, color, parent, "PenPlug")
	local body = Paper.rod(at(0.05), at(0.74), d, Color3.fromRGB(235, 240, 248), parent, "PenBody")
	body.Transparency = 0.45
	Paper.rod(at(0.05), at(0.8), d * 0.28, color, parent, "PenInk")
	Paper.rod(at(0.62), at(0.76), d * 1.04, Paper.shade(color, 0.1), parent, "PenGrip", Enum.Material.Rubber)
	Paper.rod(at(0.76), at(0.86), d * 0.75, Paper.COLORS.white, parent, "PenCone")
	Paper.rod(at(0.86), at(0.93), d * 0.42, Paper.COLORS.white, parent, "PenCone")
	Paper.rod(at(0.93), at(0.98), d * 0.16, Paper.COLORS.metal, parent, "PenTip", Enum.Material.Metal)
	Paper.ball(at(0.985), d * 0.14, Paper.COLORS.graphite, parent, "PenBall", Enum.Material.Metal)
	-- Clip del lapicero (abajo, que con la punta arriba es donde va el botón)
	local side = dir:Cross(Vector3.new(0, 0, 1))
	if side.Magnitude < 0.1 then
		side = dir:Cross(Vector3.new(1, 0, 0))
	end
	side = side.Unit
	Paper.rod(at(0.06) + side * d * 0.58, at(0.3) + side * d * 0.58, d * 0.16, color, parent, "PenClip")
end

-- Bastón de dulce: palo de rayas rojas y blancas con gancho arriba.
-- base = pie (en el suelo), yaw = hacia dónde mira el gancho (radianes)
function Paper.candyCane(base: Vector3, height: number, d: number, yaw: number, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "CandyCane"
	local red, white = Color3.fromRGB(225, 45, 55), Color3.fromRGB(252, 250, 245)
	local stripe = d * 1.1 -- largo de cada raya
	local hookR = height * 0.16
	local shaftTop = base + Vector3.new(0, height - hookR, 0)
	local n = math.max(2, math.floor((height - hookR) / stripe))
	local k = 0
	for s = 0, n - 1 do
		local a = base:Lerp(shaftTop, s / n)
		local b = base:Lerp(shaftTop, (s + 1) / n)
		Paper.rod(a, b, d, (s % 2 == 0) and red or white, model, "CaneStripe").CanCollide = false
		k += 1
	end
	-- Gancho: semicírculo hacia «yaw»
	local out = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local center = shaftTop + out * hookR
	local seg = 9
	local prev = shaftTop
	for s = 1, seg do
		local t = s / seg * math.pi
		local p = center - out * hookR * math.cos(t) + Vector3.new(0, hookR * math.sin(t), 0)
		Paper.rod(prev, p, d, ((k + s) % 2 == 0) and red or white, model, "CaneStripe").CanCollide = false
		Paper.ball(p, d, ((k + s) % 2 == 0) and red or white, model, "CaneJoint").CanCollide = false
		prev = p
	end
	-- Puntita del gancho, cayendo un poco
	Paper.rod(prev, prev - Vector3.new(0, hookR * 0.5, 0), d, ((k + seg + 1) % 2 == 0) and red or white, model, "CaneStripe").CanCollide = false
	model.Parent = parent
	return model
end

-- Adorno de papel colgado: hilo desde «hook» y la tarjeta (dibujo recortado)
-- debajo. image = "rbxassetid://..." (PNG con fondo transparente); sin imagen
-- se ve una tarjeta de papel con el emoji. size = alto de la tarjeta.
function Paper.ornament(hook: Vector3, drop: number, size: number, image: string, emoji: string, yaw: number, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Ornament"
	local cardCenter = hook - Vector3.new(0, drop + size / 2, 0)
	Paper.rod(hook, cardCenter + Vector3.new(0, size / 2 - size * 0.06, 0), 0.06, Color3.fromRGB(200, 40, 50), model, "Thread").CanCollide = false
	local card = Paper.part({
		Name = "Card", Size = Vector3.new(size, size, 0.05),
		CFrame = CFrame.new(cardCenter) * CFrame.Angles(0, yaw, 0),
		Color = Paper.COLORS.page, CanCollide = false, CastShadow = image == "", Parent = model,
	})
	if image ~= "" then
		card.Transparency = 1
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local decal = Instance.new("Decal")
			decal.Texture = image
			decal.Face = face
			decal.Parent = card
		end
	else
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(100, 100)
			gui.LightInfluence = 1
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.AutoLocalize = false
			label.Text = emoji
			label.Parent = gui
			gui.Parent = card
		end
	end
	model.Parent = parent
	return model
end

-- Goma de borrar (bloque + funda). cf = centro.
function Paper.eraser(cf: CFrame, sx: number, h: number, sz: number, color: Color3, parent: Instance)
	Paper.part({
		Name = "Eraser", Size = Vector3.new(sx, h, sz), CFrame = cf, Color = color,
		Material = Enum.Material.Rubber, Parent = parent,
	})
	Paper.part({
		Name = "EraserSleeve", Size = Vector3.new(sx * 0.45, h * 1.04, sz * 1.04), CFrame = cf * CFrame.new(sx * 0.3, 0, 0),
		Color = Paper.COLORS.white, Parent = parent,
	})
end

-- Libro cerrado tumbado (tapas de color, hojas blancas a la vista)
function Paper.book(cf: CFrame, sx: number, h: number, sz: number, color: Color3, parent: Instance)
	local c = 0.18
	Paper.part({ Name = "BookCover", Size = Vector3.new(sx, c, sz), CFrame = cf * CFrame.new(0, h / 2 - c / 2, 0), Color = color, Parent = parent })
	Paper.part({ Name = "BookCover", Size = Vector3.new(sx, c, sz), CFrame = cf * CFrame.new(0, -h / 2 + c / 2, 0), Color = color, Parent = parent })
	Paper.part({ Name = "BookSpine", Size = Vector3.new(c, h, sz), CFrame = cf * CFrame.new(-sx / 2 + c / 2, 0, 0), Color = Paper.shade(color, 0.12), Parent = parent })
	Paper.part({ Name = "BookPages", Size = Vector3.new(sx - c - 0.15, h - 2 * c, sz - 0.3), CFrame = cf * CFrame.new(-0.075 + c / 2, 0, 0), Color = Paper.COLORS.page, Parent = parent })
end

-- Pila de libros; devuelve la altura total
function Paper.bookStack(base: CFrame, count: number, size: number, rng: Random, parent: Instance): number
	local y = 0
	for _ = 1, count do
		local h = rng:NextNumber(0.9, 1.4) * size / 4
		local cf = base * CFrame.new(rng:NextNumber(-0.1, 0.1) * size, y + h / 2, rng:NextNumber(-0.1, 0.1) * size)
			* CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0)
		Paper.book(cf, size * rng:NextNumber(0.85, 1), h, size * 0.72, Paper.PAPERS[rng:NextInteger(1, #Paper.PAPERS)], parent)
		y += h
	end
	return y
end

-- Chincheta
function Paper.pushPin(pos: Vector3, color: Color3, parent: Instance, normal: Vector3?)
	local n = normal or UP
	Paper.rod(pos, pos + n * 0.5, 0.25, Paper.COLORS.metal, parent, "PinNeedle", Enum.Material.Metal)
	Paper.rod(pos + n * 0.5, pos + n * 1.1, 0.7, color, parent, "PinBody")
	Paper.rod(pos + n * 1.1, pos + n * 1.3, 1.2, color, parent, "PinHead")
end

-- Bola de papel arrugado
function Paper.crumple(pos: Vector3, d: number, color: Color3, parent: Instance): Part
	return Paper.ball(pos, d, color, parent, "PaperBall", Enum.Material.Foil)
end

-- Grulla de origami. cf: posición (patas) y rumbo (+X hacia delante). s = escala.
function Paper.crane(cf: CFrame, s: number, color: Color3, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Crane"
	local function P(x, y, z)
		return (cf * CFrame.new(x * s, y * s, z * s)).Position
	end
	local dark = Paper.shade(color, 0.12)
	Paper.tri(P(-1, 0.4, 0), P(1, 0.4, 0), P(0, 0, 0), dark, model) -- cuerpo
	Paper.tri(P(-0.6, 0.4, 0), P(0.6, 0.4, 0), P(-0.1, 1.5, -1.3), color, model) -- ala
	Paper.tri(P(-0.6, 0.4, 0), P(0.6, 0.4, 0), P(-0.1, 1.5, 1.3), Paper.light(color, 0.15), model) -- ala
	Paper.tri(P(0.5, 0.4, 0), P(0.9, 0.4, 0), P(1.6, 1.5, 0), dark, model) -- cuello
	Paper.tri(P(1.6, 1.5, 0), P(1.45, 1.35, 0), P(2, 1.2, 0), dark, model) -- cabeza
	Paper.tri(P(-0.5, 0.4, 0), P(-0.9, 0.4, 0), P(-1.7, 1.4, 0), dark, model) -- cola
	model.Parent = parent
	return model
end

-- Avión de papel (apunta hacia +X)
function Paper.plane(cf: CFrame, s: number, color: Color3, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "PaperPlane"
	local function P(x, y, z)
		return (cf * CFrame.new(x * s, y * s, z * s)).Position
	end
	Paper.tri(P(1.6, 0, 0), P(-1.6, 0, 0), P(-1.6, 0.25, -1.1), color, model)
	Paper.tri(P(1.6, 0, 0), P(-1.6, 0, 0), P(-1.6, 0.25, 1.1), Paper.light(color, 0.2), model)
	Paper.tri(P(1.6, 0, 0), P(-1.6, 0, 0), P(-1.6, -0.5, 0), Paper.shade(color, 0.12), model)
	model.Parent = parent
	return model
end

-- Barquito de papel (flota sobre «cf»)
function Paper.boat(cf: CFrame, s: number, color: Color3, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "PaperBoat"
	local function P(x, y, z)
		return (cf * CFrame.new(x * s, y * s, z * s)).Position
	end
	for _, side in ipairs({ -1, 1 }) do
		local col = side < 0 and color or Paper.shade(color, 0.12)
		Paper.tri(P(-1.6, 0.7, side * 0.5), P(1.6, 0.7, side * 0.5), P(0.8, 0, 0), col, model)
		Paper.tri(P(-1.6, 0.7, side * 0.5), P(0.8, 0, 0), P(-0.8, 0, 0), col, model)
	end
	Paper.tri(P(-0.9, 0.7, 0), P(0.9, 0.7, 0), P(0, 2, 0), Paper.light(color, 0.3), model)
	model.Parent = parent
	return model
end

-- Flor de papel: tallo + dos cuadrados cruzados (estrella de 8 puntas) + centro
function Paper.flower(pos: Vector3, h: number, color: Color3, parent: Instance)
	Paper.part({
		Name = "Stem", Size = Vector3.new(0.18, h, 0.18), Position = pos + Vector3.new(0, h / 2, 0),
		Color = Color3.fromRGB(110, 190, 100), CanCollide = false, CastShadow = false, Parent = parent,
	})
	for k = 0, 1 do
		Paper.part({
			Name = "Petals", Size = Vector3.new(1.1, 0.08, 1.1),
			CFrame = CFrame.new(pos + Vector3.new(0, h + k * 0.03, 0)) * CFrame.Angles(0, math.rad(k * 45), 0),
			Color = k == 0 and color or Paper.light(color, 0.25), CanCollide = false, CastShadow = false, Parent = parent,
		})
	end
	Paper.ball(pos + Vector3.new(0, h + 0.08, 0), 0.4, Color3.fromRGB(255, 220, 90), parent, "FlowerCenter").CanCollide = false
end

return Paper
