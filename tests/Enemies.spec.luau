local Config = require("../shared/Config")
local CurseMath = require("../shared/CurseMath")
local EnemyLogic = require("../shared/EnemyLogic")
local AltarLogic = require("../shared/AltarLogic")
local BigNum = require("../shared/BigNum")
local OfferLogic = require("../shared/OfferLogic")
local Random = require("./RandomShim")

return function(test, expect)
	test("enemies unlock by depth", function()
		expect(#EnemyLogic.Available(3) == 0)
		expect(#EnemyLogic.Available(4) == 1)
		expect(#EnemyLogic.Available(20) == 4)
	end)
	test("speed and count scale then cap", function()
		expect(EnemyLogic.SpeedMult(10) == 1.1)
		expect(EnemyLogic.SpeedMult(500) == 2)
		expect(EnemyLogic.Count(1) == 1)
		expect(EnemyLogic.Count(30) == 3)
		expect(EnemyLogic.Count(1000) == 6)
		expect(EnemyLogic.Count(1000, 2) == 8) -- curses can exceed the cap
		expect(EnemyLogic.Count(30, 0, 1.5) == 5) -- Hungry Void
	end)
	test("fair spawning: away from the hub, fewer on small plots", function()
		local safe = Config.EnemyScaling.SpawnSafeRadius
		local pool = EnemyLogic.SpawnPool({ 10, safe + 5, safe - 1, safe + 20 })
		expect(#pool == 2 and pool[1] == 2 and pool[2] == 4, "only tiles past the safe radius")
		local tiny = EnemyLogic.SpawnPool({ 10, 25, 25, 5 })
		expect(#tiny == 2 and tiny[1] == 2 and tiny[2] == 3, "a tiny plot falls back to its farthest tiles")
		expect(#EnemyLogic.SpawnPool({}) == 0)
		expect(EnemyLogic.PlotCap(1) == 1 and EnemyLogic.PlotCap(4) == 1 and EnemyLogic.PlotCap(5) == 2)
	end)
	test("moving enemies stay out of the hub", function()
		local x, z = EnemyLogic.KeepOut(3, 4, 0, 0, 10)
		expect(math.abs(x - 6) < 1e-9 and math.abs(z - 8) < 1e-9, "pushed to the edge along its direction")
		x, z = EnemyLogic.KeepOut(30, 0, 0, 0, 10)
		expect(x == 30 and z == 0, "outside is untouched")
		x, z = EnemyLogic.KeepOut(0, 0, 0, 0, 10)
		expect(x == 10 and z == 0, "dead centre still gets out")
	end)
	test("survivor multiplier", function()
		expect(math.abs(EnemyLogic.SurvivorMult(2) - 1.21) < 1e-9)
	end)
	test("hit outcomes follow the penalty table", function()
		local wisp = EnemyLogic.Hit("Wisp", true)
		expect(wisp.Combo and not wisp.Respawn and not wisp.LoseCollapseGold)
		local mine = EnemyLogic.Hit("Mine", false)
		expect(mine.Knockback and not mine.Combo)
		local echoGather = EnemyLogic.Hit("Echo", false)
		expect(echoGather.Respawn and echoGather.Combo and not echoGather.LoseCollapseGold)
		expect(EnemyLogic.Hit("Echo", true).LoseCollapseGold)
	end)
	test("wisp moves toward target without overshooting", function()
		local x, z = EnemyLogic.WispStep(0, 0, 10, 0, 6, 1)
		expect(x == 6 and z == 0)
		x, z = EnemyLogic.WispStep(9, 0, 10, 0, 6, 1)
		expect(x == 10)
	end)
	test("mine arms after 1 second", function()
		expect(not EnemyLogic.MineArmed(0.5) and EnemyLogic.MineArmed(1))
	end)
	test("state machine runs the telegraph cycle", function()
		local m = EnemyLogic.NewMachine({ Telegraph = 1, Act = 0.5, Cooldown = 1 })
		expect(EnemyLogic.Update(m, 5, false) == nil and m.State == "Idle")
		expect(EnemyLogic.Update(m, 0.1, true) == "Telegraph")
		expect(EnemyLogic.Update(m, 0.5, true) == nil)
		expect(EnemyLogic.Update(m, 0.6, true) == "Act")
		expect(EnemyLogic.Update(m, 0.5, true) == "Cooldown")
		expect(EnemyLogic.Update(m, 1, true) == "Idle")
	end)
	test("echo replays the path 4 seconds behind", function()
		local r = EnemyLogic.NewRecorder(4)
		for t = 0, 10, 0.5 do
			EnemyLogic.Record(r, t, t * 2, 0)
		end
		local x = EnemyLogic.Replay(r, 10)
		expect(x and math.abs(x - 12) < 1e-6, tostring(x)) -- player was at t=6 -> x=12
		expect(EnemyLogic.Replay(EnemyLogic.NewRecorder(4), 1) == nil)
	end)

	test("curse weight, rewards and permanent bonus", function()
		local active = { "Minefield", "QuickRot", "HungryVoid" }
		expect(CurseMath.TotalWeight(active) == 8)
		local m = CurseMath.Multipliers(active)
		expect(m.Gifts == 5 and m.Gold == 1.75)
		expect(math.abs(CurseMath.WeightBonus(50).m * 10 ^ CurseMath.WeightBonus(50).e - 117.39) < 0.01)
		expect(CurseMath.CollapseTimeMult({ "QuickRot" }) == 0.6)
		expect(CurseMath.EnemyCountMult(active) == 1.5)
		expect(CurseMath.GoldenRequirement({ "Encore" }) == 0.4)
		expect(CurseMath.MineShare({}) == 0)
		local all = CurseMath.Multipliers({ "LiarsCounter" })
		expect(all.Gifts == 1.5 and all.Gold == 1.5)
	end)
	test("curse weight 100 gives about x13,780", function()
		local b = CurseMath.WeightBonus(100)
		expect(math.abs(b.m * 10 ^ b.e - 13780.6) < 1)
	end)
	test("curse offers are due on schedule, deterministic, never repeat active", function()
		local data = { Active = { "HeavyAir" }, NextOfferDepth = 5 }
		expect(OfferLogic.CurseOffer(data, 4, 1) == nil)
		local a, b = OfferLogic.CurseOffer(data, 5, 99), OfferLogic.CurseOffer(data, 5, 99)
		expect(a and #a.Options == 3 and a.Skippable)
		expect(table.concat(a.Options, ",") == table.concat(b.Options, ","))
		expect(not table.find(a.Options, "HeavyAir"))
	end)
	test("enemy offers pick one of two, not skippable", function()
		local data = { Active = {}, NextOfferDepth = 5 }
		local o = OfferLogic.EnemyOffer(data, 5, 7) -- Wisp + Mine unlocked
		expect(o and #o.Options == 2 and not o.Skippable)
		expect(OfferLogic.EnemyOffer(data, 3, 7) == nil)
		expect(OfferLogic.EnemyOffer({ Active = { "Wisp", "Mine" }, NextOfferDepth = 4 }, 5, 7) == nil)
	end)
	test("offer choices are validated", function()
		local o = { Kind = "Curse", Options = { "HeavyAir", "Encore" }, Skippable = true, Depth = 5 }
		expect(OfferLogic.IsValidChoice(o, "Encore") and OfferLogic.IsValidChoice(o, nil))
		expect(not OfferLogic.IsValidChoice(o, "Minefield"))
		o.Skippable = false
		expect(not OfferLogic.IsValidChoice(o, nil))
	end)

	test("greater curses offered every 25 depth, brutal, weight 10", function()
		local data = { Active = {}, NextGreaterDepth = 25 }
		expect(OfferLogic.GreaterOffer(data, 24) == nil)
		local o = OfferLogic.GreaterOffer(data, 25)
		expect(o and o.Kind == "Greater" and #o.Options == 3 and o.Skippable)
		expect(Config.Curses.GlassSoul.Weight == 10 and CurseMath.OneHitKills({ "GlassSoul" }))
		expect(CurseMath.TotalWeight({ "CrumblingGround", "Minefield" }) == 13)
		expect(CurseMath.Multipliers({ "CrumblingGround" }).Gifts == 10)
		expect(CurseMath.Multipliers({ "GlassSoul" }).Gold == 10)
		expect(CurseMath.SpawnIntervalMult({ "StarvedVoid" }) == 2.5 and CurseMath.GatherTilesFall({ "CrumblingGround" }))
		expect(OfferLogic.NextGreaterDepth(25) == 50)
		data.Active = { "CrumblingGround", "GlassSoul", "StarvedVoid" }
		expect(OfferLogic.GreaterOffer(data, 25) == nil)
	end)
	test("altar roll respects depth gate and chance", function()
		local rng = Random.new(5)
		expect(AltarLogic.Roll(rng, 9, "") == nil)
		local hits = 0
		for i = 1, 400 do
			if AltarLogic.Roll(Random.new(i), 12, "Ward") then
				hits += 1
			end
		end
		expect(hits > 60 and hits < 140, tostring(hits)) -- about 25% of 400
		for i = 1, 200 do
			expect(AltarLogic.Roll(Random.new(i), 30, "") ~= "Mirror") -- nothing to mirror yet
		end
	end)
	test("altar costs and rules", function()
		local gv = BigNum.new(100)
		expect(AltarLogic.Cost("Fortune", BigNum.new(1000), gv, 10) == BigNum.Zero)
		expect(AltarLogic.Cost("Greed", BigNum.new(1000), gv, 10) == BigNum.new(100))
		expect(AltarLogic.Cost("Ward", BigNum.new(1000), gv, 10) == BigNum.new(500))
		expect(AltarLogic.Cost("Ward", BigNum.new(1000), gv, 50) == BigNum.new(1500)) -- scales with Depth
		expect(AltarLogic.Cost("Cleansing", BigNum.new(1000), gv, 10) == BigNum.new(4000))
		expect(AltarLogic.CurseToCleanse({ "HeavyAir", "Minefield", "QuickRot" }) == "Minefield")
		expect(AltarLogic.CurseToCleanse({}) == nil)
		expect(AltarLogic.Resolve("Mirror", "Greed") == "Greed" and AltarLogic.Resolve("Mirror", "") == nil)
		expect(AltarLogic.Resolve("Ward", "Greed") == "Ward")
	end)

	test("altar of passage exists, costs gold that scales with depth, and can be mirrored", function()
		expect(Config.Altars.Passage and table.find(Config.AltarOrder, "Passage"))
		local gv = BigNum.new(100)
		expect(AltarLogic.Cost("Passage", BigNum.new(1e6), gv, 10) == BigNum.new(1000)) -- 10 golden gifts
		expect(AltarLogic.Cost("Passage", BigNum.new(1e6), gv, 50) == BigNum.new(3000)) -- scales with Depth
		expect(AltarLogic.Resolve("Mirror", "Passage") == "Passage")
		local seen = false
		for i = 1, 600 do
			if AltarLogic.Roll(Random.new(i), 30, "") == "Passage" then
				seen = true
			end
		end
		expect(seen, "passage should be rollable")
	end)
end
