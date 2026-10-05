-- WardenService: the Warden boss round: the boss prop, telegraphed slams, the survival timer and the win/lose outcome
-- (pity on failure). Banking, raising the beacon and restarting the round belong to the round owner, which registers
-- them with SetRoundHandlers. Called by PlotService (round start, wiring).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local EnemyLogic = require(Shared.EnemyLogic)
local VisualStyle = require(Shared.VisualStyle)
local WardenLogic = require(Shared.WardenLogic)
local PlotState = require(script.Parent.PlotState)
local PlayerHazardService = require(script.Parent.PlayerHazardService)
local DataService = require(script.Parent.DataService)
local PropBuilder = require(script.Parent.PropBuilder)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent

local WARDEN_HOVER = 14 -- the boss floats this far above the arena

type PlotState = PlotState.State

local WardenService = {}

local ownPlots = PlotState.OwnPlots
local syncRound = PlotState.SyncRound

export type RoundHandlers = {
	Bank: (PlotState) -> (),
	RaiseBeacon: (PlotState) -> (),
	BeginRound: (PlotState) -> (),
	AutoBankOn: (PlotState) -> boolean,
}

-- The round owner registers how to bank, raise the beacon and restart a round (they live above this service).
local round: RoundHandlers = {
	Bank = function(_state: PlotState) end,
	RaiseBeacon = function(_state: PlotState) end,
	BeginRound = function(_state: PlotState) end,
	AutoBankOn = function(_state: PlotState): boolean
		return false
	end,
}

function WardenService.SetRoundHandlers(handlers: RoundHandlers)
	round = handlers
end

-- Warden boss round: telegraphed slams for 60 s. Surviving lights the beacon; a respawn fails the round with
-- no Depth gained, and each failure slows the Warden's attacks (pity) until it is beaten.
function WardenService.StartWarden(state: PlotState)
	if state.Round.Phase ~= "Warden" then
		return
	end
	local generation = state.GenerationId
	local host = DataService.GetProfile(state.Player).Data
	local interval = WardenLogic.AttackInterval(host.Stats.WardenFails)
	local cfg = Config.Warden

	local boss = PropBuilder.Warden(state.Model, state.Origin.Position + Vector3.new(0, WARDEN_HOVER, 0))

	local function alive(): boolean
		return state.GenerationId == generation and ownPlots[state.Player] == state and state.Round.Phase == "Warden"
	end

	local function slam()
		local roots = {}
		for member in state.Members do
			local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				table.insert(roots, root)
			end
		end
		if #roots == 0 then
			return
		end
		local at = roots[math.random(#roots)].Position
		local disc = Instance.new("Part")
		disc.Name = "WardenSlam"
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.5, cfg.Radius * 2, cfg.Radius * 2)
		disc.Orientation = Vector3.new(0, 0, 90)
		disc.Anchored = true
		disc.CanCollide = false
		disc.CanTouch = false
		disc.Transparency = 0.5
		disc.Color = VisualStyle.Palette.SignalRed
		disc.Material = VisualStyle.Materials.Emissive
		disc.Position = Vector3.new(at.X, state.Origin.Position.Y + state.Plot.Hub.TopA + 0.3, at.Z)
		disc.Parent = state.Model
		task.delay(cfg.Telegraph, function()
			if alive() then
				for member in state.Members do
					local root = member.Character and member.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						local dx, dz = root.Position.X - at.X, root.Position.Z - at.Z
						if EnemyLogic.InRange(dx, dz, cfg.Radius) and math.abs(root.Position.Y - disc.Position.Y) < 8 then
							PlayerHazardService.ApplyHit(state, "Warden", Vector3.new(dx, 0, dz), member)
						end
					end
				end
			end
			disc.Transparency = 0
			task.delay(0.2, function()
				disc:Destroy()
			end)
		end)
	end

	task.spawn(function()
		local elapsed, sinceAttack, sinceSync = 0, 0, 0
		while alive() do
			local dt = task.wait(0.25)
			elapsed += dt
			sinceAttack += dt
			sinceSync += dt
			state.WardenLeft = math.max(0, cfg.SurviveSeconds - elapsed)
			if sinceSync >= 1 then
				sinceSync = 0
				syncRound(state)
			end
			if sinceAttack >= interval then
				sinceAttack = 0
				slam()
			end
			local outcome = WardenLogic.Outcome(elapsed, state.WardenFailed)
			if outcome == "Won" and alive() then
				host.Stats.WardenFails = 0
				state.Round.Phase = "BeaconLit"
				boss:Destroy()
				syncRound(state)
				if round.AutoBankOn(state) then
					round.Bank(state)
				else
					round.RaiseBeacon(state) -- no collapse after a boss: touch the beacon to bank
				end
				return
			elseif outcome == "Lost" and alive() then
				host.Stats.WardenFails += 1
				boss:Destroy()
				StateSync:FireClient(state.Player, "Toast", "The Warden holds. Its attacks slow a little - try again.")
				state.Round.Phase = "Banked" -- freezes the round while the plot rebuilds; no Depth is gained
				task.delay(2, function()
					if ownPlots[state.Player] == state and state.GenerationId == generation then
						round.BeginRound(state)
					end
				end)
				return
			end
		end
		boss:Destroy()
	end)
end

return WardenService
