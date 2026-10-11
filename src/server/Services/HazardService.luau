-- HazardService: what happens to the player's body on the server each plot tick: it samples positions (the trail touch
-- checks use, plus a speed sanity check against teleport exploits), detects falls into the void and touches on the
-- risen beacon. It never banks or fails a round itself: it calls the handlers RoundService registers.
--   Fall while gathering: back on the hub after Config.Round.RespawnSeconds, nothing lost.
--   Fall during the collapse: the round fails (RoundService), no Depth gain, the Gold at risk is gone.
-- Called by PlotService (Tick) and RoundService (handlers).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ContactMath = require(Shared.ContactMath)
local EconomyMath = require(Shared.EconomyMath)
local SurgeMath = require(Shared.SurgeMath)
local PlotState = require(script.Parent.PlotState)
local DataService = require(script.Parent.DataService)

local StateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StateSync") :: RemoteEvent

type State = PlotState.State

local HazardService = {}

local rt = PlotState.Runtime

local onBeaconTouched: (State) -> () = function(_state: State) end
local onCollapseFall: (State) -> () = function(_state: State) end

function HazardService.SetHandlers(beacon: (State) -> (), collapseFall: (State) -> ())
	onBeaconTouched = beacon
	onCollapseFall = collapseFall
end

-- Fastest this player can legitimately move horizontally right now (Stride, Surge, a slide's burst).
local function possibleSpeed(player: Player, r: PlotState.Runtime, now: number): number
	local profile = DataService.GetProfile(player)
	local mult = EconomyMath.SpeedMult(if profile then profile.Data.Upgrades else nil)
	-- Top speed with a full flow meter: the client's flow is not trusted, so allow the most it could be.
	local top = Config.Movement.MaxSpeed * (1 + Config.Movement.FlowSpeedBonus) * mult + SurgeMath.Current(r.Surge, now)
	if r.Sliding or now < r.SlideGraceUntil then
		top *= Config.Slide.CapMult
	end
	return top
end

-- Records where the player is; an impossible jump (not one the server made) locks collecting for a moment.
local function sample(player: Player, root: BasePart, dt: number)
	local r = rt(player)
	local now = os.clock()
	local pos = root.Position
	if r.LastPos and dt > 0 and now > r.ExpectJumpUntil then
		local flat = Vector3.new(pos.X - r.LastPos.X, 0, pos.Z - r.LastPos.Z)
		if flat.Magnitude / dt > possibleSpeed(player, r, now) * Config.Movement.SpeedCheat + 4 then
			r.NoCollectUntil = now + Config.Collect.TeleportLockout
		end
	end
	r.LastPos = pos
	ContactMath.Record(r.Trail, now, pos.X, pos.Y, pos.Z)
end

local function respawn(state: State)
	local player = state.Player
	local r = rt(player)
	if r.Respawning then
		return
	end
	r.Respawning = true
	StateSync:FireClient(player, "Fell", { Seconds = Config.Round.RespawnSeconds })
	task.delay(Config.Round.RespawnSeconds, function()
		r.Respawning = false
		if PlotState.Plots[player] == state then
			PlotState.TeleportToSpawn(state)
		end
	end)
end

local function beaconTouched(state: State, root: BasePart): boolean
	local beacon = state.Beacon
	if state.Round.Phase ~= "Collapsing" or not beacon or os.clock() < state.BeaconArmedAt then
		return false
	end
	local dx, dz = root.Position.X - beacon.Position.X, root.Position.Z - beacon.Position.Z
	local radius = Config.Beacon.TouchRadius
	return dx * dx + dz * dz <= radius * radius
end

-- One plot tick for the plot's player.
function HazardService.Tick(state: State, dt: number)
	local player = state.Player
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not state.Plot then
		return
	end
	sample(player, root, dt)
	if rt(player).Respawning then
		return
	end
	if root.Position.Y < state.Origin.Position.Y + Config.Round.VoidY then
		root.AssemblyLinearVelocity = Vector3.zero
		if state.Round.Phase == "Collapsing" then
			onCollapseFall(state)
		else
			respawn(state)
		end
		return
	end
	if beaconTouched(state, root) then
		onBeaconTouched(state)
	end
end

-- The client says whether it is sliding: it only widens pickup reach and the speed allowance, both bounded.
function HazardService.SetSliding(player: Player, on: unknown)
	local r = rt(player)
	local was = r.Sliding
	r.Sliding = on == true
	if was and not r.Sliding then
		r.SlideGraceUntil = os.clock() + 2 -- the slide's speed bleeds off over a moment after it ends
	end
end

return HazardService
