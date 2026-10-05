-- SpriteSheet: paints the placeholder enemy sprite sheets in-engine (EditableImage), from the shape maths in SpriteShapes, in
-- the palette: Enemy Ink body, a lighter outline so it reads against the void, a Signal Red eye. One sheet per enemy: Frames
-- cells of Cell x Cell pixels, left to right. When `Config.EnemyArt[id].Image` holds an asset id (final art), that is used
-- instead and nothing is drawn. If EditableImage is unavailable, Get returns nil and EnemySprites falls back to a plain shape.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local SpriteShapes = require(Shared.SpriteShapes)
local VisualStyle = require(Shared.VisualStyle)

local SpriteSheet = {}

export type Sheet = { Content: Content, Frames: number, Cell: number }

local Palette, Layer = VisualStyle.Palette, SpriteShapes.Layer
local LAYER_COLORS: { [number]: Color3 } = {
	[Layer.Outline] = Palette.VoidHaze,
	[Layer.Body] = Palette.EnemyInk,
	[Layer.Eye] = Palette.SignalRed,
	[Layer.Highlight] = Palette.Text,
}

local cache: { [string]: Sheet | false } = {}

local function byte(channel: number): number
	return math.floor(channel * 255 + 0.5)
end

local function paint(id: string): Sheet
	local cell, frames = Config.EnemySprites.Cell, Config.EnemySprites.Frames
	local width = cell * frames
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(width, cell) })
	local pixels = buffer.create(width * cell * 4) -- RGBA, one byte each, rows top to bottom
	for frame = 1, frames do
		for row = 0, cell - 1 do
			for column = 0, cell - 1 do
				local layer = SpriteShapes.Sample(id, frame, (column + 0.5) / cell, (row + 0.5) / cell)
				local color = LAYER_COLORS[layer]
				local offset = (row * width + (frame - 1) * cell + column) * 4
				if color then
					buffer.writeu8(pixels, offset, byte(color.R))
					buffer.writeu8(pixels, offset + 1, byte(color.G))
					buffer.writeu8(pixels, offset + 2, byte(color.B))
					buffer.writeu8(pixels, offset + 3, 255)
				end
			end
		end
	end
	image:WritePixelsBuffer(Vector2.zero, Vector2.new(width, cell), pixels)
	return { Content = Content.fromObject(image), Frames = frames, Cell = cell }
end

-- The sheet for an enemy, or nil when none can be made (the caller draws a plain fallback).
function SpriteSheet.Get(id: string): Sheet?
	local art = Config.EnemyArt[id]
	if not art then
		return nil
	end
	if art.Image ~= "" then
		return { Content = Content.fromUri(art.Image), Frames = Config.EnemySprites.Frames, Cell = Config.EnemySprites.Cell }
	end
	local known = cache[id]
	if known ~= nil then
		return if known then known else nil
	end
	local ok, sheet = pcall(paint, id)
	cache[id] = if ok then sheet else false
	if not ok then
		warn("[SpriteSheet] could not draw the " .. id .. " sprite sheet: " .. tostring(sheet))
	end
	return if ok then sheet else nil
end

return SpriteSheet
