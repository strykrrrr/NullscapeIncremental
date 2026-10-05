-- PlotBuilder: turns a TileGen layout into parts. One Part per piece (that Part carries the attributes the rest of the
-- game reads: Solid, TileType, Tier, Protected, GiftSpot), plus decoration parented to it (stair treads, the tapered
-- pillar under each pad, the hub emblem). Decoration under a piece that can fall is welded to it, so it falls with it
-- and is destroyed with it (TileCrumble.Drop destroys the piece, and its children go too).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)

local PlotBuilder = {}

local THICK = Config.TileGen.Thickness
local PILLAR_SEGMENTS = { 0.4, 0.3, 0.22 } -- widths as a share of the pad, from the top: a chunky stepped taper

local function newSlab(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = VisualStyle.Materials.Stone
	part.Parent = parent
	return part
end

-- Decoration that must fall with its piece: unanchored, welded to it, and out of the way of movement checks.
local function attachDecor(host: Part, decor: Part)
	decor.Anchored = false
	decor.CanCollide = false
	decor.CanQuery = false
	decor.CanTouch = false
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = host, decor
	weld.Parent = decor
	decor.Parent = host
end

-- The tilted slab for a sloped piece (ramp arm, beam or rail with different end heights).
local function slopedCFrame(piece, origin: CFrame): (CFrame, Vector3)
	local rise = piece.TopB - piece.TopA
	local length = if piece.Axis == "X" then piece.SizeX else piece.SizeZ
	local width = if piece.Axis == "X" then piece.SizeZ else piece.SizeX
	local hyp = math.sqrt(length * length + rise * rise)
	local cos, sin = length / hyp, rise / hyp
	local middle = Vector3.new(piece.X, (piece.TopA + piece.TopB) / 2, piece.Z)
	if piece.Axis == "X" then
		local along = Vector3.new(piece.Sign * cos, sin, 0)
		local up = Vector3.new(-piece.Sign * sin, cos, 0)
		return origin * CFrame.fromMatrix(middle - up * (THICK / 2), along, up), Vector3.new(hyp, THICK, width)
	end
	local along = Vector3.new(0, sin, piece.Sign * cos)
	local up = Vector3.new(0, cos, -piece.Sign * sin)
	return origin * CFrame.fromMatrix(middle - up * (THICK / 2), Vector3.new(piece.Sign, 0, 0), up, along), Vector3.new(width, THICK, hyp)
end

-- A staircase: solid treads, each at most StepRiser above the last. The first tread is the piece's Part.
local function buildSteps(piece, origin: CFrame, color: Color3, parent: Instance): Part
	local rise = piece.TopB - piece.TopA
	local steps = math.max(1, math.ceil(math.abs(rise) / Config.TileGen.StepRiser))
	local length = if piece.Axis == "X" then piece.SizeX else piece.SizeZ
	local width = if piece.Axis == "X" then piece.SizeZ else piece.SizeX
	local tread = length / steps
	local floor = math.min(piece.TopA, piece.TopB) - THICK -- treads are solid columns from here up
	local first
	for i = 1, steps do
		local top = piece.TopA + rise * i / steps
		local along = piece.Sign * (-length / 2 + (i - 0.5) * tread)
		local x = piece.X + (if piece.Axis == "X" then along else 0)
		local z = piece.Z + (if piece.Axis == "Z" then along else 0)
		local height = top - floor
		local size = if piece.Axis == "X" then Vector3.new(tread, height, width) else Vector3.new(width, height, tread)
		local cframe = origin * CFrame.new(x, floor + height / 2, z)
		if i == 1 then
			first = newSlab("Tile_" .. piece.Key, size, cframe, color, parent)
		else
			local step = newSlab("Step", size, cframe, color, first)
			attachDecor(first, step)
			step.CanCollide = true -- treads are floor
			step.CanQuery = true
		end
	end
	return first
end

-- A rough pillar going down into the void: three blocks, each narrower than the one above.
local function buildPillar(piece, host: Part, origin: CFrame)
	local base = math.min(piece.SizeX, piece.SizeZ)
	local segment = Config.TileGen.PillarDepth / #PILLAR_SEGMENTS
	local top = piece.TopA - THICK
	for i, share in PILLAR_SEGMENTS do
		local width = base * share
		local part = Instance.new("Part")
		part.Name = "Pillar"
		part.Size = Vector3.new(width, segment, width)
		part.CFrame = origin * CFrame.new(piece.X, top - segment * (i - 0.5), piece.Z)
		part.Color = if i == 1 then VisualStyle.Palette.StoneBase else VisualStyle.Palette.StoneShadow
		part.Material = VisualStyle.Materials.Stone
		attachDecor(host, part)
	end
end

-- The hub is a raised square with an emblem: a teal border inlay and a gold diamond. Anchored: the hub never falls.
local function buildHubEmblem(piece, host: Part, origin: CFrame)
	local inlay = 0.2
	local y = piece.TopA + inlay / 2
	local edge = piece.SizeX / 2 - 2
	local function mark(name: string, size: Vector3, offset: Vector3, color: Color3, yaw: number?)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = origin * CFrame.new(piece.X + offset.X, y, piece.Z + offset.Z) * CFrame.Angles(0, yaw or 0, 0)
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
		part.Color = color
		part.Material = VisualStyle.Materials.Emissive
		part.Parent = host
	end
	local teal = VisualStyle.Palette.FrostTeal
	mark("EmblemN", Vector3.new(edge * 2, inlay, 1), Vector3.new(0, 0, -edge), teal)
	mark("EmblemS", Vector3.new(edge * 2, inlay, 1), Vector3.new(0, 0, edge), teal)
	mark("EmblemE", Vector3.new(1, inlay, edge * 2), Vector3.new(edge, 0, 0), teal)
	mark("EmblemW", Vector3.new(1, inlay, edge * 2), Vector3.new(-edge, 0, 0), teal)
	mark("EmblemCore", Vector3.new(8, inlay, 8), Vector3.zero, VisualStyle.Palette.Gold, math.rad(45))
end

local function buildPiece(piece, origin: CFrame, parent: Instance): Part
	local color = VisualStyle.TileColors[piece.Type] or VisualStyle.Palette.StoneBase
	local part
	if piece.TopA == piece.TopB then
		part = newSlab(
			"Tile_" .. piece.Key,
			Vector3.new(piece.SizeX, THICK, piece.SizeZ),
			origin * CFrame.new(piece.X, piece.TopA - THICK / 2, piece.Z),
			color,
			parent
		)
	elseif piece.Style == "Steps" then
		part = buildSteps(piece, origin, color, parent)
	else
		local cframe, size = slopedCFrame(piece, origin)
		part = newSlab("Tile_" .. piece.Key, size, cframe, color, parent)
	end
	part:SetAttribute("Solid", true)
	part:SetAttribute("TileType", piece.Type)
	part:SetAttribute("Tier", piece.Tier)
	part:SetAttribute("PieceKind", piece.Kind)
	part:SetAttribute("GiftSpot", piece.Gifts)
	part:SetAttribute("Protected", piece.Kind == "Hub") -- the hub never falls, and no enemy or altar goes on it
	if piece.Kind == "Hub" or piece.Kind == "Pad" then
		buildPillar(piece, part, origin)
	end
	if piece.Kind == "Hub" then
		buildHubEmblem(piece, part, origin)
	end
	return part
end

-- Builds every piece of `plot` under `model`, positioned from `origin` (the hub's centre column). Returns key -> Part.
function PlotBuilder.Build(plot, model: Model, origin: CFrame): { [string]: Part }
	local parts = {}
	for _, piece in plot.Pieces do
		parts[piece.Key] = buildPiece(piece, origin, model)
	end
	return parts
end

return PlotBuilder
