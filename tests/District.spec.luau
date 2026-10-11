local CharacterController = require("../shared/CharacterController")
local Config = require("../shared/Config")
local DistrictGen = require("../shared/DistrictGen")

local cfg = Config.District
local pk = Config.Parkour

local function top(box)
	return box.Center[2] + box.Size[2] / 2
end

-- How far a running jump carries you horizontally before you fall to `rise` studs above where you left.
local function jumpReach(rise, speed)
	local p = CharacterController.DefaultParams()
	local g, v = p.Gravity, p.JumpSpeed
	local disc = v * v - 2 * g * rise
	if disc < 0 then
		return 0
	end
	return speed * (v + math.sqrt(disc)) / g
end

return function(test, expect)
	test("district: the same seed gives the same district", function()
		local a, b = DistrictGen.Generate(42, 1), DistrictGen.Generate(42, 1)
		expect(#a.Pieces == #b.Pieces and #a.Sparks == #b.Sparks)
		expect(a.Exit.X == b.Exit.X and a.Pieces[3].Center[1] == b.Pieces[3].Center[1])
		local c = DistrictGen.Generate(43, 1)
		expect(c.Exit.X ~= a.Exit.X, "different seeds should differ")
	end)

	test("district: every link can be crossed with the moves we have (500 seeds)", function()
		local run = Config.Movement.MaxSpeed
		for seed = 1, 500 do
			local d = DistrictGen.Generate(seed, 1 + seed % 8)
			expect(#d.Roofs >= cfg.Roofs[1] and #d.Roofs <= cfg.MaxRoofs, "roof count")
			for _, link in d.Links do
				local from, to = d.Roofs[link.From], d.Roofs[link.To]
				local rise = top(to) - top(from)
				if link.Kind == "Jump" then
					expect(jumpReach(rise, run) >= link.Gap + 1, ("seed %d: jump %.1f rise %.1f"):format(seed, link.Gap, rise))
				elseif link.Kind == "Climb" then
					expect(rise > pk.StepHeight and rise <= pk.Mantle.MaxHeight, "climb height " .. rise)
					expect(link.Gap <= 1, "a climb's ledge is right there")
				elseif link.Kind == "Drop" then
					expect(rise < 0 and jumpReach(rise, run) >= link.Gap + 1, "a drop is down and reachable")
				elseif link.Kind == "WallRun" then
					local reach = run * pk.WallRun.MaxSeconds + jumpReach(rise, run)
					expect(reach >= link.Gap + 2, ("seed %d: wall-run gap %.1f"):format(seed, link.Gap))
				end
			end
		end
	end)

	local function footprint(box, grow)
		grow = grow or 0
		return box.Center[1] - box.Size[1] / 2 - grow,
			box.Center[1] + box.Size[1] / 2 + grow,
			box.Center[3] - box.Size[3] / 2 - grow,
			box.Center[3] + box.Size[3] / 2 + grow
	end

	local function overlaps(a, b, grow)
		local ax0, ax1, az0, az1 = footprint(a, grow)
		local bx0, bx1, bz0, bz1 = footprint(b)
		return ax0 < bx1 and bx0 < ax1 and az0 < bz1 and bz0 < az1
	end

	test("district: every wall-run gap has its wall, touching both roofs and tall enough to run", function()
		for seed = 1, 300 do
			local d = DistrictGen.Generate(seed, 1)
			local walls = {}
			for _, piece in d.Pieces do
				if piece.Kind == "Wall" then
					walls[piece.Roof] = piece
				end
			end
			for _, link in d.Links do
				if link.Kind == "WallRun" then
					local wall = walls[link.From]
					expect(wall ~= nil, "missing wall")
					local from, to = d.Roofs[link.From], d.Roofs[link.To]
					expect(overlaps(wall, from, 0.5) and overlaps(wall, to, 0.5), ("seed %d: wall beside both roofs"):format(seed))
					expect(top(wall) >= math.max(top(from), top(to)) + 8, "tall enough to run")
				end
			end
		end
	end)

	test("district: no two roofs overlap, vaults are vaultable, and Sparks, the exit and the collapse are placed", function()
		local turned, length = 0, 0
		for seed = 1, 300 do
			local d = DistrictGen.Generate(seed, 1 + seed % 6)
			for i = 1, #d.Roofs do
				for j = i + 1, #d.Roofs do
					expect(not overlaps(d.Roofs[i], d.Roofs[j], -0.01), ("seed %d: roofs %d and %d overlap"):format(seed, i, j))
				end
			end
			for _, piece in d.Pieces do
				if piece.Kind == "Vault" then
					local thick = math.min(piece.Size[1], piece.Size[3])
					expect(piece.Size[2] > pk.StepHeight and piece.Size[2] <= pk.Vault.MaxHeight and thick <= pk.Vault.MaxDepth)
				end
			end
			for _, link in d.Links do
				turned += if link.Turn then 1 else 0
			end
			for _, roof in d.Roofs do
				length += math.max(roof.Size[1], roof.Size[3])
			end
			expect(#d.Sparks >= #d.Roofs * 4, "sparks along the route")
			expect(#d.CollapseOrder == #d.Roofs and d.CollapseOrder[1] == 1, "the Hush starts behind you")
		end
		expect(turned > 300, "routes should turn sometimes: " .. turned)
		expect(length / 300 >= 350, "routes long enough for 45 s or more: " .. length / 300)
	end)
end
