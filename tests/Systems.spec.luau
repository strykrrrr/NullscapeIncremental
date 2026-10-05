local BigNum = require("../shared/BigNum")
local BadgeLogic = require("../shared/BadgeLogic")
local Config = require("../shared/Config")
local EventMath = require("../shared/EventMath")
local GiftMath = require("../shared/GiftMath")
local PartyMath = require("../shared/PartyMath")

return function(test, expect)
	test("rare golden chance: 0.5% base, Golden Touch and Ignites raise it", function()
		expect(GiftMath.RareGoldenChance(1, 0) == 0.005)
		expect(math.abs(GiftMath.RareGoldenChance(2, 0) - 0.01) < 1e-12)
		expect(math.abs(GiftMath.RareGoldenChance(1, 5) - 0.0075) < 1e-12)
		expect(GiftMath.RareGoldenChance(1e6, 0) == 1)
	end)
	test("tile weights favour ice for gifts and gilded for golden", function()
		expect(GiftMath.TileWeight("Ice", false) == 1.5 and GiftMath.TileWeight("Plain", false) == 1)
		expect(GiftMath.TileWeight("Gilded", true) == 3 and GiftMath.TileWeight("Plain", true) == 1)
		expect(GiftMath.Pick({ 1, 1, 2 }, 0) == 1 and GiftMath.Pick({ 1, 1, 2 }, 0.99) == 3 and GiftMath.Pick({ 1, 1, 2 }, 0.3) == 2)
	end)

	local function data()
		local d = Config.NewData()
		return d
	end
	test("badges derive from saved data", function()
		local d = data()
		expect(#BadgeLogic.Evaluate(d) == 0)
		d.Stats.Banked = 1
		d.Stats.HighestDepth = 30
		local earned = BadgeLogic.Evaluate(d)
		local ids = {}
		for _, b in earned do ids[b.Id] = true end
		expect(ids.FirstLight and ids.Deep25 and not ids.Deep50)
		expect(BadgeLogic.Award(d, earned) == 10 + 25)
		expect(#BadgeLogic.Evaluate(d) == 0) -- no double awards
	end)
	test("exile badge needs depth 100 with 5 curses; collector uses lifetime peak", function()
		local d = data()
		d.Stats.HighestDepth = 100
		d.Curses.Active = { "A", "B", "C", "D" }
		local function has(id)
			for _, b in BadgeLogic.Evaluate(d) do if b.Id == id then return true end end
			return false
		end
		expect(not has("Exile"))
		table.insert(d.Curses.Active, "E")
		expect(has("Exile"))
		d.Stats.TotalGifts = BigNum.toString(BigNum.new("1e120"))
		expect(has("Collector100") and not has("Collector1e3"))
		d.Stats.TotalGifts = "0;0"
		d.Stats.PeakGiftsLog = 5000
		expect(has("Collector1e3"))
	end)
	test("golden rush runs 60 s of every 15 min", function()
		expect(EventMath.RushActive(0) and EventMath.RushActive(59))
		expect(not EventMath.RushActive(60) and not EventMath.RushActive(899))
		expect(EventMath.RushActive(900))
		expect(EventMath.SecondsToNextRush(100) == 800 and EventMath.SecondsToNextRush(10) == 0)
		expect(EventMath.RushSecondsLeft(15) == 45)
	end)
	test("community goals advance and report progress", function()
		local n, frac = EventMath.GoalState(0)
		expect(n == 0 and frac == 0)
		n, frac = EventMath.GoalState(5000 + 12500 / 2)
		expect(n == 1 and math.abs(frac - 0.5) < 1e-9)
	end)
	test("daily reward streak rules", function()
		expect(EventMath.NextDailyDay(0, 0, 100) == 1) -- first ever
		expect(EventMath.NextDailyDay(100, 3, 100) == nil) -- already claimed
		expect(EventMath.NextDailyDay(99, 3, 100) == 4) -- continues
		expect(EventMath.NextDailyDay(90, 6, 100) == 1) -- missed days restart
		expect(EventMath.NextDailyDay(99, 7, 100) == 1) -- wraps after day 7
	end)
	test("daily quests: three distinct, deterministic per day", function()
		local a, b = EventMath.DailyQuests(20000), EventMath.DailyQuests(20000)
		expect(#a == 3 and a[1].Text == b[1].Text)
		expect(a[1].Id ~= a[2].Id and a[2].Id ~= a[3].Id and a[1].Id ~= a[3].Id)
		for day = 20000, 20100 do
			local q = EventMath.DailyQuests(day)
			expect(#q == 3 and q[1].Target > 0)
		end
	end)
	test("party bonuses match the design table", function()
		expect(PartyMath.BonusMult(1) == 1 and PartyMath.BonusMult(2) == 1.25 and PartyMath.BonusMult(4) == 1.75)
		expect(math.abs(PartyMath.QuotaMult(3) - 2.56) < 1e-9)
		expect(PartyMath.GoldenMult(3) == 2)
		expect(PartyMath.GuestGainsDepth(50, 41) and not PartyMath.GuestGainsDepth(50, 39))
		expect(PartyMath.CanRevive(8) and not PartyMath.CanRevive(8.5))
		expect(PartyMath.CanJoin(3) and not PartyMath.CanJoin(4))
	end)
end
