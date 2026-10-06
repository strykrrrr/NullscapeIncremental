local Config = require("../shared/Config")
local VFXMath = require("../shared/VFXMath")

return function(test, expect)
	local budget = Config.VFX.Budget

	test("VFXMath.Scale: full near, reduced far, culled past the radius", function()
		expect(VFXMath.Scale(0, false, budget) == 1, "own / near effects play in full")
		expect(VFXMath.Scale(budget.FullRadius + 1, false, budget) == budget.FarScale, "far effects play at FarScale")
		expect(VFXMath.Scale(budget.CullRadius + 1, false, budget) == 0, "beyond the cull radius nothing plays")
		expect(VFXMath.Scale(0, true, budget) == budget.ReduceScale, "Reduce Effects scales counts down")
		expect(VFXMath.Scale(budget.FullRadius + 1, true, budget) == budget.FarScale * budget.ReduceScale, "both stack")
	end)

	test("VFXMath.Count: rounds, keeps at least one particle while playing", function()
		expect(VFXMath.Count(10, 0.5) == 5, "half of ten")
		expect(VFXMath.Count(1, 0.25) == 1, "a core never vanishes")
		expect(VFXMath.Count(6, 0) == 0, "scale 0 plays nothing")
		expect(VFXMath.Count(0, 1) == 0, "an empty layer stays empty")
	end)

	test("VFXMath.Fit: trims bursts to the live-particle budget", function()
		expect(VFXMath.Fit(10, 0, 1500) == 10, "room for all")
		expect(VFXMath.Fit(10, 1495, 1500) == 5, "trimmed to the room left")
		expect(VFXMath.Fit(10, 1600, 1500) == 0, "over budget plays nothing")
	end)

	test("VFXMath.LayerOn: Reduce Effects skips secondary layers only", function()
		expect(VFXMath.LayerOn({ Secondary = true }, false), "secondary plays normally")
		expect(not VFXMath.LayerOn({ Secondary = true }, true), "secondary skipped when reduced")
		expect(VFXMath.LayerOn({}, true), "core always plays")
	end)

	-- The style guide's VFX rules, checked on every effect definition so a new effect cannot break them silently.
	for name, effect in Config.VFX.Effects do
		test("VFX " .. name .. " follows the style rules", function()
			expect(VFXMath.Total(effect) <= effect.Max, name .. ": more particles than its style-guide cap")
			expect(VFXMath.LastParticle(effect) <= effect.Life, name .. ": Life must cover every layer before reuse")
			expect(effect.Life <= 2.5, name .. ": longer than the Event timing class")
			local cores = 0
			for _, layer in effect.Layers do
				local label = name .. "." .. tostring(layer.Name)
				expect(type(layer.Name) == "string", label .. ": layers need a name")
				expect(Config.VFX.Textures[layer.Texture] ~= nil, label .. ": texture is not in the shared library")
				expect(layer.Lifetime[1] <= layer.Lifetime[2] and layer.Speed[1] <= layer.Speed[2], label .. ": min above max")
				expect(#layer.Size == 3, label .. ": Size is {start, peak, end}")
				expect(layer.Spread <= 30 or effect.AllAround, label .. ": directional effects keep SpreadAngle <= 30")
				expect(not layer.Area or effect.Area ~= nil, label .. ": Area layers need the effect's Area box")
				if (layer.Drag or 0) > 0 and layer.Speed[2] > 10 then
					expect(layer.Drag >= 2, label .. ": fast particles decelerate quickly (Drag)")
				end
				if not layer.Secondary then
					cores += 1
				end
			end
			expect(cores >= 1, name .. ": needs at least one core layer that survives Reduce Effects")
			if effect.Camera then
				expect(effect.Camera.FovPunch <= 4, name .. ": FOV punch is at most 4 degrees")
			end
		end)
	end
end
