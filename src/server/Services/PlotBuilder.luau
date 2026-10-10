-- PlotBuilder: turns a TileGen layout into parts, following the style guide ("Shape language", "Technical rules").
--
-- One Part per piece carries the attributes the rest of the game reads (Solid, TileType, Tier, Protected, GiftSpot).
-- Around it, welded and non-colliding for decoration or colliding for floor:
--   * Pads, the hub and arms: a dark body, a lighter 45 degree chamfer trim, and a coloured top inset that carries the
--     tile type. Pads and the hub get four chamfers (6 parts with the body and inset); arms get the two long edges.
--   * Ramps and beams are tilted slabs; steps are solid treads in one tone; rails add two side rails.
--   * Launchers (bounce / lift) are flat discs sitting on a tile, with a chevron pointing at the tile they launch you to.
--   * Pads and the hub stand on a rough, stepped taper going down into the void.
--   * A spire gets a stone core column up the middle of its tiers, welded to its base tier; its upper tiers have no
--     pillar, a bracket from the core holds each one.
-- It also owns where a gift sits on a built tile (GiftSpot), since it writes the surface attributes that answer it.
-- Everything that can fall is welded to its piece, so it falls together and is destroyed with it (TileCrumble.Drop).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local PartUtil = require(script.Parent.PartUtil)

local PlotBuilder = {}

local Palette = VisualStyle.Palette
local THICK = Config.TileGen.Thickness
local CHAMFER = Config.TileGen.Chamfer
local PILLAR_WIDTHS = { 0.6, 0.45, 0.3, 0.16 } -- shares of the pad width, top to bottom: tapers to a rough point
local PILLAR_TWIST = math.rad(17) -- each segment is turned a little, so the pillar looks hand-cut
local DISC_HEIGHT = 0.6
local CHEVRON_ARM = 3.2 -- each bar of a launcher's chevron (light on the pad, so the direction reads at a distance)
local CHEVRON_WIDTH = 0.9
local CHEVRON_HEIGHT = 0.3
local RAIL_HEIGHT = 1
local RAIL_WIDTH = 0.4
local EMBLEM_RING_WIDTH = 0.5
local EMBLEM_RING_TONE = 0.6 -- how far the hub ring is blended toward Stone Shadow

local function material(name: string): Enum.Material
	return VisualStyle.Materials[name]
end

local newPart, attach = PartUtil.New, PartUtil.Attach

-- A part that is part of the walkable surface reports its tile type to the movement controller (ice, etc.).
local function floor(host: Part, part: Part, tileType: string)
	part:SetAttribute("TileType", tileType)
	attach(host, part, true)
end

-- ===== Frame of a piece: where "along", "across" and "up" point, so slopes and flat pieces share one code path =====

type Frame = { Middle: Vector3, Along: Vector3, Up: Vector3, Across: Vector3, Length: number, Width: number }

local function frameOf(piece): Frame
	local rise = piece.TopB - piece.TopA
	local length = if piece.Axis == "X" then piece.SizeX else piece.SizeZ
	local width = if piece.Axis == "X" then piece.SizeZ else piece.SizeX
	local hyp = math.sqrt(length * length + rise * rise)
	local cos, sin = length / hyp, rise / hyp
	local middle = Vector3.new(piece.X, (piece.TopA + piece.TopB) / 2, piece.Z)
	if piece.Axis == "X" then
		return {
			Middle = middle,
			Along = Vector3.new(piece.Sign * cos, sin, 0),
			Up = Vector3.new(-piece.Sign * sin, cos, 0),
			Across = Vector3.new(0, 0, 1),
			Length = hyp,
			Width = width,
		}
	end
	return {
		Middle = middle,
		Along = Vector3.new(0, sin, piece.Sign * cos),
		Up = Vector3.new(0, cos, -piece.Sign * sin),
		Across = Vector3.new(piece.Sign, 0, 0),
		Length = hyp,
		Width = width,
	}
end

type Box = { Length: number, Height: number, Width: number, Along: number, Up: number, Across: number }

-- A box placed in a piece's frame. Offsets are measured from the middle of the TOP surface; Up is the box's top edge.
local function boxInFrame(
	piece,
	frame: Frame,
	origin: CFrame,
	name: string,
	box: Box,
	color: Color3,
	mat: Enum.Material,
	parent: Instance
): Part
	local centre = frame.Middle + frame.Along * box.Along + frame.Up * (box.Up - box.Height / 2) + frame.Across * box.Across
	if piece.Axis == "X" then
		return newPart(
			name,
			Vector3.new(box.Length, box.Height, box.Width),
			origin * CFrame.fromMatrix(centre, frame.Along, frame.Up),
			color,
			mat,
			parent
		)
	end
	return newPart(
		name,
		Vector3.new(box.Width, box.Height, box.Length),
		origin * CFrame.fromMatrix(centre, frame.Across, frame.Up, frame.Along),
		color,
		mat,
		parent
	)
end

-- ===== Flat pieces: body + chamfer trim + coloured inset =====

-- Wedges rise toward +Z, so each chamfer is turned to face its high side toward the middle of the tile.
local function chamfers(piece, origin: CFrame, host: Part, look, longEdgesOnly: boolean)
	local top = piece.TopA
	local halfX, halfZ = piece.SizeX / 2, piece.SizeZ / 2
	local mat = material(look.TrimMaterial)
	local function wedge(name: string, length: number, x: number, z: number, yaw: number)
		local part = Instance.new("WedgePart")
		part.Name = name
		part.Size = Vector3.new(length, CHAMFER, CHAMFER)
		part.CFrame = origin * CFrame.new(piece.X + x, top - CHAMFER / 2, piece.Z + z) * CFrame.Angles(0, yaw, 0)
		part.Anchored = true
		part.Color = look.Trim
		PartUtil.SetMaterial(part, mat)
		floor(host, part, host:GetAttribute("TileType"))
	end
	local alongX = piece.Axis == "X"
	local northSouth = not longEdgesOnly or alongX -- the +/-Z edges are the long ones when the piece runs along X
	local eastWest = not longEdgesOnly or not alongX
	if northSouth then
		wedge("ChamferSouth", piece.SizeX, 0, halfZ - CHAMFER / 2, math.pi)
		wedge("ChamferNorth", piece.SizeX, 0, -halfZ + CHAMFER / 2, 0)
	end
	if eastWest then
		local length = piece.SizeZ - (if northSouth then 2 * CHAMFER else 0)
		wedge("ChamferEast", length, halfX - CHAMFER / 2, 0, -math.pi / 2)
		wedge("ChamferWest", length, -halfX + CHAMFER / 2, 0, math.pi / 2)
	end
end

local function buildFlat(piece, origin: CFrame, parent: Instance): Part
	local look = if piece.Kind == "Hub" then VisualStyle.HubLook else VisualStyle.TileLook[piece.Type] or VisualStyle.TileLook.Plain
	local top = piece.TopA
	local body = newPart(
		"Tile_" .. piece.Key,
		Vector3.new(piece.SizeX, THICK - CHAMFER, piece.SizeZ),
		origin * CFrame.new(piece.X, top - CHAMFER - (THICK - CHAMFER) / 2, piece.Z),
		VisualStyle.TileBody,
		VisualStyle.Materials.Stone,
		parent
	)
	body:SetAttribute("TileType", piece.Type)
	local inset = newPart(
		"Inset",
		Vector3.new(piece.SizeX - 2 * CHAMFER, CHAMFER, piece.SizeZ - 2 * CHAMFER),
		origin * CFrame.new(piece.X, top - CHAMFER / 2, piece.Z),
		look.Inset,
		material(look.InsetMaterial),
		parent
	)
	inset.Transparency = look.InsetTransparency or 0
	floor(body, inset, piece.Type)
	chamfers(piece, origin, body, look, piece.Kind == "Arm" or piece.Kind == "Bridge")
	return body
end

-- ===== Launchers: a flat disc with an inner pad, sitting on the tile =====

local function buildLauncher(piece, origin: CFrame, parent: Instance): Part
	local look = VisualStyle.TileLook[piece.Type]
	local onItsSide = CFrame.Angles(0, 0, math.pi / 2) -- cylinders stand on their end by default
	local function disc(name: string, diameter: number, y: number, color: Color3, mat: Enum.Material): Part
		local part = newPart(
			name,
			Vector3.new(DISC_HEIGHT, diameter, diameter),
			origin * CFrame.new(piece.X, y, piece.Z) * onItsSide,
			color,
			mat,
			parent
		)
		part.Shape = Enum.PartType.Cylinder
		return part
	end
	local top = piece.TopA
	local ring = disc("Tile_" .. piece.Key, piece.SizeX, top - DISC_HEIGHT / 2, look.Trim, material(look.TrimMaterial))
	ring:SetAttribute("TileType", piece.Type)
	floor(ring, disc("Pad", piece.SizeX * 0.66, top - DISC_HEIGHT / 2 + 0.05, look.Inset, material(look.InsetMaterial)), piece.Type)
	-- A chevron on the pad pointing along (Axis, Sign): the way to the tile this launcher reaches.
	local aim = if piece.Axis == "X" then Vector3.new(piece.Sign, 0, 0) else Vector3.new(0, 0, piece.Sign)
	local tip = Vector3.new(piece.X, top + 0.05 + CHEVRON_HEIGHT / 2, piece.Z) + aim * (piece.SizeX * 0.2)
	local facing = CFrame.new(tip) * CFrame.Angles(0, math.atan2(-aim.X, -aim.Z), 0) -- -Z points along aim
	for _, side in { -1, 1 } do
		local bar = newPart(
			"Chevron",
			Vector3.new(CHEVRON_WIDTH, CHEVRON_HEIGHT, CHEVRON_ARM),
			origin * facing * CFrame.Angles(0, side * math.rad(45), 0) * CFrame.new(0, 0, CHEVRON_ARM / 2),
			Palette.Text,
			VisualStyle.Materials.Painted,
			parent
		)
		bar.CastShadow = false
		attach(ring, bar, false)
	end
	return ring
end

-- ===== Slopes: tilted slabs, stairs, rails =====

local function buildSlope(piece, origin: CFrame, parent: Instance): Part
	local look = VisualStyle.TileLook[piece.Type] or VisualStyle.TileLook.Plain
	local frame = frameOf(piece)
	local body = boxInFrame(
		piece,
		frame,
		origin,
		"Tile_" .. piece.Key,
		{ Length = frame.Length, Height = THICK - CHAMFER, Width = frame.Width, Along = 0, Up = -CHAMFER, Across = 0 },
		VisualStyle.TileBody,
		VisualStyle.Materials.Stone,
		parent
	)
	body:SetAttribute("TileType", piece.Type)
	local inset = boxInFrame(
		piece,
		frame,
		origin,
		"Inset",
		{ Length = frame.Length, Height = CHAMFER, Width = frame.Width - 2 * CHAMFER, Along = 0, Up = 0, Across = 0 },
		look.Inset,
		material(look.InsetMaterial),
		parent
	)
	inset.Transparency = look.InsetTransparency or 0
	floor(body, inset, piece.Type)
	if piece.Style == "Rail" then
		for _, side in { -1, 1 } do
			local rail = boxInFrame(piece, frame, origin, "Rail", {
				Length = frame.Length,
				Height = RAIL_HEIGHT,
				Width = RAIL_WIDTH,
				Along = 0,
				Up = RAIL_HEIGHT,
				Across = side * (frame.Width / 2 - RAIL_WIDTH / 2),
			}, Palette.StoneLight, VisualStyle.Materials.Stone, parent)
			attach(body, rail, false)
		end
	end
	return body
end

-- A staircase: solid treads, each at most StepRiser above the last. The first tread is the piece's Part.
local function buildSteps(piece, origin: CFrame, parent: Instance): Part
	local rise = piece.TopB - piece.TopA
	local steps = math.max(1, math.ceil(math.abs(rise) / Config.TileGen.StepRiser))
	local length = if piece.Axis == "X" then piece.SizeX else piece.SizeZ
	local width = if piece.Axis == "X" then piece.SizeZ else piece.SizeX
	local tread = length / steps
	local base = math.min(piece.TopA, piece.TopB) - THICK -- treads are solid columns from here up
	local first
	for i = 1, steps do
		local top = piece.TopA + rise * i / steps
		local along = piece.Sign * (-length / 2 + (i - 0.5) * tread)
		local x = piece.X + (if piece.Axis == "X" then along else 0)
		local z = piece.Z + (if piece.Axis == "Z" then along else 0)
		local height = top - base
		local size = if piece.Axis == "X" then Vector3.new(tread, height, width) else Vector3.new(width, height, tread)
		local part = newPart(
			if i == 1 then "Tile_" .. piece.Key else "Step",
			size,
			origin * CFrame.new(x, base + height / 2, z),
			Palette.StoneBase, -- one tone: the treads read from their edges, not from stripes
			VisualStyle.Materials.Stone,
			parent
		)
		if first then
			floor(first, part, piece.Type)
		else
			first = part
			part:SetAttribute("TileType", piece.Type)
		end
	end
	return first
end

-- ===== Pillar and hub emblem =====

-- A rough pillar going down into the void: three blocks, each narrower and turned a little more than the one above.
local function buildPillar(piece, host: Part, origin: CFrame)
	local base = math.min(piece.SizeX, piece.SizeZ)
	local segment = Config.TileGen.PillarDepth / #PILLAR_WIDTHS
	local top = piece.TopA - THICK
	for i, share in PILLAR_WIDTHS do
		local width = base * share
		local part = newPart(
			"Pillar",
			Vector3.new(width, segment, width),
			origin * CFrame.new(piece.X, top - segment * (i - 0.5), piece.Z) * CFrame.Angles(0, PILLAR_TWIST * i, 0),
			if i == 1 then Palette.StoneBase else Palette.StoneShadow,
			VisualStyle.Materials.Stone,
			host
		)
		attach(host, part, false)
	end
end

-- The hub is larger and raised, with an emblem: a teal inlay ring around a stone diamond with a small ember core, the one warm
-- element (rewards, not the hub, must be the brightest thing on screen).
-- Anchored: the hub never falls, so nothing here needs welding.
local function buildHubEmblem(piece, host: Part, origin: CFrame)
	local inlay = 0.2
	local edge = piece.SizeX / 2 - 2.5
	local function mark(name: string, size: Vector3, x: number, z: number, color: Color3, mat: Enum.Material, yaw: number?)
		local part = newPart(
			name,
			size,
			origin * CFrame.new(piece.X + x, piece.TopA + size.Y / 2, piece.Z + z) * CFrame.Angles(0, yaw or 0, 0),
			color,
			mat,
			host
		)
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	end
	-- Toned toward stone so the ring reads as an inlay under the bright scene light, not as a glow.
	local teal, paint = Palette.FrostTeal:Lerp(Palette.StoneShadow, EMBLEM_RING_TONE), VisualStyle.Materials.Painted
	mark("EmblemNorth", Vector3.new(edge * 2, inlay, EMBLEM_RING_WIDTH), 0, -edge, teal, paint)
	mark("EmblemSouth", Vector3.new(edge * 2, inlay, EMBLEM_RING_WIDTH), 0, edge, teal, paint)
	mark("EmblemEast", Vector3.new(EMBLEM_RING_WIDTH, inlay, edge * 2), edge, 0, teal, paint)
	mark("EmblemWest", Vector3.new(EMBLEM_RING_WIDTH, inlay, edge * 2), -edge, 0, teal, paint)
	mark("EmblemDiamond", Vector3.new(6, inlay, 6), 0, 0, Palette.StoneLight, VisualStyle.Materials.Metal, math.rad(45))
	mark("EmblemCore", Vector3.new(2, 0.3, 2), 0, 0, Palette.EmberCore, VisualStyle.Materials.Emissive, math.rad(45)) -- the one glowing element
end

-- A spire's core: a stone column from below its base tier to above its top tier, with a wider cap, so the tiers read as
-- one tower. Decoration only (no collision), welded to the base tier so it falls with it.
local function buildSpireCore(spire, base: Part, origin: CFrame, parent: Instance)
	local cfg = Config.TileGen
	local top = spire.Top + cfg.SpireCapRise
	local bottom = (base:GetAttribute("SurfaceY") :: number) - origin.Position.Y - THICK - cfg.PillarDepth / #PILLAR_WIDTHS
	local core = newPart(
		"SpireCore",
		Vector3.new(cfg.SpireCoreWidth, top - bottom, cfg.SpireCoreWidth),
		origin * CFrame.new(spire.X, (top + bottom) / 2, spire.Z),
		Palette.StoneLight, -- lighter than the pillars, so the core reads as the tower's spine against the void
		VisualStyle.Materials.Stone,
		parent
	)
	attach(base, core, false)
	-- The cap: a wider slab crowning the column above the top tier, so the tower has a clear top.
	local cap = newPart(
		"SpireCap",
		Vector3.new(cfg.SpireCapWidth, cfg.SpireCapHeight, cfg.SpireCapWidth),
		origin * CFrame.new(spire.X, top + cfg.SpireCapHeight / 2, spire.Z),
		Palette.StoneBase,
		VisualStyle.Materials.Stone,
		parent
	)
	attach(base, cap, false)
end

-- An upper spire tier has no pillar of its own: a stone bracket runs from the core's face to under the tier's centre,
-- so the tier reads as held by the tower. Decoration only, welded to its tier so it falls with it.
local function buildSpireBracket(spire, tier, host: Part, origin: CFrame)
	local cfg = Config.TileGen
	local dx, dz = tier.X - spire.X, tier.Z - spire.Z
	local alongX = math.abs(dx) >= math.abs(dz)
	local reach = math.abs(if alongX then dx else dz)
	local length = reach - cfg.SpireCoreWidth / 2
	local width = math.min(tier.SizeX, tier.SizeZ) * cfg.SpireBracketWidth
	local centre = cfg.SpireCoreWidth / 2 + length / 2
	local x = spire.X + (if alongX then math.sign(dx) * centre else 0)
	local z = spire.Z + (if alongX then 0 else math.sign(dz) * centre)
	local bracket = newPart(
		"SpireBracket",
		if alongX then Vector3.new(length, cfg.SpireBracketHeight, width) else Vector3.new(width, cfg.SpireBracketHeight, length),
		origin * CFrame.new(x, tier.TopA - THICK - cfg.SpireBracketHeight / 2, z),
		Palette.StoneShadow,
		VisualStyle.Materials.Stone,
		host
	)
	attach(host, bracket, false)
end

-- ===== Entry point =====

local function buildPiece(piece, origin: CFrame, parent: Instance): Part
	local part
	if piece.Kind == "Launcher" then
		part = buildLauncher(piece, origin, parent)
	elseif piece.TopA == piece.TopB then
		part = buildFlat(piece, origin, parent)
	elseif piece.Style == "Steps" then
		part = buildSteps(piece, origin, parent)
	else
		part = buildSlope(piece, origin, parent)
	end
	part:SetAttribute("Solid", true)
	part:SetAttribute("TileType", piece.Type)
	part:SetAttribute("Tier", piece.Tier)
	-- World height of the walkable surface at the piece's centre, and how it changes per stud along X and Z (slopes).
	local rise, length = piece.TopB - piece.TopA, if piece.Axis == "X" then piece.SizeX else piece.SizeZ
	local slope = if piece.Kind == "Launcher" then 0 else rise / length * piece.Sign
	part:SetAttribute("SurfaceY", origin.Position.Y + (piece.TopA + piece.TopB) / 2)
	part:SetAttribute("SlopeX", if piece.Axis == "X" then slope else 0)
	part:SetAttribute("SlopeZ", if piece.Axis == "Z" then slope else 0)
	part:SetAttribute("PieceKind", piece.Kind)
	part:SetAttribute("GiftSpot", piece.Gifts)
	part:SetAttribute("Protected", piece.Kind == "Hub") -- the hub never falls, and no enemy or altar goes on it
	if piece.Kind == "Hub" or (piece.Kind == "Pad" and piece.Group == piece.Island) then -- upper spire tiers hang off the core
		buildPillar(piece, part, origin)
	end
	if piece.Kind == "Hub" then
		buildHubEmblem(piece, part, origin)
	end
	return part
end

-- Where a gift sits on a built tile: `u` and `v` (each -0.5..0.5) spread it across the tile, kept
-- Config.Props.Gift.EdgeMargin in from the edges, hovering Config.Props.Gift.Lift above the surface (slopes included).
function PlotBuilder.GiftSpot(tile: BasePart, u: number, v: number): Vector3
	local cfg = Config.Props.Gift
	local dx = u * math.max(0, tile.Size.X - cfg.EdgeMargin)
	local dz = v * math.max(0, tile.Size.Z - cfg.EdgeMargin)
	local surface = (tile:GetAttribute("SurfaceY") :: number)
		+ ((tile:GetAttribute("SlopeX") :: number?) or 0) * dx
		+ ((tile:GetAttribute("SlopeZ") :: number?) or 0) * dz
	return Vector3.new(tile.Position.X + dx, surface + cfg.Lift, tile.Position.Z + dz)
end

-- Builds every piece of `plot` under `model`, positioned from `origin` (the hub's centre column). Returns key -> Part.
function PlotBuilder.Build(plot, model: Model, origin: CFrame): { [string]: Part }
	local parts = {}
	for _, piece in plot.Pieces do
		parts[piece.Key] = buildPiece(piece, origin, model)
	end
	local groupOf = {}
	for _, piece in plot.Pieces do
		groupOf[piece.Key] = piece.Group
	end
	for _, spire in plot.Spires or {} do
		buildSpireCore(spire, parts[spire.Base], origin, model)
		for _, piece in plot.Pieces do
			if piece.Kind == "Pad" and piece.Group == groupOf[spire.Base] and piece.Group ~= piece.Island then
				buildSpireBracket(spire, piece, parts[piece.Key], origin)
			end
		end
	end
	return parts
end

return PlotBuilder
