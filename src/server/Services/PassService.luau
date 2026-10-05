-- PassService: gamepass multipliers. Pass ids in Config.Passes are 0 until real passes exist (0 = not for sale).
-- Pass power goes through the same multiplier pipeline as everything else, so it scales with upgrades.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local PassService = {}

local owned: { [Player]: { [string]: boolean } } = {}

local function check(player: Player, key: string): boolean
	local id = Config.Passes[key].Id
	if id == 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	return ok and result == true
end

function PassService.Owns(player: Player, key: string): boolean
	return owned[player] ~= nil and owned[player][key] == true
end

EconomyService.RegisterMultProvider(function(player)
	if PassService.Owns(player, "DoubleGifts") then
		return { Pass = Config.Passes.DoubleGifts.Mult }
	end
	return {}
end)

local started = false

function PassService.Start()
	if started then
		return
	end
	started = true
	DataService.ProfileLoaded:Connect(function(player)
		owned[player] = {}
		for key in Config.Passes do
			owned[player][key] = check(player, key)
		end
		EconomyService.Refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
	-- Buying a pass in-game takes effect immediately.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		if not purchased then
			return
		end
		for key, pass in Config.Passes do
			if pass.Id == id and owned[player] then
				owned[player][key] = true
				EconomyService.Refresh(player)
			end
		end
	end)
end

return PassService
