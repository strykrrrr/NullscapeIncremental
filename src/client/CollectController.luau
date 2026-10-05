-- CollectController: asks the server to collect gifts the player is standing close to.
-- The server re-checks existence, ownership and distance; this only decides when to ask.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local CollectGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CollectGift") :: RemoteEvent

local CollectController = {}

local CHECK_INTERVAL = 0.1
local requested: { [number]: number } = {} -- giftId -> last request time, avoids spamming

local started = false

function CollectController.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer

	task.spawn(function()
		local plots = Workspace:WaitForChild("Plots")
		while true do
			task.wait(CHECK_INTERVAL)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local plot = plots:FindFirstChild(player.Name .. "_Plot")
			if root and plot then
				local now = os.clock()
				for _, child in plot:GetChildren() do
					local id = child:GetAttribute("GiftId")
					if id and child:IsA("BasePart") and (child.Position - root.Position).Magnitude <= Config.Balance.CollectRadius then
						if now - (requested[id] or 0) > 0.5 then
							requested[id] = now
							CollectGift:FireServer(id)
						end
					end
				end
			end
		end
	end)
end

return CollectController
