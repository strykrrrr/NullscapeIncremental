-- UnlockAnnouncer: the one-line message shown the first time a feature can appear on a player's plot (ramps at Depth 3, ice at
-- Depth 12...; the list is Config.UnlockMessages). Each player sees each message once per session, and never during a trial,
-- which replays low Depths whose unlocks were already shown on the real run.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local TrialMath = require(Shared.TrialMath)
local DataService = require(script.Parent.DataService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

local UnlockAnnouncer = {}

local announced: { [Player]: { [number]: boolean } } = {}

-- Announces any unlock reached at `depth` on `host`'s plot to every member playing there.
function UnlockAnnouncer.Announce(host: Player, members: { [Player]: boolean }, depth: number)
	if TrialMath.IsActive(DataService.GetProfile(host).Data) then
		return
	end
	local shown = announced[host]
	if not shown then
		shown = {}
		announced[host] = shown
	end
	for _, unlock in Config.UnlockMessages do
		if unlock.Depth == depth and not shown[unlock.Depth] then
			shown[unlock.Depth] = true
			for member in members do
				StateSync:FireClient(member, "Toast", unlock.Text)
			end
		end
	end
end

function UnlockAnnouncer.Forget(host: Player)
	announced[host] = nil
end

return UnlockAnnouncer
