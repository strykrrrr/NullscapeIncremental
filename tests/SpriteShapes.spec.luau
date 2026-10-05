local Config = require("../shared/Config")
local SpriteShapes = require("../shared/SpriteShapes")

local N = 48
local Layer = SpriteShapes.Layer

-- Rasterises one frame into a list of rows of layer ids.
local function raster(id: string, frame: number)
	local rows = {}
	for row = 1, N do
		rows[row] = {}
		for col = 1, N do
			rows[row][col] = SpriteShapes.Sample(id, frame, (col - 0.5) / N, (row - 0.5) / N)
		end
	end
	return rows
end

local function silhouette(rows): { [number]: boolean }
	local mask = {}
	for row = 1, N do
		for col = 1, N do
			mask[(row - 1) * N + col] = rows[row][col] ~= Layer.Clear
		end
	end
	return mask
end

local function count(rows, layer: number): number
	local n = 0
	for row = 1, N do
		for col = 1, N do
			if rows[row][col] == layer then
				n += 1
			end
		end
	end
	return n
end

local function area(mask): number
	local n = 0
	for _, on in mask do
		if on then
			n += 1
		end
	end
	return n
end

-- Width and height of the silhouette's bounding box, in cells.
local function extent(mask): (number, number)
	local minC, maxC, minR, maxR = N, 1, N, 1
	for row = 1, N do
		for col = 1, N do
			if mask[(row - 1) * N + col] then
				minC, maxC, minR, maxR = math.min(minC, col), math.max(maxC, col), math.min(minR, row), math.max(maxR, row)
			end
		end
	end
	return maxC - minC + 1, maxR - minR + 1
end

local function overlap(a, b): number
	local both, either = 0, 0
	for i = 1, N * N do
		if a[i] and b[i] then
			both += 1
		end
		if a[i] or b[i] then
			either += 1
		end
	end
	return both / math.max(1, either)
end

return function(test, expect)
	test("every sprite enemy has art settings and the frame counts agree", function()
		expect(SpriteShapes.Frames == Config.EnemySprites.Frames)
		expect(Config.EnemySprites.Frames >= 4 and Config.EnemySprites.Frames <= 6, "4-6 frame flipbooks")
		for _, id in SpriteShapes.Ids do
			local art = Config.EnemyArt[id]
			expect(art and art.Width > 0 and art.Height > 0, id .. " has no EnemyArt")
			expect(art.Fps >= 8 and art.Fps <= 12, id .. " fps must be 8-12")
			expect(Config.Enemies[id] ~= nil)
		end
	end)

	test("each frame has an outline, an Enemy Ink body, one red eye and a highlight, inside the cell", function()
		for _, id in SpriteShapes.Ids do
			for frame = 1, SpriteShapes.Frames do
				local rows = raster(id, frame)
				local silhouetteArea = area(silhouette(rows))
				expect(count(rows, Layer.Body) > 0 and count(rows, Layer.Outline) > 0, id .. " frame " .. frame .. " lacks body or outline")
				local eye = count(rows, Layer.Eye) + count(rows, Layer.Highlight)
				expect(count(rows, Layer.Highlight) > 0, id .. " eye has no highlight")
				-- The eye is the focal point: visible, but a small part of the shape.
				expect(
					eye / silhouetteArea > 0.015 and eye / silhouetteArea < 0.16,
					string.format("%s eye is %.3f of the sprite", id, eye / silhouetteArea)
				)
				for i = 1, N do
					expect(
						rows[1][i] == Layer.Clear and rows[N][i] == Layer.Clear and rows[i][1] == Layer.Clear and rows[i][N] == Layer.Clear,
						id .. " touches the cell border"
					)
				end
			end
		end
	end)

	test("silhouettes are distinct and have the intended proportions", function()
		local masks = {}
		for _, id in SpriteShapes.Ids do
			masks[id] = silhouette(raster(id, 1))
		end
		for i, a in SpriteShapes.Ids do
			for j = i + 1, #SpriteShapes.Ids do
				local b = SpriteShapes.Ids[j]
				expect(overlap(masks[a], masks[b]) < 0.7, a .. " and " .. b .. " look alike as silhouettes")
			end
		end
		local blinkerW, blinkerH = extent(masks.Blinker)
		expect(blinkerW < blinkerH * 0.45, "the Blinker is a thin tall shard")
		local sentryW, sentryH = extent(masks.Sentry)
		expect(sentryH > sentryW * 1.3, "the Sentry is tall")
		local hollowW, hollowH = extent(masks.Hollow)
		expect(hollowW > hollowH * 1.4, "the Hollow is a wide disc")
		local wispW, wispH = extent(masks.Wisp)
		expect(math.abs(wispW - wispH) < wispH * 0.35, "the Wisp is round")
	end)

	test("every frame of a flipbook differs from the next", function()
		for _, id in SpriteShapes.Ids do
			for frame = 1, SpriteShapes.Frames do
				local a, b = raster(id, frame), raster(id, frame % SpriteShapes.Frames + 1)
				local differing = 0
				for row = 1, N do
					for col = 1, N do
						if a[row][col] ~= b[row][col] then
							differing += 1
						end
					end
				end
				expect(differing > 0, string.format("%s frames %d and %d are identical", id, frame, frame % SpriteShapes.Frames + 1))
			end
		end
	end)

	test("sampling is deterministic and wraps frame numbers", function()
		expect(SpriteShapes.Sample("Wisp", 2, 0.5, 0.5) == SpriteShapes.Sample("Wisp", 2, 0.5, 0.5))
		expect(SpriteShapes.Sample("Hopper", 6, 0.5, 0.5) == SpriteShapes.Sample("Hopper", 1, 0.5, 0.5), "frame 6 wraps to frame 1")
	end)
end
