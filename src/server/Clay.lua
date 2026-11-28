--[[
	CLAY — piezas con estilo "claymorphism" para el mapa:
	formas redondeadas e infladas (bolas, cápsulas, losas con esquinas
	redondas), material mate (SmoothPlastic) y colores vivos tipo plastilina.
	Las sombras suaves las pone la iluminación (Lobby.setupLighting + Future).

	Todo se construye con Parts normales, sin modelos ni texturas externas.
]]
local Clay = {}

Clay.MATERIAL = Enum.Material.SmoothPlastic

-- Paleta principal (colores vivos y suaves, nada de negro puro)
Clay.COLORS = {
	grass = Color3.fromRGB(126, 217, 108),
	soil = Color3.fromRGB(226, 168, 116),
	path = Color3.fromRGB(255, 238, 205),
	pathAlt = Color3.fromRGB(255, 214, 172),
	plaza = Color3.fromRGB(255, 208, 198),
	plazaLip = Color3.fromRGB(250, 160, 165),
	sand = Color3.fromRGB(255, 228, 165),
	water = Color3.fromRGB(110, 205, 255),
	trunk = Color3.fromRGB(210, 145, 95),
	cream = Color3.fromRGB(255, 250, 238),
	white = Color3.fromRGB(255, 255, 255),
	ink = Color3.fromRGB(80, 70, 130), -- "oscuro" suave para patas y bases
	fence = Color3.fromRGB(255, 236, 242),
	bulb = Color3.fromRGB(255, 236, 150),
}

-- Copas de árbol y arbustos (sobre todo verdes, algún árbol en flor)
Clay.LEAVES = {
	Color3.fromRGB(120, 220, 110),
	Color3.fromRGB(90, 205, 125),
	Color3.fromRGB(155, 230, 100),
	Color3.fromRGB(75, 195, 150),
	Color3.fromRGB(120, 220, 110),
	Color3.fromRGB(255, 170, 205), -- en flor
	Color3.fromRGB(255, 196, 115), -- otoño
}

-- Colores "caramelo" para flores, cojines, farolas, bayas…
Clay.CANDY = {
	Color3.fromRGB(255, 120, 170),
	Color3.fromRGB(255, 215, 90),
	Color3.fromRGB(185, 140, 255),
	Color3.fromRGB(255, 160, 90),
	Color3.fromRGB(110, 190, 255),
	Color3.fromRGB(110, 225, 180),
	Color3.fromRGB(255, 110, 115),
}

local UP = Vector3.new(0, 1, 0)

function Clay.part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Clay.MATERIAL
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(p :: any)[k] = v
	end
	return p
end

function Clay.ball(pos: Vector3, d: number, color: Color3, parent: Instance, name: string?): Part
	return Clay.part({
		Name = name or "Ball", Shape = Enum.PartType.Ball, Size = Vector3.new(d, d, d),
		Position = pos, Color = color, Parent = parent,
	})
end

-- Cilindro de eje vertical; center = punto medio
function Clay.disc(center: Vector3, height: number, d: number, color: Color3, parent: Instance, name: string?): Part
	return Clay.part({
		Name = name or "Disc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, d, d),
		CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Parent = parent,
	})
end

-- Disco con la cara de arriba a la altura «top»
function Clay.discTop(center: Vector3, top: number, height: number, d: number, color: Color3, parent: Instance, name: string?): Part
	return Clay.disc(Vector3.new(center.X, top - height / 2, center.Z), height, d, color, parent, name)
end

-- Cápsula (cilindro con bolas en los extremos) de a a b
function Clay.capsule(a: Vector3, b: Vector3, d: number, color: Color3, parent: Instance, name: string?): Part
	local len = (b - a).Magnitude
	local cyl
	if len > 0.01 then
		local mid = (a + b) / 2
		local look = if math.abs((b - a).Unit:Dot(UP)) > 0.999 then CFrame.lookAt(mid, b, Vector3.new(1, 0, 0)) else CFrame.lookAt(mid, b)
		cyl = Clay.part({
			Name = name or "Capsule", Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, d, d),
			CFrame = look * CFrame.Angles(0, math.rad(90), 0), Color = color, Parent = parent,
		})
	end
	Clay.ball(a, d, color, parent, (name or "Capsule") .. "End")
	Clay.ball(b, d, color, parent, (name or "Capsule") .. "End")
	return cyl or Clay.ball((a + b) / 2, d, color, parent, name)
end

-- Poste vertical redondeado desde «base» con altura total «height»
function Clay.post(base: Vector3, height: number, d: number, color: Color3, parent: Instance, name: string?): Part
	local r = d / 2
	return Clay.capsule(base + UP * r, base + UP * math.max(r, height - r), d, color, parent, name)
end

-- Losa horizontal con esquinas redondeadas (radio r). cf = centro.
-- Devuelve la pieza que ocupa todo el ancho (útil como "Top" de una mesa).
function Clay.slab(cf: CFrame, sx: number, h: number, sz: number, r: number, color: Color3, parent: Instance, name: string?): Part
	r = math.clamp(r, 0.05, math.min(sx, sz) / 2 - 0.02)
	local main = Clay.part({
		Name = name or "Slab", Size = Vector3.new(sx, h, sz - 2 * r), CFrame = cf, Color = color, Parent = parent,
	})
	Clay.part({ Name = (name or "Slab") .. "Part", Size = Vector3.new(sx - 2 * r, h, sz), CFrame = cf, Color = color, Parent = parent })
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			Clay.disc((cf * CFrame.new(x * (sx / 2 - r), 0, z * (sz / 2 - r))).Position, h, 2 * r, color, parent, (name or "Slab") .. "Corner")
		end
	end
	return main
end

-- Losa con la cara de arriba a la altura «top» (cf da posición X/Z y giro)
function Clay.slabTop(cf: CFrame, top: number, h: number, sx: number, sz: number, r: number, color: Color3, parent: Instance, name: string?): Part
	local p = cf.Position
	return Clay.slab(CFrame.new(p.X, top - h / 2, p.Z) * cf.Rotation, sx, h, sz, r, color, parent, name)
end

-- Camino en forma de píldora de a a b (cara de arriba a la altura «top»)
function Clay.pathPill(a: Vector3, b: Vector3, width: number, top: number, color: Color3, parent: Instance, name: string?): Part
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	return Clay.slabTop(cf, top, 1, width, (b - a).Magnitude + width, width / 2, color, parent, name or "Path")
end

-- Placa vertical con esquinas redondeadas que mira hacia cf.LookVector.
-- La pieza devuelta mide exactamente w × h por delante: ahí va el SurfaceGui
-- (cara Front hacia cf.LookVector, cara Back hacia atrás).
function Clay.plaque(cf: CFrame, w: number, h: number, t: number, r: number, color: Color3, parent: Instance, name: string?): Part
	local face = Clay.part({ Name = name or "Plaque", Size = Vector3.new(w, h, t + 0.1), CFrame = cf, Color = color, Parent = parent })
	Clay.part({ Name = "PlaqueSide", Size = Vector3.new(w + 2 * r, h, t), CFrame = cf, Color = color, Parent = parent })
	Clay.part({ Name = "PlaqueSide", Size = Vector3.new(w, h + 2 * r, t), CFrame = cf, Color = color, Parent = parent })
	for _, x in ipairs({ -1, 1 }) do
		for _, y in ipairs({ -1, 1 }) do
			Clay.part({
				Name = "PlaqueCorner", Shape = Enum.PartType.Cylinder, Size = Vector3.new(t, 2 * r, 2 * r),
				CFrame = cf * CFrame.new(x * w / 2, y * h / 2, 0) * CFrame.Angles(0, math.rad(90), 0),
				Color = color, Parent = parent,
			})
		end
	end
	return face
end

-- Color más claro (mezcla con blanco)
function Clay.light(c: Color3, k: number?): Color3
	return c:Lerp(Color3.new(1, 1, 1), k or 0.4)
end

-- Color un poco más oscuro y saturado (para bordes / "labios" de las losas)
function Clay.deep(c: Color3, k: number?): Color3
	local h, s, v = c:ToHSV()
	local amount: number = k or 0.15
	return Color3.fromHSV(h, math.min(1, s + amount), math.max(0, v - amount * 0.8))
end

return Clay
