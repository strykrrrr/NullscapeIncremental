-- TileDressing: the art kit's tile parts around a flat piece (assets/blender/kit.py, "TileKit"): bevelled trim rails on
-- the open stretches of each edge, a cap with a violet gem where two open edges meet, rough rocks under the slab and a
-- tapered rock pillar into the void. Which stretches are open is EdgeMath's job (joined walkways and launcher discs get
-- no rail, so nothing pokes through a walkway). Everything here is decoration welded to the piece: it falls with it and
-- never collides. It never decides layout, tile types or attributes. Called by PlotBuilder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds)
local Config = require(Shared.Config)
local EdgeMath = require(Shared.EdgeMath)
local VisualStyle = require(Shared.VisualStyle)
local MeshKit = require(script.Parent.MeshKit)
local PartUtil = require(script.Parent.PartUtil)

local TileDressing = {}

local cfg = Config.TileGen
local Palette = VisualStyle.Palette
local BAND = cfg.Chamfer
local PILLAR_TWIST = math.rad(17) -- the pillar is turned a little against its slab, so it looks hand-cut
local RULES: EdgeMath.Rules = { Snap = cfg.EdgeSnap, MinOverlap = cfg.EdgeOverlap, Band = BAND, MinSegment = cfg.RailMinLength }

export type OpenEdges = { [string]: { EdgeMath.Segment } }

-- The open stretches of each edge of a flat `piece` among `pieces`.
function TileDressing.OpenEdges(piece, pieces): OpenEdges
	return EdgeMath.OpenSegments(piece, pieces, RULES)
end

local function outward(name: string): Vector3
	local dir = EdgeMath.Edges[name]
	return Vector3.new(dir[1], 0, dir[2])
end

local function place(host: Part, part: BasePart, at: CFrame, color: Color3, material: Enum.Material)
	part.CFrame = at
	part.Color = color
	part.Material = material
	PartUtil.Attach(host, part, false)
	part.CastShadow = true
end

-- A rail along `segment` of the edge facing `dir`; its outer face sits on the edge.
local function rail(piece, host: Part, origin: CFrame, dir: Vector3, segment: EdgeMath.Segment, look)
	local alongX = dir.X ~= 0
	local half = (if alongX then piece.SizeX else piece.SizeZ) / 2
	local middle = (segment.From + segment.To) / 2
	local base = Vector3.new(if alongX then piece.X else middle, piece.TopA, if alongX then middle else piece.Z) + dir * (half - BAND)
	local height = AssetIds.Props.TileKit.TrimRail.Size.Y
	local part, offset = MeshKit.PartSized("TileKit", "TrimRail", Vector3.new(segment.To - segment.From, height, BAND))
	-- The kit rail's outer face is its local -Z; lookAt points -Z along `dir`, so the rail runs along the edge.
	local material = VisualStyle.Materials[look.TrimMaterial]
	place(host, part, origin * CFrame.lookAt(base, base + dir) * CFrame.new(offset), look.Trim, material)
end

local function corner(piece, host: Part, origin: CFrame, a: Vector3, b: Vector3)
	local function half(dir: Vector3): number
		return (if dir.X ~= 0 then piece.SizeX else piece.SizeZ) / 2
	end
	local at = Vector3.new(piece.X, piece.TopA, piece.Z) + a * (half(a) - BAND / 2) + b * (half(b) - BAND / 2)
	local cap, capOffset = MeshKit.Part("TileKit", "CornerCap")
	place(host, cap, origin * CFrame.new(at + capOffset), Palette.StoneLight, VisualStyle.Materials.Stone)
	local gem, gemOffset = MeshKit.Part("TileKit", "CornerGem")
	place(host, gem, origin * CFrame.new(at + gemOffset), Palette.Violet, VisualStyle.Materials.Emissive)
	gem.CastShadow = false
end

-- Rails on the open stretches and caps on fully open corners, of a flat piece built by PlotBuilder.
function TileDressing.Trim(piece, host: Part, origin: CFrame, open: OpenEdges, look)
	for name, segments in open do
		for _, segment in segments do
			rail(piece, host, origin, outward(name), segment, look)
		end
	end
	for _, pair in EdgeMath.Corners do
		local onA, onB = EdgeMath.CornerEnds(piece, pair[1], pair[2])
		if EdgeMath.EndOpen(open[pair[1]], onA, RULES) and EdgeMath.EndOpen(open[pair[2]], onB, RULES) then
			corner(piece, host, origin, outward(pair[1]), outward(pair[2]))
		end
	end
end

-- Rough rocks under a flat slab: one roughly square rock per stretch of a long piece (a single rock stretched along an
-- arm turns into a comb), each flipped from the last so the row does not repeat.
local function rocks(piece, host: Part, origin: CFrame, bottom: number, depth: number)
	local alongX = piece.SizeX >= piece.SizeZ
	local long, short = math.max(piece.SizeX, piece.SizeZ), math.min(piece.SizeX, piece.SizeZ)
	local count = math.max(1, math.floor(long / short + 0.5))
	local step = long / count
	for i = 1, count do
		local shift = -long / 2 + step * (i - 0.5)
		local size = if alongX
			then Vector3.new(step * cfg.UndersideSpread, depth, short * cfg.UndersideSpread)
			else Vector3.new(short * cfg.UndersideSpread, depth, step * cfg.UndersideSpread)
		local rock, offset = MeshKit.PartSized("TileKit", "Underside", size)
		local centre = Vector3.new(piece.X + (if alongX then shift else 0), bottom, piece.Z + (if alongX then 0 else shift))
		local at = CFrame.new(centre) * CFrame.Angles(0, if i % 2 == 0 then math.pi else 0, 0) * CFrame.new(offset)
		place(host, rock, origin * at, Palette.StoneShadow, VisualStyle.Materials.Stone)
	end
end

-- The rough rock under a flat slab, and (for pads and the hub) the tapered pillar below it.
function TileDressing.Underside(piece, host: Part, origin: CFrame, withPillar: boolean)
	local bottom = piece.TopA - cfg.Thickness
	local smaller = math.min(piece.SizeX, piece.SizeZ)
	local depth = smaller * cfg.UndersideDepth
	rocks(piece, host, origin, bottom, depth)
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
