local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local OfflineMath = require("../shared/OfflineMath")
local PrestigeMath = require("../shared/PrestigeMath")

return function(test, expect)
	test("ember gain formula", function()
		expect(PrestigeMath.EmbersGain("9e9") == BigNum.Zero)
		expect(PrestigeMath.EmbersGain("1e10") == BigNum.new(1))
		expect(PrestigeMath.EmbersGain("1.6e11") == BigNum.new(2)) -- 16^0.25 = 2
		expect(PrestigeMath.EmbersGain("1e50") == BigNum.new("1e10")) -- (1e40)^0.25
		expect(PrestigeMath.CanIgnite("1e10") and not PrestigeMath.CanIgnite("5e9"))
	end)
	test("ember effect is (1+E)^0.75", function()
		local m = PrestigeMath.EmberMult(15)
		expect(math.abs(BigNum.toNumber(m) - 8) < 1e-9) -- 16^0.75
	end)
	test("tree requirements and costs", function()
		expect(PrestigeMath.CanBuyNode("Kindling", {}, 1))
		expect(not PrestigeMath.CanBuyNode("SpriteSpark", {}, 100)) -- needs Kindling
		expect(PrestigeMath.CanBuyNode("SpriteSpark", { Kindling = 1 }, 3))
		expect(not PrestigeMath.CanBuyNode("SpriteSpark", { Kindling = 1 }, 2))
		expect(not PrestigeMath.CanBuyNode("Kindling", { Kindling = 1 }, 100)) -- already owned
		expect(not PrestigeMath.CanBuyNode("Nope", {}, 100))
	end)
	test("blaze is repeatable with scaling cost and needs Ember Echo", function()
		expect(not PrestigeMath.CanBuyNode("Blaze", {}, 1e9))
		local owned = { EmberEcho = 1 }
		expect(PrestigeMath.BlazeCost(0) == BigNum.new(10))
		expect(PrestigeMath.BlazeCost(3) == BigNum.new(270))
		expect(PrestigeMath.CanBuyNode("Blaze", owned, 10))
		expect(not PrestigeMath.CanBuyNode("Blaze", { EmberEcho = 1, Blaze = 3 }, 269))
	end)
	test("tree effects aggregate", function()
		local owned = {
			Kindling = 1,
			SpriteSpark = 1,
			Swarm = 1,
			AutoBank = 1,
			WarmStart = 1,
			DeepStart = 1,
			LongNap = 1,
			Keepsake = 1,
			ComboCap = 1,
		}
		local fx = PrestigeMath.TreeEffects(owned, BigNum.new(0))
		expect(fx.Sprites == 4 and fx.AutoBank and fx.StartDepth == 15 and fx.OfflineHours == 12)
		expect(fx.KeepItemStacks == 1 and fx.ComboCap == 5)
		expect(fx.GiftMult == BigNum.new(2))
		local echo = PrestigeMath.TreeEffects({ Kindling = 1, EmberEcho = 1, Blaze = 2 }, BigNum.new(1000))
		-- 2 * 1000^0.3 * 1.5^2
		expect(math.abs(BigNum.toNumber(echo.GiftMult) - 2 * 1000 ^ 0.3 * 2.25) < 1e-6)
	end)
	test("ignite resets the right things and keeps the rest", function()
		local data = Config.NewData()
		data.Currencies.Gifts = "5;12"
		data.Currencies.Gold = "3;4"
		data.Currencies.Tokens = "7;0"
		data.GiftUpgrades = { WrappingPaper = 30 }
		data.Items = { StrideBand = 3, Lodestone = 1 }
		data.Curses.Active = { "Minefield" }
		data.Enemies.Active = { "Wisp" }
		data.Stats.Depth = 40
		data.Stats.HighestDepth = 40
		data.Stats.HighestCurseWeight = 12
		data.Classes.Mastery.Runner = { Level = 5, Xp = 0 }
		local fx = PrestigeMath.TreeEffects({ WarmStart = 1, Keepsake = 1 }, BigNum.Zero)
		PrestigeMath.ApplyIgnite(data, BigNum.new(7), fx)
		expect(data.Currencies.Gifts == "0;0" and data.Currencies.Gold == "0;0")
		expect(BigNum.fromString(data.Currencies.Embers) == BigNum.new(7))
		expect(data.Currencies.Tokens == "7;0")
		expect(next(data.GiftUpgrades) == nil)
		expect(data.Items.StrideBand == 1 and data.Items.Lodestone == 1)
		expect(#data.Curses.Active == 0 and #data.Enemies.Active == 0)
		expect(data.Stats.Depth == 5 and data.Stats.HighestDepth == 40 and data.Stats.HighestCurseWeight == 12)
		expect(data.Classes.Mastery.Runner.Level == 5)
		expect(data.Stats.Ignites == 1)
	end)
	test("offline earnings: 25% of idle rate, capped, with a minimum away time", function()
		local rate = OfflineMath.IdleRate(BigNum.new(10), 4, true) -- 10 * 4 * 0.5 * 0.5 = 10/s
		expect(rate == BigNum.new(10))
		expect(OfflineMath.IdleRate(BigNum.new(10), 4, false) == BigNum.Zero)
		expect(OfflineMath.IdleRate(BigNum.new(10), 0, true) == BigNum.Zero)
		local cap = OfflineMath.CapSeconds(8, false)
		local amount, paid = OfflineMath.Earnings(rate, 3600, cap)
		expect(amount == BigNum.new(9000) and paid == 3600) -- 10 * 3600 * 0.25
		amount, paid = OfflineMath.Earnings(rate, 100 * 3600, cap)
		expect(paid == 8 * 3600)
		expect(select(2, OfflineMath.Earnings(rate, 30, cap)) == 0)
		expect(OfflineMath.CapSeconds(8, true) == 24 * 3600)
		expect(OfflineMath.CapSeconds(12, false) == 12 * 3600)
	end)

	test("ascend shard formula", function()
		expect(PrestigeMath.ShardsGain(0) == 0 and PrestigeMath.ShardsGain(299) == 0)
		expect(PrestigeMath.ShardsGain(300) == 1)
		expect(PrestigeMath.ShardsGain(600) == 8)
		expect(PrestigeMath.ShardsGain(1500) == 125)
	end)
	test("shard effect and tree powers combine", function()
		local fx = PrestigeMath.ShardTreeEffects({}, BigNum.Zero)
		expect(fx.Pow == 1 and fx.SpriteValue == 0.5)
		local shards = BigNum.new(99)
		expect(math.abs(PrestigeMath.ShardPow(shards) - 1.04) < 1e-9) -- 1 + 0.02 * log10(100)
		local owned = { Power1 = 1, Power2 = 1, Fracture = 2, SpriteLord = 1, SafeCollapse = 1 }
		fx = PrestigeMath.ShardTreeEffects(owned, shards)
		expect(math.abs(fx.Pow - 1.02 * 1.01 * 1.04) < 1e-9)
		expect(fx.SpriteValue == 1 and fx.SafeCollapse)
	end)
	test("shard node rules", function()
		expect(PrestigeMath.CanBuyShardNode("Remembrance", {}, 1))
		expect(not PrestigeMath.CanBuyShardNode("Power2", {}, 1e6)) -- needs Power I
		expect(PrestigeMath.CanBuyShardNode("Power2", { Power1 = 1 }, 200))
		expect(PrestigeMath.FractureCost(0) == BigNum.new(5) and PrestigeMath.FractureCost(2) == BigNum.new(80))
		expect(not PrestigeMath.CanBuyShardNode("Fracture", { Fracture = 2 }, 79))
	end)
	test("ascend resets embers unless Remembrance", function()
		local function fresh()
			local d = Config.NewData()
			d.Currencies.Embers = "5;2"
			d.Trees.Embers = { Kindling = 1 }
			d.Stats.Ignites = 3
			d.Stats.AscendPeakLog = 400
			return d
		end
		local d = fresh()
		PrestigeMath.ApplyAscend(d, 8, PrestigeMath.ShardTreeEffects({}, BigNum.Zero))
		expect(d.Currencies.Embers == "0;0" and next(d.Trees.Embers) == nil)
		expect(BigNum.fromString(d.Currencies.Shards) == BigNum.new(8))
		expect(d.Stats.Ascensions == 1 and d.Stats.Ignites == 3 and d.Stats.AscendPeakLog == 0)
		d = fresh()
		PrestigeMath.ApplyAscend(d, 1, PrestigeMath.ShardTreeEffects({ Remembrance = 1 }, BigNum.Zero))
		expect(d.Trees.Embers.Kindling == 1 and BigNum.fromString(d.Currencies.Embers) == BigNum.new(500))
	end)

	test("rupture null formula and shard power", function()
		expect(PrestigeMath.NullGain(0) == 0 and PrestigeMath.NullGain(1e4) == 0) -- log10(1e4)=4, minus 4 = 0
		expect(PrestigeMath.NullGain(1e5) == 1)
		expect(PrestigeMath.NullGain(1e7) == 3)
		expect(PrestigeMath.ShardsGainWithNull(600, 0) == 8)
		expect(PrestigeMath.ShardsGainWithNull(600, 10) == 64) -- 8 ^ 2
		expect(PrestigeMath.ShardsGainWithNull(100, 10) == 0) -- below one Shard stays zero
	end)
	test("rupture wipes shards and both trees but keeps null", function()
		local d = Config.NewData()
		d.Currencies.Shards = "7;1"
		d.Currencies.Embers = "3;2"
		d.Currencies.Null = "2;0"
		d.Trees.Shards = { Remembrance = 1 }
		d.Trees.Embers = { Kindling = 1 }
		d.Stats.Ascensions = 4
		d.Stats.RupturePeakLog = 2e5
		PrestigeMath.ApplyRupture(d, 3)
		expect(d.Currencies.Shards == "0;0" and d.Currencies.Embers == "0;0")
		expect(next(d.Trees.Shards) == nil and next(d.Trees.Embers) == nil)
		expect(BigNum.fromString(d.Currencies.Null) == BigNum.new(5))
		expect(d.Stats.Ascensions == 4 and d.Stats.Ruptures == 1 and d.Stats.RupturePeakLog == 0)
	end)
end
