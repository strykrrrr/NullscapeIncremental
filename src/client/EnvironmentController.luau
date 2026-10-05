-- EnvironmentController: tints the fog and the void to the player's Depth band (Shallows, Tide, Dusk, Ash, Abyss).
-- Only the void and fog colours change, never the colours that carry meaning (see VisualStyle.DepthBands).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local VisualStyle = require(Shared.VisualStyle)
local ClientState = require(script.Parent.ClientState)

local EnvironmentController = {}

local currentBand: any = nil

local function applyBand(depth: number)
	local band = VisualStyle.GetDepthBand(depth)
	if band == currentBand then
		return
	end
	currentBand = band
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		return
	end
	local info = TweenInfo.new(Config.Environment.BandTweenSeconds, Enum.EasingStyle.Sine)
	TweenService:Create(atmosphere, info, { Color = band.Fog, Decay = band.Void }):Play()
end

function EnvironmentController.Start()
	ClientState.RoundChanged:Connect(function(round)
		if round and round.Depth then
			applyBand(round.Depth)
		end
	end)
	if ClientState.Round and ClientState.Round.Depth then
		applyBand(ClientState.Round.Depth)
	end
end

return EnvironmentController
