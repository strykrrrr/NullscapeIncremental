-- TileMotif: the signature pattern on walkable tile tops (style guide: one bold motif on walkable tops, our own, never a
-- checkerboard): a fine lattice of small deep-indigo diamonds with a thin ring, drawn in code and uploaded as an image
-- (VisualStyle.Textures.TileTop). It is a Texture on the top face of a tile's inset, tiled at one fixed density, so every
-- top in the world shares the same pattern scale. Decoration only. Called by PlotBuilder (flat pieces and slopes).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)

local TileMotif = {}

-- Puts the motif on `inset`'s top face. `tint` multiplies the texture (reward tiles tint toward their colour).
function TileMotif.Apply(inset: BasePart, tint: Color3?)
	local texture = Instance.new("Texture")
	texture.Name = "Motif"
	texture.Face = Enum.NormalId.Top
	texture.Texture = VisualStyle.Textures.TileTop
	texture.StudsPerTileU = Config.TileMotif.StudsPerTile
	texture.StudsPerTileV = Config.TileMotif.StudsPerTile
	texture.Color3 = tint or VisualStyle.TileMotif.Plain
	texture.Parent = inset
end

return TileMotif
