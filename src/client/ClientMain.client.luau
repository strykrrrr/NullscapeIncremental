-- Client entry point: starts client controllers. Each one is started in isolation so a bug in one
-- (an error here used to stop every controller after it) never takes the rest of the game down.
local Controllers = script.Parent

local ORDER = {
	"ClientState",
	"GiftField",
	"CollectController",
	"EnemyContactController",
	"UIController",
	"MovementController",
	"PoseController",
	"AbilityController",
	"MenuController",
	"OfferController",
	"OfflineController",
	"EventController",
	"VFXController",
	"FeedbackController",
	"GiftRenderer",
	"GiftCounter",
	"CameraFeelController",
	"EnemySprites",
	"EnvironmentController",
	"RoundController",
	"TutorialController",
	"DebugPanel",
}

for _, name in ORDER do
	local ok, err = pcall(function()
		local module = require(Controllers:WaitForChild(name))
		module.Start()
	end)
	if not ok then
		warn(string.format("[Client] %s failed to start: %s", name, tostring(err)))
	end
end

-- Everything is listening now: ask the server for a full state refresh.
local okSync, errSync = pcall(function()
	require(Controllers:WaitForChild("ClientState")).RequestSync()
end)
if not okSync then
	warn("[Client] state sync request failed: " .. tostring(errSync))
end
