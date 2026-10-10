-- TileMotif: the signature pattern inlaid on walkable tile tops (style guide: one bold motif on walkable tops, our own,
-- never a checkerboard). Long tiles get a chain of diamonds down their length; square tiles get one large centre diamond
-- with four small ones toward the corners. Flat decoration only: no collision, no queries, welded to the tile so it falls
-- with it. Colours come from VisualStyle.TileMotif, sizes from Config.TileMotif.
-- Called by PlotBuilder (flat pieces). Must not decide anything about gameplay or gift placement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local PartUtil = require(script.Parent.PartUtil)

local TileMotif = {}

local M = Config.TileMotif
local DIAMOND = math.rad(45)

local function diamond(host: Part, at: CFrame, size: number, color: Color3)
	local part =
		PartUtil.New("Motif", Vector3.new(size, M.Height, size), at * CFrame.Angles(0, DIAMOND, 0), color, VisualStyle.Materials.Stone)
	PartUtil.Attach(host, part, false)
end

-- Inlays the motif on a flat tile top. `centre` is the middle of the top surface; `sizeX`/`sizeZ` the usable top.
-- `isHub`: the spawn hub, which is big, so its centre diamond is smaller and its ink calmer.
function TileMotif.Apply(host: Part, centre: CFrame, sizeX: number, sizeZ: number, isHub: boolean?)
	local ink: Color3 = if isHub then VisualStyle.TileMotif.HubInk else VisualStyle.TileMotif.Ink
	local lift = centre * CFrame.new(0, M.Height / 2, 0)
	local long, short = math.max(sizeX, sizeZ), math.min(sizeX, sizeZ)
	if long >= short * M.LongRatio then
		-- Diamonds down the long axis, evenly spaced and centred, so both ends match.
		local size = short * M.ChainScale
		local count = math.max(1, math.floor((long - short * M.EndMargin) / (size * M.ChainGap)))
		for i = 1, count do
			local offset = (i - (count + 1) / 2) * (long - short * M.EndMargin) / count
			local along = if sizeX >= sizeZ then CFrame.new(offset, 0, 0) else CFrame.new(0, 0, offset)
			diamond(host, lift * along, size, ink)
		end
		return
	end
	-- Square: a large centre diamond and four small ones toward the corners.
	diamond(host, lift, short * (if isHub then M.HubCentreScale else M.CentreScale), ink)
	local corner = short * M.CornerOffset
	for _, sign in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		diamond(host, lift * CFrame.new(sign.X * corner, 0, sign.Z * corner), short * M.CornerScale, ink)
	end
end

return TileMotif
