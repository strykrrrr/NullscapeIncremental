-- VFXService: the server's only way to show an effect. It never creates VFX instances; it fires the one PlayVFX remote
-- (effect id, position, own) to the players who can see it: the plot's members (own = true, so their client may add
-- camera feedback) and anyone else within Config.VFX.Budget.CullRadius. `exclude` skips a player whose client already
-- plays the effect from its own StateSync event (your own pickup). Clients only receive; nothing is read from them.
-- Called by GiftService (pickups) and RoundService (collapse, bank).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayVFX = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayVFX") :: RemoteEvent

local VFXService = {}

local function canSee(player: Player, position: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - position).Magnitude <= Config.VFX.Budget.CullRadius
end

function VFXService.Play(effectId: string, position: Vector3, owners: { [Player]: any }?, exclude: Player?)
	for _, player in Players:GetPlayers() do
		if player ~= exclude then
			local own = owners ~= nil and owners[player] ~= nil
			if own or canSee(player, position) then
				PlayVFX:FireClient(player, effectId, position, own)
			end
		end
	end
end

return VFXService
