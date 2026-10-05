-- TutorialSteps: the first-3-minutes script from the design doc, as data. Each step shows `Text` until its
-- `Done` predicate is true. `Arrow` steps also point at the nearest gift. Tips show once per unlock.
-- State is a plain table read from ClientState: { Gifts, GiftUpgrades, Round, Enemies, Curses, Highest, Trees, TotalGifts }.

local BigNum = require(script.Parent.BigNum)
local Config = require(script.Parent.Config)
local PrestigeMath = require(script.Parent.PrestigeMath)
local UpgradeMath = require(script.Parent.UpgradeMath)

local TutorialSteps = {}

local function anyUpgrade(s): boolean
	for _, level in s.GiftUpgrades do
		if level > 0 then
			return true
		end
	end
	return false
end

local function canAffordFirst(s): boolean
	local gifts = s.Gifts or BigNum.Zero
	local cheapest = UpgradeMath.Cost(Config.GiftUpgradesById.WrappingPaper, s.GiftUpgrades.WrappingPaper or 0)
	return BigNum.atLeast(gifts, cheapest)
end

-- Ordered, one at a time.
TutorialSteps.Sequence = {
	{
		Id = "Collect",
		Text = "Walk into gifts to collect them.",
		Arrow = true,
		Done = function(s)
			return BigNum.sign(s.TotalGifts or BigNum.Zero) > 0
		end,
	},
	{
		Id = "Upgrade",
		Text = "You can afford an upgrade! Buy Wrapping Paper on the right.",
		Ready = canAffordFirst,
		Done = anyUpgrade,
	},
	{
		Id = "Beacon",
		Text = "The plot is collapsing! Grab the golden gifts, then run to the glowing beacon to bank before you fall.",
		Ready = function(s)
			return s.Round ~= nil and s.Round.Phase == "Collapsing"
		end,
		Done = function(s)
			return s.Round ~= nil and s.Round.Phase ~= "Collapsing" and s.Round.Phase ~= "Gathering"
		end,
	},
}

-- One-time tips, shown the first time the matching system appears.
TutorialSteps.Tips = {
	{
		Id = "TipEnemy",
		Text = "An enemy joined your plot. Hits cost combo or a respawn, never your saved progress.",
		When = function(s)
			return #s.Enemies.Active > 0
		end,
	},
	{
		Id = "TipCurse",
		Text = "Curses are optional: more danger, bigger multipliers. Skip any you don't want.",
		When = function(s)
			return #s.Curses.Active > 0
		end,
	},
	{
		Id = "TipSurge",
		Text = "Every gift gives you a SURGE of speed. Chain pickups without stopping to stay fast.",
		When = function(s)
			return s.Highest >= 2
		end,
	},
	{
		Id = "TipSlide",
		Text = "Run at full speed, then hold SHIFT (or C / controller B / the Slide button) to SLIDE: a burst past top speed. Steer to carve, grab gifts to keep it going, jump to slide-hop.",
		When = function(s)
			return s.Highest >= 3
		end,
	},
	{
		Id = "TipItems",
		Text = "Items unlock by Depth. Press Q to open the Items menu and spend Gold.",
		When = function(s)
			return s.Highest >= 3
		end,
	},
	{
		Id = "TipIgnite",
		Text = "Ignite is ready! Press Q > Embers to reset for Embers and come back much faster.",
		When = function(s)
			return PrestigeMath.CanIgnite(s.TotalGifts or BigNum.Zero)
		end,
	},
	{
		Id = "TipSprites",
		Text = "Gift Sprites will collect gifts for you, even while you are away.",
		When = function(s)
			return (s.Trees.Embers.SpriteSpark or 0) > 0
		end,
	},
}

export type Prompt = { Id: string, Text: string?, Arrow: boolean, Complete: boolean, IsTip: boolean }

-- What the tutorial should do right now: show a step, mark a finished step complete, or show a tip.
-- `completed` is the saved { [id] = true } table. Returns nil when there is nothing to show.
function TutorialSteps.Next(s, completed: { [string]: boolean }): Prompt?
	for _, step in TutorialSteps.Sequence do
		if not completed[step.Id] then
			if step.Done(s) then
				return { Id = step.Id, Text = nil, Arrow = false, Complete = true, IsTip = false }
			end
			if not step.Ready or step.Ready(s) then
				return { Id = step.Id, Text = step.Text, Arrow = step.Arrow == true, Complete = false, IsTip = false }
			end
			break -- later steps wait for earlier ones
		end
	end
	for _, tip in TutorialSteps.Tips do
		if not completed[tip.Id] and tip.When(s) then
			return { Id = tip.Id, Text = tip.Text, Arrow = false, Complete = false, IsTip = true }
		end
	end
	return nil
end

return TutorialSteps
