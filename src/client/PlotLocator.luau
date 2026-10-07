-- PlotLocator: finds the plot the local player is actually playing on. That is their own plot, or the host's plot while
-- they are in a party (guests collect, see warnings and get arrows on the host's plot, whatever it is called).
-- The server tags each plot model with a `Center` attribute; we pick the nearest one to the character.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local PlotLocator = {}

local player = Players.LocalPlayer
-- Plots are far apart (Config.TileGen.PlotRingRadius); the nearest within the biggest plot's reach is where we are.
local MAX_DISTANCE = Config.TileGen.MaxExtentCap + 50

local cached: Instance? = nil
local cachedAt = -math.huge

-- The plot model the player is on, or nil in the lobby.
function PlotLocator.Current(): Instance?
	local now = os.clock()
	if now - cachedAt < 0.25 and (cached == nil or cached.Parent) then
		return cached
	end
	cachedAt = now
	cached = nil
	local plots = Workspace:FindFirstChild("Plots")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not plots then
		return nil
	end
	local best, bestDistance = nil, MAX_DISTANCE
	for _, model in plots:GetChildren() do
		local center = model:GetAttribute("Center")
		if center and root then
			local d = Vector3.new(center.X - root.Position.X, 0, center.Z - root.Position.Z).Magnitude
			if d < bestDistance then
				best, bestDistance = model, d
			end
		end
	end
	-- Before the character exists, fall back to the plot named after us.
	cached = best or plots:FindFirstChild(player.Name .. "_Plot")
	return cached
end

return PlotLocator
