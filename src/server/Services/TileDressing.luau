-- TileDressing: the art kit's tile parts around a flat piece (assets/blender/kit.py, "TileKit"): a bevelled trim rail on
-- every open edge, a cap with a violet gem where two open edges meet, a rough rock under the slab and a tapered rock
-- pillar into the void. An edge joined to another piece at the same height gets no rail, so joined tiles read as one
-- walkway. Everything here is decoration welded to the piece: it falls with it and never collides.
-- It never decides layout, tile types or attributes. Called by PlotBuilder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds)
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local MeshKit = require(script.Parent.MeshKit)
local PartUtil = require(script.Parent.PartUtil)

local TileDressing = {}

local cfg = Config.TileGen
local Palette = VisualStyle.Palette
local BAND = cfg.Chamfer
local PILLAR_TWIST = math.rad(17) -- the pillar is turned a little against its slab, so it looks hand-cut

-- Outward direction of each edge. South is +Z, matching the old chamfer names.
TileDressing.Edges = {
	East = Vector3.new(1, 0, 0),
	West = Vector3.new(-1, 0, 0),
	South = Vector3.new(0, 0, 1),
	North = Vector3.new(0, 0, -1),
}
local CORNERS = { { "North", "East" }, { "East", "South" }, { "South", "West" }, { "West", "North" } }

export type OpenEdges = { [string]: boolean }

local function span(piece, axis: string): (number, number)
	local centre = if axis == "X" then piece.X else piece.Z
	local half = (if axis == "X" then piece.SizeX else piece.SizeZ) / 2
	return centre - half, centre + half
end

local function halfAlong(piece, dir: Vector3): number
	return (if dir.X ~= 0 then piece.SizeX else piece.SizeZ) / 2
end

-- Does `other` sit against `piece`'s edge facing `dir`, at the same height, along enough of the edge?
local function joined(piece, other, dir: Vector3): boolean
	local normal = if dir.X ~= 0 then "X" else "Z"
	local side = if normal == "X" then "Z" else "X"
	local lo, hi = span(piece, normal)
	local otherLo, otherHi = span(other, normal)
	local positive = dir.X + dir.Z > 0
	if math.abs((if positive then hi else lo) - (if positive then otherLo else otherHi)) > cfg.EdgeSnap then
		return false
	end
	local a, b = span(piece, side)
	local c, d = span(other, side)
	if math.min(b, d) - math.max(a, c) < cfg.EdgeOverlap then
		return false
	end
	return math.abs(other.TopA - piece.TopA) <= cfg.EdgeSnap or math.abs(other.TopB - piece.TopA) <= cfg.EdgeSnap
end

-- Which edges of a flat `piece` face the void (no piece of the same height against them).
function TileDressing.OpenEdges(piece, pieces): OpenEdges
	local open = {}
	for name, dir in TileDressing.Edges do
		open[name] = true
		for _, other in pieces do
			if other ~= piece and other.Kind ~= "Launcher" and joined(piece, other, dir) then
				open[name] = false
				break
			end
		end
	end
	return open
end

local function place(host: Part, part: BasePart, at: CFrame, color: Color3, material: Enum.Material)
	part.CFrame = at
	part.Color = color
	part.Material = material
	PartUtil.Attach(host, part, false)
	part.CastShadow = true
end

local function rail(piece, host: Part, origin: CFrame, dir: Vector3, look)
	local length = if dir.X ~= 0 then piece.SizeZ else piece.SizeX
	local base = Vector3.new(piece.X, piece.TopA, piece.Z) + dir * (halfAlong(piece, dir) - BAND)
	local height = AssetIds.Props.TileKit.TrimRail.Size.Y
	local part, offset = MeshKit.PartSized("TileKit", "TrimRail", Vector3.new(length, height, BAND))
	-- The kit rail's outer face is its local -Z; lookAt points -Z along `dir`, so the rail runs along the edge.
	place(host, part, origin * CFrame.lookAt(base, base + dir) * CFrame.new(offset), look.Trim, VisualStyle.Materials[look.TrimMaterial])
end

local function corner(piece, host: Part, origin: CFrame, a: Vector3, b: Vector3)
	local at = Vector3.new(piece.X, piece.TopA, piece.Z) + a * (halfAlong(piece, a) - BAND / 2) + b * (halfAlong(piece, b) - BAND / 2)
	local cap, capOffset = MeshKit.Part("TileKit", "CornerCap")
	place(host, cap, origin * CFrame.new(at + capOffset), Palette.StoneLight, VisualStyle.Materials.Stone)
	local gem, gemOffset = MeshKit.Part("TileKit", "CornerGem")
	place(host, gem, origin * CFrame.new(at + gemOffset), Palette.Violet, VisualStyle.Materials.Emissive)
	gem.CastShadow = false
end

-- Rails on open edges and caps on open corners, of a flat piece built by PlotBuilder.
function TileDressing.Trim(piece, host: Part, origin: CFrame, open: OpenEdges, look)
	for name, dir in TileDressing.Edges do
		if open[name] then
			rail(piece, host, origin, dir, look)
		end
	end
	for _, pair in CORNERS do
		if open[pair[1]] and open[pair[2]] then
			corner(piece, host, origin, TileDressing.Edges[pair[1]], TileDressing.Edges[pair[2]])
		end
	end
end

-- The rough rock under a flat slab, and (for pads and the hub) the tapered pillar below it.
function TileDressing.Underside(piece, host: Part, origin: CFrame, withPillar: boolean)
	local bottom = piece.TopA - cfg.Thickness
	local smaller = math.min(piece.SizeX, piece.SizeZ)
	local depth = smaller * cfg.UndersideDepth
	local rock, rockOffset =
		MeshKit.PartSized("TileKit", "Underside", Vector3.new(piece.SizeX * cfg.UndersideSpread, depth, piece.SizeZ * cfg.UndersideSpread))
	place(
		host,
		rock,
		origin * CFrame.new(Vector3.new(piece.X, bottom, piece.Z) + rockOffset),
		Palette.StoneShadow,
		VisualStyle.Materials.Stone
	)
	if not withPillar then
		return
	end
	local width = smaller * cfg.PillarWidth
	local pillar, pillarOffset = MeshKit.PartSized("TileKit", "PillarRock", Vector3.new(width, cfg.PillarDepth, width))
	local at = CFrame.new(piece.X, bottom - depth * 0.5, piece.Z) * CFrame.Angles(0, PILLAR_TWIST, 0)
	place(host, pillar, origin * at * CFrame.new(pillarOffset), Palette.StoneShadow, VisualStyle.Materials.Stone)
	pillar.CastShadow = false
end

return TileDressing
