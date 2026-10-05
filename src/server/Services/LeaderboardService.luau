-- LeaderboardService: leaderstats (Depth, Curse Weight) so the player list doubles as a live leaderboard.
-- Global lobby boards (OrderedDataStore) come with the lobby island.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CurseMath = require(Shared.CurseMath)
local DataService = require(script.Parent.DataService)

local LeaderboardService = {}

local function stat(folder: Folder, name: string): IntValue
	local value = folder:FindFirstChild(name) :: IntValue?
	if not value then
		value = Instance.new("IntValue")
		value.Name = name
		value.Parent = folder
	end
	return value :: IntValue
end

function LeaderboardService.Update(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return
	end
	local folder = player:FindFirstChild("leaderstats") :: Folder?
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	stat(folder :: Folder, "Depth").Value = profile.Data.Stats.Depth
	stat(folder :: Folder, "Curse Weight").Value = CurseMath.TotalWeight(profile.Data.Curses.Active)
end

local started = false

function LeaderboardService.Start()
	if started then
		return
	end
	started = true
	DataService.ProfileLoaded:Connect(LeaderboardService.Update)
end

return LeaderboardService
