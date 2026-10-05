local BigNum = require("../shared/BigNum")
local Config = require("../shared/Config")
local OfferLogic = require("../shared/OfferLogic")
local TrialMath = require("../shared/TrialMath")

local function freshData()
	local d = Config.NewData()
	d.Trees.Shards.Trialbound = 1
	d.Currencies.Gifts = BigNum.toString(BigNum.new("5e20"))
	d.Currencies.Gold = BigNum.toString(BigNum.new(777))
	d.GiftUpgrades = { WrappingPaper = 40 }
	d.Items = { StrideBand = 3 }
	d.Stats.Depth = 55
	d.Stats.HighestDepth = 60
	d.Stats.TotalGifts = BigNum.toString(BigNum.new("1e30"))
	d.Stats.HighestCurseWeight = 9
	d.Curses.Active = { "Minefield" }
	d.Curses.NextOfferDepth = 60
	d.Enemies.Active = { "Wisp" }
	return d
end

return function(test, expect)
	test("ten trials with valid curses, rising targets and a reward each", function()
		expect(#Config.Trials == 10)
		local lastTarget = 0
		for _, trial in Config.Trials do
			expect(trial.Target > lastTarget, trial.Id .. " target should rise")
			lastTarget = trial.Target
			expect(#trial.Curses >= 1 and trial.Reward.Kind and trial.Reward.Value)
			for _, curse in trial.Curses do
				expect(Config.Curses[curse] ~= nil, "unknown curse " .. curse)
			end
			expect(TrialMath.TotalWeight(trial.Id) > 0)
		end
	end)

	test("needs the Trialbound node and no trial already running", function()
		local d = Config.NewData()
		expect(not TrialMath.CanStart(d, "Trial1"))
		d.Trees.Shards.Trialbound = 1
		expect(TrialMath.CanStart(d, "Trial1"))
		expect(not TrialMath.CanStart(d, "Nope"))
		TrialMath.Start(d, "Trial1")
		expect(not TrialMath.CanStart(d, "Trial2"))
	end)

	test("starting gives a clean run under the fixed curses", function()
		local d = freshData()
		TrialMath.Start(d, "Trial3")
		expect(TrialMath.IsActive(d))
		expect(d.Stats.Depth == 1 and d.Currencies.Gifts == "0;0" and d.Currencies.Gold == "0;0")
		expect(next(d.GiftUpgrades) == nil and next(d.Items) == nil)
		expect(#d.Curses.Active == 2 and d.Curses.Active[1] == "QuickRot")
		expect(#d.Enemies.Active == 0)
		expect(
			d.Curses.NextOfferDepth >= 1e9 and d.Enemies.NextOfferDepth >= 1e9 and d.Curses.NextOfferDepth ~= math.huge,
			"no offers inside a trial, and the value must be savable"
		)
	end)

	test("abandoning restores every field exactly", function()
		local d = freshData()
		TrialMath.Start(d, "Trial3")
		d.Currencies.Gifts = "9;9"
		d.GiftUpgrades.WrappingPaper = 5
		d.Stats.Depth = 7
		d.Stats.TotalGifts = "1;50"
		TrialMath.Abandon(d)
		expect(not TrialMath.IsActive(d))
		expect(BigNum.fromString(d.Currencies.Gifts) == BigNum.new("5e20"))
		expect(BigNum.fromString(d.Currencies.Gold) == BigNum.new(777))
		expect(d.GiftUpgrades.WrappingPaper == 40 and d.Items.StrideBand == 3)
		expect(d.Stats.Depth == 55 and d.Stats.HighestDepth == 60 and d.Stats.HighestCurseWeight == 9)
		expect(BigNum.fromString(d.Stats.TotalGifts) == BigNum.new("1e30"))
		expect(#d.Curses.Active == 1 and d.Curses.Active[1] == "Minefield" and d.Curses.NextOfferDepth == 60)
		expect(d.Enemies.Active[1] == "Wisp")
		expect(not d.Trials.Done.Trial3)
	end)

	test("the snapshot is a copy: trial changes never leak into it", function()
		local d = freshData()
		TrialMath.Start(d, "Trial1")
		d.Trials.Active.Snapshot.GiftUpgrades.WrappingPaper = 40
		d.GiftUpgrades.WrappingPaper = 999
		TrialMath.Abandon(d)
		expect(d.GiftUpgrades.WrappingPaper == 40)
	end)

	test("winning restores progress, records the trial and reports first-time", function()
		local d = freshData()
		TrialMath.Start(d, "Trial2")
		expect(not TrialMath.IsComplete("Trial2", 9) and TrialMath.IsComplete("Trial2", 10))
		local trial, first = TrialMath.Complete(d)
		expect(trial.Id == "Trial2" and first)
		expect(d.Trials.Done.Trial2 and not TrialMath.IsActive(d))
		expect(d.Stats.Depth == 55)
		TrialMath.Start(d, "Trial2")
		local _, again = TrialMath.Complete(d)
		expect(not again, "a second win must not count as first")
	end)

	test("rewards add up", function()
		local fx = TrialMath.Effects({})
		expect(fx.GiftPow == 1 and fx.ItemCap == 0 and fx.CurseOptions == 0)
		fx = TrialMath.Effects({ Trial1 = true, Trial2 = true, Trial3 = true, Trial5 = true, Trial4 = true })
		expect(fx.ItemCap == 2 and fx.CurseOptions == 1)
		expect(math.abs(fx.GiftPow - 1.02 * 1.02) < 1e-12)
		local all = {}
		for _, t in Config.Trials do
			all[t.Id] = true
		end
		fx = TrialMath.Effects(all)
		expect(fx.ItemCap == 3 and fx.CurseOptions == 2 and math.abs(fx.GiftPow - 1.02 ^ 4 * 1.03) < 1e-9)
	end)

	test("item cap bonus raises only stackable items", function()
		local fx = TrialMath.Effects({ Trial1 = true })
		local stride = TrialMath.ItemDef(Config.ItemsById.StrideBand, fx)
		expect(stride.MaxLevel == Config.ItemsById.StrideBand.MaxLevel + 1)
		expect(Config.ItemsById.StrideBand.MaxLevel == 3, "the base definition must not be modified")
		expect(TrialMath.ItemDef(Config.ItemsById.SpringBoots, fx).MaxLevel == 1, "single-stack items stay single")
	end)

	test("an extra curse option widens curse offers", function()
		local data = { Active = {}, NextOfferDepth = 5 }
		local base = OfferLogic.CurseOffer(data, 5, 1)
		local more = OfferLogic.CurseOffer(data, 5, 1, 4)
		expect(#base.Options == 3 and #more.Options == 4)
	end)

	test("every reward kind has readable text", function()
		for _, t in Config.Trials do
			expect(#TrialMath.RewardText(t.Reward) > 5)
		end
	end)

	test("weekly curses: three distinct normal curses, same for everyone, change by week", function()
		local a, b = TrialMath.WeeklyCurses(2900), TrialMath.WeeklyCurses(2900)
		expect(#a == 3 and table.concat(a, ",") == table.concat(b, ","))
		expect(a[1] ~= a[2] and a[2] ~= a[3] and a[1] ~= a[3])
		for _, c in a do
			expect(Config.Curses[c] and not Config.Curses[c].Greater)
		end
		local different = false
		for w = 2901, 2920 do
			if table.concat(TrialMath.WeeklyCurses(w), ",") ~= table.concat(a, ",") then
				different = true
			end
		end
		expect(different, "the set should rotate")
		expect(TrialMath.WeekNumber(604800 * 5 + 10) == 5)
	end)

	test("weekly run: score is the deepest cleared depth; restore keeps real progress; personal best", function()
		local d = freshData()
		TrialMath.StartWeekly(d, 2900)
		expect(TrialMath.IsActive(d) and TrialMath.IsWeekly(d) and d.Stats.Depth == 1)
		expect(#d.Curses.Active == 3)
		TrialMath.RecordWeekly(d, 2) -- banked into 2 = cleared depth 1
		TrialMath.RecordWeekly(d, 6)
		TrialMath.RecordWeekly(d, 4) -- a lower one never lowers the score
		local score, week, improved = TrialMath.FinishWeekly(d)
		expect(score == 5 and week == 2900 and improved)
		expect(d.Stats.Depth == 55 and d.GiftUpgrades.WrappingPaper == 40 and not TrialMath.IsActive(d))
		expect(d.Trials.WeeklyBest.Score == 5 and d.Trials.WeeklyBest.Week == 2900)
		TrialMath.StartWeekly(d, 2900)
		TrialMath.RecordWeekly(d, 3)
		local s2, _, again = TrialMath.FinishWeekly(d)
		expect(s2 == 2 and not again, "a worse run is not a new best")
		TrialMath.StartWeekly(d, 2901)
		TrialMath.RecordWeekly(d, 3)
		local _, _, newWeek = TrialMath.FinishWeekly(d)
		expect(newWeek, "a new week resets the personal best")
		expect(TrialMath.WeeklyTokens(5) == 10)
	end)
end
