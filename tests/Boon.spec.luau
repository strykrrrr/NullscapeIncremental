local BoonMath = require("../shared/BoonMath")
local Config = require("../shared/Config")

local function lcg(seed)
	local s = seed
	return function()
		s = (s * 1664525 + 1013904223) % 4294967296
		return s / 4294967296
	end
end

return function(test, expect)
	test("boons: every boon has a real slot, a known rarity and one value per level", function()
		local slots = {}
		for _, slot in Config.BoonSlots do
			slots[slot] = true
		end
		for id, def in Config.Boons do
			expect(slots[def.Slot], id .. " slot")
			expect(Config.BoonRarity[def.Rarity] ~= nil, id .. " rarity")
			expect(#def.Value == Config.BoonMaxLevel, id .. " levels")
			expect(string.find(BoonMath.Text(id, 1), "{value}", 1, true) == nil, id .. " text")
		end
	end)

	test("boons: one per slot; the same boon levels up, another replaces it, maxed stays put", function()
		local slots = BoonMath.NewSlots()
		expect(BoonMath.Take(slots, "Tailwind") == "New")
		expect(BoonMath.Take(slots, "Tailwind") == "LevelUp" and BoonMath.Value(slots, "Tailwind") == 0.7)
		expect(BoonMath.Take(slots, "Kickoff") == "Replace", "same slot, other boon")
		expect(BoonMath.Value(slots, "Tailwind") == nil and BoonMath.Value(slots, "Kickoff") == 4)
		BoonMath.Take(slots, "Kickoff")
		BoonMath.Take(slots, "Kickoff")
		expect(BoonMath.Take(slots, "Kickoff") == nil, "maxed")
		local preview = BoonMath.Preview(slots, "SparkTrail")
		expect(preview.Level == 1 and preview.Replaces == "Kickoff")
		local filled = 0
		for _ in slots do
			filled += 1
		end
		expect(filled == 1)
	end)

	test("boons: offers are distinct, skip maxed boons, respect the elite floor, and are deterministic", function()
		local slots = BoonMath.NewSlots()
		for _ = 1, 3 do
			BoonMath.Take(slots, "Magnet")
		end
		for seed = 1, 200 do
			local offers = BoonMath.Offer(slots, lcg(seed))
			expect(#offers == Config.BoonOffer)
			local seen = {}
			for _, o in offers do
				expect(not seen[o.Id], "duplicate offer")
				expect(o.Id ~= "Magnet", "maxed boon offered")
				seen[o.Id] = true
			end
			for _, o in BoonMath.Offer(slots, lcg(seed), 3, "Rare") do
				expect(Config.Boons[o.Id].Rarity ~= "Common", "elite offers are rare or better")
			end
		end
		local a, b = BoonMath.Offer(slots, lcg(7)), BoonMath.Offer(slots, lcg(7))
		expect(a[1].Id == b[1].Id and a[3].Id == b[3].Id, "same seed, same offer")
	end)
end
