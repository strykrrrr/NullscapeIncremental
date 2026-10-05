-- BadgeService: awards badges (and their Tokens) from saved data after anything that could earn one.
-- Roblox platform badges can be mapped to Config.Badges ids later; the in-game record is the source of truth.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BadgeLogic = require(Shared.BadgeLogic)
local BigNum = require(Shared.BigNum)
local DataService = require(script.Parent.DataService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local BadgeService = {}

-- Updates the lifetime Gifts high-water mark (TotalGifts resets on Ignite) so Collector badges persist.
local function trackPeak(data)
	local total = BigNum.fromString(data.Stats.TotalGifts)
	if BigNum.sign(total) > 0 then
		local lg = BigNum.log10(total)
		data.Stats.PeakGiftsLog = math.max(data.Stats.PeakGiftsLog or 0, lg)
		data.Stats.AscendPeakLog = math.max(data.Stats.AscendPeakLog or 0, lg) -- feeds the Ascend Shard formula
		data.Stats.RupturePeakLog = math.max(data.Stats.RupturePeakLog or 0, lg) -- feeds the Rupture Null formula
	end
end

-- Returns the badges newly earned (also paid and announced to the client).
function BadgeService.Check(player: Player): { any }
	local profile = DataService.GetProfile(player)
	if not profile then
		return {}
	end
	trackPeak(profile.Data)
	local earned = BadgeLogic.Evaluate(profile.Data)
	if #earned == 0 then
		return earned
	end
	local tokens = BadgeLogic.Award(profile.Data, earned)
	if tokens > 0 then
		DataService.AddCurrency(player, "Tokens", tokens)
	end
	for _, badge in earned do
		StateSync:FireClient(player, "Badge", badge.Id, badge.Name, badge.Tokens)
	end
	return earned
end

return BadgeService
