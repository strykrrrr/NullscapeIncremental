-- SpriteShapes: the placeholder enemy art as pure shape maths, so it can be unit-tested and drawn by any renderer.
-- Each sprite enemy is ONE primary shape (the style guide's silhouette test) with sharp spikes or notches on the outline, an
-- Enemy Ink body and a single Signal Red eye. `Sample` answers "what is at this point of this frame?" as a layer id; the client
-- (SpriteSheet) maps layers to palette colours and paints them into a sprite sheet. Frames animate only through small shifts:
-- flame tips, squash, jitter, eye pulse, teeth. Coordinates are unit space: x right, y up, both in -1..1.

local SpriteShapes = {}

SpriteShapes.Layer = { Clear = 0, Outline = 1, Body = 2, Eye = 3, Highlight = 4 }
local Layer = SpriteShapes.Layer

local OUTLINE = 0.09 -- outline thickness
local HIGHLIGHT = 0.3 -- the eye's highlight, as a share of the eye radius

-- ===== Signed distances (negative inside) =====

local function circle(x: number, y: number, cx: number, cy: number, r: number): number
	return math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) - r
end

local function box(x: number, y: number, cx: number, cy: number, hx: number, hy: number): number
	return math.max(math.abs(x - cx) - hx, math.abs(y - cy) - hy)
end

-- Distance to the line a->b, positive on its right. For a counter-clockwise triangle the right side is outside.
local function edge(x: number, y: number, ax: number, ay: number, bx: number, by: number): number
	local dx, dy = bx - ax, by - ay
	return ((x - ax) * dy - (y - ay) * dx) / math.sqrt(dx * dx + dy * dy)
end

local function triangle(x: number, y: number, ax: number, ay: number, bx: number, by: number, cx: number, cy: number): number
	return math.max(edge(x, y, ax, ay, bx, by), edge(x, y, bx, by, cx, cy), edge(x, y, cx, cy, ax, ay))
end

local function carve(shape: number, hole: number): number
	return math.max(shape, -hole)
end

-- A small repeating wiggle per frame and per feature, so features move out of step with each other.
local function wave(frame: number, feature: number): number
	return math.sin((frame + feature * 1.7) * 1.3)
end

local EYE_PULSE = { 0, 0.02, 0.04, 0.02, 0 }

-- The eye (a Signal Red disc) and its small highlight, in the shape's own coordinates.
local function eyeAt(x: number, y: number, cx: number, cy: number, r: number): (number, number)
	return circle(x, y, cx, cy, r), circle(x, y, cx - r * 0.3, cy + r * 0.3, r * HIGHLIGHT)
end

-- ===== One function per enemy: returns (body distance, eye distance, eye highlight distance) =====

local SHAPES = {}

-- Wisp: a round flame. Three flame tips lick differently every frame.
function SHAPES.Wisp(frame, x, y)
	local bob = 0.05 * wave(frame, 0)
	local body = circle(x, y, 0, -0.12 + bob, 0.5)
	for i, tip in { -0.26, 0, 0.26 } do
		local apex = 0.58 + 0.14 * wave(frame, i)
		body = math.min(body, triangle(x, y, tip - 0.2, 0.2 + bob, tip + 0.2, 0.2 + bob, tip, apex + bob))
	end
	local radius = 0.15 + EYE_PULSE[frame]
	return body, eyeAt(x, y, -0.06, -0.08 + bob, radius)
end

-- Hopper: a cone with a notched base that squashes before it jumps.
local SQUASH = { 1, 0.96, 0.88, 1.04, 1.1 }
function SHAPES.Hopper(frame, x, y)
	local scaled = (y + 0.8) / SQUASH[frame] - 0.8
	local body = triangle(x, scaled, -0.7, -0.8, 0.7, -0.8, 0, 0.85)
	for _, at in { -0.4, 0, 0.4 } do
		body = carve(body, triangle(x, scaled, at - 0.12, -0.85, at + 0.12, -0.85, at, -0.52))
	end
	local radius = 0.17 + EYE_PULSE[frame]
	return body, eyeAt(x, scaled, 0, -0.12, radius)
end

-- Blinker: a thin tall shard that jitters sideways, with a bite out of one side.
local JITTER = { 0, 0.04, -0.04, 0.03, -0.03 }
function SHAPES.Blinker(frame, x, y)
	local shifted = x - JITTER[frame]
	local body = math.min(triangle(shifted, y, -0.26, 0, 0.26, 0, 0, 0.95), triangle(shifted, y, 0.26, 0, -0.26, 0, 0, -0.95))
	body = carve(body, triangle(shifted, y, 0.4, -0.15, 0.1, -0.3, 0.1, 0.05))
	local radius = 0.12 + EYE_PULSE[frame]
	return body, eyeAt(shifted, y, -0.02, 0.1, radius)
end

-- Sentry: a tall tower with a swaying pointed crown, notched sides and a flared base.
function SHAPES.Sentry(frame, x, y)
	local body = math.min(box(x, y, 0, -0.2, 0.34, 0.62), triangle(x, y, -0.46, 0.4, 0.46, 0.4, 0.07 * wave(frame, 1), 0.95))
	body = math.min(body, box(x, y, 0, -0.84, 0.52, 0.12))
	body = carve(body, triangle(x, y, -0.5, -0.1, -0.3, -0.25, -0.3, 0.05))
	body = carve(body, triangle(x, y, 0.3, -0.25, 0.5, -0.1, 0.3, 0.05))
	local radius = 0.15 + EYE_PULSE[frame] * 1.5
	return body, eyeAt(x, y, 0, 0.16, radius)
end

-- Hollow: a wide disc whose teeth hang down and flicker, because it rots what it touches.
function SHAPES.Hollow(frame, x, y)
	local scaled = math.sqrt((x / 0.88) ^ 2 + ((y + 0.1) / 0.42) ^ 2)
	local body = (scaled - 1) * 0.42
	for i = 1, 5 do
		local at = -0.7 + 0.35 * (i - 1)
		local length = 0.26 + 0.1 * wave(frame, i)
		body = math.min(body, triangle(x, y, at + 0.15, -0.36, at - 0.15, -0.36, at, -0.36 - length))
	end
	local radius = 0.19 + EYE_PULSE[frame]
	return body, eyeAt(x, y, 0, -0.05, radius)
end

SpriteShapes.Ids = { "Wisp", "Hopper", "Blinker", "Sentry", "Hollow" }
SpriteShapes.Frames = 5

-- What is at (u, v) of this enemy's frame? u, v are 0..1 across the cell, v counting down like image rows.
function SpriteShapes.Sample(id: string, frame: number, u: number, v: number): number
	local x, y = (u - 0.5) * 2, (0.5 - v) * 2
	local body, eye, highlight = SHAPES[id](((frame - 1) % SpriteShapes.Frames) + 1, x, y)
	if body > 0 then
		return Layer.Clear
	end
	if eye <= 0 then
		return if highlight <= 0 then Layer.Highlight else Layer.Eye
	end
	if body > -OUTLINE then
		return Layer.Outline
	end
	return Layer.Body
end

return SpriteShapes
