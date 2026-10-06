local CameraFeelMath = require("../shared/CameraFeelMath")
local Config = require("../shared/Config")
local GiftGrid = require("../shared/GiftGrid")
local GiftMath = require("../shared/GiftMath")
local GiftWire = require("../shared/GiftWire")

return function(test, expect)
	test("gift count: base(depth) + perExtraPlayer(depth) x (players - 1), on the agreed table", function()
		local expected = {
			[1] = { 50, 68, 92 },
			[10] = { 284, 390, 531 },
			[30] = { 804, 1105, 1506 },
			[60] = { 1584, 2178, 2969 },
		}
		for depth, row in expected do
			for i, players in { 1, 4, 8 } do
				local n = GiftMath.RoundCount(depth, players)
				expect(n == row[i], string.format("depth %d, %d players: %d (want %d)", depth, players, n, row[i]))
			end
		end
		-- The targets: about 800 solo at Depth 30, about +100 per extra player.
		local solo = GiftMath.RoundCount(30, 1)
		local perExtra = GiftMath.RoundCount(30, 2) - solo
		expect(solo >= 750 and solo <= 850 and perExtra >= 90 and perExtra <= 110, "Depth 30 targets missed")
	end)
	test("gift count: grows with depth and players, never past the cap", function()
		local last = 0
		for depth = 1, 500 do
			local n = GiftMath.RoundCount(depth, 1)
			expect(n >= last and n <= Config.GiftCount.Cap, "count shrank or passed the cap at depth " .. depth)
			expect(GiftMath.RoundCount(depth, 4) >= n, "more players gave fewer gifts")
			last = n
		end
		expect(GiftMath.RoundCount(1000, 8) == Config.GiftCount.Cap)
		expect(GiftMath.RoundCount(0) == GiftMath.RoundCount(1), "depth below 1 counts as 1")
	end)
	test("gift count: start pile is a share plus Bigger Piles, never above the count", function()
		expect(GiftMath.StartCount(50, 5) == 35)
		expect(GiftMath.StartCount(804, 0) == math.floor(804 * Config.GiftCount.StartShare))
		expect(GiftMath.StartCount(10, 100) == 10)
		expect(GiftMath.SpawnRateScale(10) == 1 and GiftMath.SpawnRateScale(800) == 800 / Config.GiftCount.SpawnRefCount)
	end)
	test("gift wire: packs and reads back, rejects malformed entries", function()
		local out = {}
		GiftWire.Append(out, 7, { X = 1.5, Y = 2, Z = -3 }, "Golden", true)
		GiftWire.Append(out, 8, { X = 0, Y = 0, Z = 0 }, "Prism", false)
		expect(#out == 2 * GiftWire.Stride)
		local a, b = GiftWire.Read(out, 1), GiftWire.Read(out, 1 + GiftWire.Stride)
		expect(a and a.Id == 7 and a.X == 1.5 and a.Z == -3 and a.Kind == "Golden" and a.Instant)
		expect(b and b.Id == 8 and b.Kind == "Prism" and not b.Instant)
		expect(GiftWire.Read({ 1, 2, 3, "x", 1 }, 1) == nil)
		expect(GiftWire.Read({ 1, 2, 3, 4, 99 }, 1) == nil)
		expect(GiftWire.Read({}, 1) == nil)
	end)
	test("gift grid: finds ids in nearby cells, forgets removed ones", function()
		local grid = GiftGrid.new(10)
		grid:Insert(1, 5, 5)
		grid:Insert(2, -15, 3)
		grid:Insert(3, 400, 400)
		local found = {}
		grid:Query(0, 0, 12, function(id)
			found[id] = true
		end)
		expect(found[1] and found[2] and not found[3])
		grid:Insert(1, 300, 300) -- moving an id re-files it
		grid:Remove(2)
		table.clear(found)
		grid:Query(0, 0, 12, function(id)
			found[id] = true
		end)
		expect(next(found) == nil, "stale ids left in the grid")
		grid:Clear()
		grid:Query(300, 300, 200, function(id)
			found[id] = true
		end)
		expect(next(found) == nil)
	end)
	test("camera feel: idle wobble fades with speed, roll leans into sideways motion, blur only when fast", function()
		local s = Config.CameraFeel
		local _, _, blurSlow = CameraFeelMath.Targets(1, 10, 0, s)
		local _, _, blurFast = CameraFeelMath.Targets(1, s.BlurFullSpeed + 5, 0, s)
		expect(blurSlow == 0 and blurFast == s.BlurMax)
		local _, rollRight = CameraFeelMath.Targets(0, s.IdleFadeSpeed, s.RollSpeed, s)
		expect(math.abs(rollRight + math.rad(s.RollDeg)) < 1e-9, "full sideways speed gives the full roll")
		local maxIdle = 0
		for t = 0, 20, 0.1 do
			local pitch, roll = CameraFeelMath.Targets(t, 0, 0, s)
			maxIdle = math.max(maxIdle, math.abs(pitch), math.abs(roll))
		end
		expect(maxIdle > 0 and maxIdle <= math.rad(s.IdleDeg) + 1e-9, "idle wobble out of range")
		local state = CameraFeelMath.NewState()
		for _ = 1, 120 do
			CameraFeelMath.Step(state, 1, 1 / 60, s.BlurFullSpeed, 0, s)
		end
		expect(math.abs(state.Blur - s.BlurMax) < 0.01, "blur eases in")
	end)
end
